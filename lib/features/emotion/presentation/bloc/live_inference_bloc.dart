import 'dart:async';
import 'dart:ui';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:camera/camera.dart';
import 'package:emotion_detect_app/core/ml/camera_frame.dart';
import 'package:emotion_detect_app/core/ml/emotion_inference_isolate.dart';
import 'package:emotion_detect_app/core/ml/face_detector_service.dart';
import 'package:emotion_detect_app/core/ml/google_ai_helper.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';

part 'live_inference_event.dart';
part 'live_inference_state.dart';

class LiveInferenceBloc extends Bloc<LiveInferenceEvent, LiveInferenceState> {
  EmotionInferenceIsolate? _isolateManager;

  LiveInferenceBloc() : super(InferenceInitialState()) {
    on<LoadModelEvent>(_onLoadModel);
    on<RunFrameEvent>(
      _onRunFrame,
      transformer: sequential<RunFrameEvent>(),
    ); // ensure sequential processing
  }
final FaceDetectorService _faceDetector = FaceDetectorService();

  Future<void> _onLoadModel(LoadModelEvent event, Emitter emit) async {
    emit(InferenceLoadingState());
    try {
      _isolateManager = EmotionInferenceIsolate();
      await _isolateManager!.start(); // loads model inside isolate
      emit(InferenceInitialState());
    } catch (e) {
      emit(InferenceErrorState('Model load failed: $e'));
    }
  }

  bool _isProcessing = false;

  Future<void> _onRunFrame(RunFrameEvent event, Emitter emit) async {
    if (_isolateManager == null) {
      emit(InferenceErrorState('Model not loaded'));
      return;
    }

    if (_isProcessing) return;
    _isProcessing = true;

    try {
      // Convert camera frame to InputImage
      final inputImage = cameraFrameToInputImage(event.image);

      // Detect faces
      final faces = await _faceDetector.detect(inputImage);
      if (faces.isEmpty) {
        emit(NoFaceState());

        _isProcessing = false;
        return;
      }

      if (faces.isNotEmpty) {
        emit(FaceDetectedState(faces.first.boundingBox));
      }
      final rect = faces.first.boundingBox;

      final faceBox = {
        'x': rect.left,
        'y': rect.top,
        'w': rect.width,
        'h': rect.height,
      };
      if (faces.isEmpty) {
        _isProcessing = false;
        return;
      }
      final frame = CameraFrame(
        planes: event.image.planes,
        width: event.image.width,
        height: event.image.height,
        rotation: 0,
        format: event.image.format.group,
      );
      // Send frame + face box to isolate
      final result = await _isolateManager!.runInferenceOnFrame(frame, faceBox);


      emit(InferenceResultState(result['label'], result['score']));
    } catch (e) {
      emit(InferenceErrorState('Inference error: $e'));
    } finally {
      _isProcessing = false;
    }
  }

  @override
  Future<void> close() {
    _isolateManager?.stopIsolate();
    return super.close();
  }
}

