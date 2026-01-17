part of 'live_inference_bloc.dart';

@immutable
abstract class LiveInferenceState {}
class InferenceInitialState extends LiveInferenceState {}
class InferenceLoadingState extends LiveInferenceState {}
class InferenceResultState extends LiveInferenceState {
  final String label;
  final double score;
  InferenceResultState(this.label, this.score);
}
class InferenceErrorState extends LiveInferenceState {
  final String message;
  InferenceErrorState(this.message);
}

class FaceDetectedState extends LiveInferenceState {
  final Rect faceRect;
  FaceDetectedState(this.faceRect);
}

class NoFaceState extends LiveInferenceState {}
