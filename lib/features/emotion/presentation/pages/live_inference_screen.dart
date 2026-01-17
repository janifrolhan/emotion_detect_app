import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/live_inference_bloc.dart';

class LiveInferenceScreen extends StatefulWidget {
  const LiveInferenceScreen({super.key});

  @override
  State<LiveInferenceScreen> createState() => _LiveInferenceScreenState();
}

class _LiveInferenceScreenState extends State<LiveInferenceScreen> {
  CameraController? _controller;
  StreamSubscription<CameraImage>? _imageSub;
  final bool _sending = false;
  final int _frameSkip = 2;
  int _frameCount = 0;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    final cameras = await availableCameras();
    final camera = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );

    _controller = CameraController(
      camera,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );
    await _controller!.initialize();
    await _controller!.startImageStream(_onCameraImage);

    context.read<LiveInferenceBloc>().add(LoadModelEvent());
    setState(() {});
  }

  void _onCameraImage(CameraImage image) {
    _frameCount++;
    if (_frameCount % _frameSkip != 0) return;

    final input = CameraFrame(
      planes: image.planes,
      width: image.width,
      height: image.height,
      rotation: _controller!.description.sensorOrientation,
      format: image.format.group,
    );

    context.read<LiveInferenceBloc>().add(RunFrameEvent(input));
  }

  @override
  void dispose() {
    _imageSub?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null || !_controller!.value.isInitialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Emotion Detection'),
        backgroundColor: Colors.deepPurple,
      ),
      body: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AspectRatio(
            aspectRatio: _controller!.value.aspectRatio,
            child: CameraPreview(_controller!),
          ),
          const SizedBox(height: 16),
          BlocBuilder<LiveInferenceBloc, LiveInferenceState>(
            builder: (context, state) {
              if (state is InferenceResultState) {
                final emotion = state.label.toLowerCase();
                final emoji = _getEmojiForEmotion(emotion);
                final color = _getColorForEmotion(emotion);

                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(emoji, style: const TextStyle(fontSize: 80)),
                    const SizedBox(height: 8),
                    Text(
                      emotion.toUpperCase(),
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Confidence: ${(state.score * 100).toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 18,
                        color: Colors.grey.shade300,
                      ),
                    ),
                  ],
                );
              } else if (state is InferenceLoadingState) {
                return const Text(
                  'Analyzing...',
                  style: TextStyle(fontSize: 20, color: Colors.white),
                );
              } else if (state is InferenceErrorState) {
                return Text(
                  'Error: ${state.message}',
                  style: const TextStyle(color: Colors.redAccent),
                );
              } else {
                return const Text(
                  'Waiting for frames...',
                  style: TextStyle(fontSize: 18, color: Colors.white),
                );
              }
            },
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  String _getEmojiForEmotion(String emotion) {
    switch (emotion) {
      case 'happy':
        return '😊';
      case 'sad':
        return '😢';
      case 'angry':
        return '😡';
      default:
        return '😐';
    }
  }

  Color _getColorForEmotion(String emotion) {
    switch (emotion) {
      case 'happy':
        return Colors.yellowAccent;
      case 'sad':
        return Colors.lightBlueAccent;
      case 'angry':
        return Colors.redAccent;
      default:
        return Colors.white;
    }
  }
}

class CameraFrame {
  final List<Plane> planes;
  final int width;
  final int height;
  final int rotation;
  final ImageFormatGroup format;
  CameraFrame({
    required this.planes,
    required this.width,
    required this.height,
    required this.rotation,
    required this.format,
  });
}
