import 'dart:async';
import 'dart:isolate';

import 'package:emotion_detect_app/features/emotion/presentation/pages/live_inference_screen.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

class EmotionInferenceIsolate {
  late Isolate _isolate;
  late SendPort _sendPort;
  final ReceivePort _receivePort = ReceivePort();
  bool _running = false;

  Future<void> start() async {
    final ready = Completer<void>();

    _receivePort.listen((message) {
      if (message is SendPort) {
        _sendPort = message;
        ready.complete();
      }
    });

    final modelData = await rootBundle.load(
      'assets/models/emotion_classifier.tflite',
    );

    _isolate = await Isolate.spawn(
      _isolateEntry,
      {
        'sendPort': _receivePort.sendPort,
        'modelBytes': modelData.buffer.asUint8List(),
      },
      onError: _receivePort.sendPort,
      onExit: _receivePort.sendPort,
    );

    await ready.future;
    _running = true;
  }
Future<Map<String, dynamic>> runInferenceOnFrame(
    CameraFrame frame,
    Rect faceBox,
  ) async {
    final responsePort = ReceivePort();
    _sendPort.send({
      'cmd': 'infer',
      'frame': _serializeFrame(frame),
      'faceBox': {
        'x': faceBox.left,
        'y': faceBox.top,
        'w': faceBox.width,
        'h': faceBox.height,
      },
      'reply': responsePort.sendPort,
    });

    final result = await responsePort.first as Map<String, dynamic>;
    responsePort.close();
    return result;
  }


  void stopIsolate() {
    if (_running) {
      _sendPort.send({'cmd': 'stop'});
      _receivePort.close();
      _running = false;
      _isolate.kill(priority: Isolate.immediate);
    }
  }

  Map<String, dynamic> _serializeFrame(CameraFrame frame) {
    return {
      'width': frame.width,
      'height': frame.height,
      'planes': frame.planes
          .map(
            (p) => {
              'bytes': p.bytes.buffer.asUint8List(),
              'bytesPerRow': p.bytesPerRow,
              'bytesPerPixel': p.bytesPerPixel ?? 1,
            },
          )
          .toList(),
    };
  }

  /// ---- Isolate entry point ----
  static Future<void> _isolateEntry(Map args) async {
    final SendPort sendPort = args['sendPort'];
    final modelBytes = args['modelBytes'];

    final port = ReceivePort();
    sendPort.send(port.sendPort);

    Interpreter? interpreter;
    try {
      interpreter = Interpreter.fromBuffer(modelBytes);
    } catch (e) {
      sendPort.send({'error': 'Model load failed: $e'});
      return;
    }

    await for (final msg in port) {
      if (msg is Map) {
        final cmd = msg['cmd'];
        if (cmd == 'stop') {
          interpreter.close();
          break;
        } else if (cmd == 'infer') {
          final reply = msg['reply'] as SendPort;
          final frame = msg['frame'] as Map<String, dynamic>;
          final faceBox = msg['faceBox'] as Map<String, dynamic>;

          try {
            final rgbBytes = _yuv420ToRgb(frame);

            final width = frame['width'];
            final height = frame['height'];

            final fullImage = img.Image.fromBytes(
              width,
              height,
              rgbBytes,
              format: img.Format.rgb,
            );

            final x = faceBox['x'].toInt();
            final y = faceBox['y'].toInt();
            final w = faceBox['w'].toInt();
            final h = faceBox['h'].toInt();

            final cropX = x.clamp(0, fullImage.width - 1);
            final cropY = y.clamp(0, fullImage.height - 1);
            final cropW = w.clamp(1, fullImage.width - cropX);
            final cropH = h.clamp(1, fullImage.height - cropY);

            final faceImage = img.copyCrop(
              fullImage,
              cropX,
              cropY,
              cropW,
              cropH,
            );

            final input = _preprocess(
              faceImage.getBytes(format: img.Format.rgb),
              faceImage.width,
              faceImage.height,
            );

            final output = List.generate(1, (_) => List.filled(3, 0.0));

            interpreter.run(input, output);

            final scores = output[0];
            final topIndex = _argMax(scores);
            final label = _labelForIndex(topIndex);

            reply.send({'label': label, 'score': scores[topIndex]});
          } catch (e) {
            reply.send({'error': e.toString()});
          }
        }

      }
    }
  }

  static Uint8List _yuv420ToRgb(Map<String, dynamic> frame) {
    final width = frame['width'] as int;
    final height = frame['height'] as int;
    final planes = frame['planes'] as List<dynamic>;

    final yPlane = planes[0]['bytes'] as Uint8List;
    final uPlane = planes[1]['bytes'] as Uint8List;
    final vPlane = planes[2]['bytes'] as Uint8List;

    final bytes = Uint8List(width * height * 3);

    final uvRowStride = planes[1]['bytesPerRow'] as int;
    final uvPixelStride = planes[1]['bytesPerPixel'] as int? ?? 1;

    int index = 0;
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final yIndex = y * (planes[0]['bytesPerRow'] as int) + x;
        final uvIndex = (y ~/ 2) * uvRowStride + (x ~/ 2) * uvPixelStride;

        final yp = yPlane[yIndex];
        final up = uPlane[uvIndex];
        final vp = vPlane[uvIndex];

        int r = (yp + 1.402 * (vp - 128)).round();
        int g = (yp - 0.344136 * (up - 128) - 0.714136 * (vp - 128)).round();
        int b = (yp + 1.772 * (up - 128)).round();

        bytes[index++] = r.clamp(0, 255);
        bytes[index++] = g.clamp(0, 255);
        bytes[index++] = b.clamp(0, 255);
      }
    }
    return bytes;
  }

  static List<List<List<List<double>>>> _preprocess(
    Uint8List rgbBytes,
    int width,
    int height,
  ) {
    // Create image from raw RGB bytes
    final image = img.Image.fromBytes(
      width,
      height,
      rgbBytes,
      format: img.Format.rgb,
    );

    // Resize to 224x224
    final resized = img.copyResize(image, width: 224, height: 224);

    // Normalize and build input tensor
    final input = List.generate(
      1,
      (_) => List.generate(
        224,
        (y) => List.generate(224, (x) {
          final p = resized.getPixel(x, y);
          return [
            img.getRed(p) / 255.0,
            img.getGreen(p) / 255.0,
            img.getBlue(p) / 255.0,
          ];
        }),
      ),
    );

    return input;
  }

  static int _argMax(List<double> arr) {
    var maxIdx = 0;
    for (var i = 1; i < arr.length; i++) {
      if (arr[i] > arr[maxIdx]) maxIdx = i;
    }
    return maxIdx;
  }

  static String _labelForIndex(int i) {
    const labels = ['Angry', 'Happy', 'Sad'];
    return labels[i];
  }
}
