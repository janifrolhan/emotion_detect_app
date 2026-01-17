import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';
import 'package:ml_app/core/ml/emotion_inference_isolate.dart';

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

    if (_isProcessing) return; // skip if already running
    _isProcessing = true;

    try {
      final result = await _isolateManager!.runInferenceOnFrame(event.frame);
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
