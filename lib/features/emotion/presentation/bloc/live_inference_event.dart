part of 'live_inference_bloc.dart';


@immutable
abstract class LiveInferenceEvent {}
class LoadModelEvent extends LiveInferenceEvent {}
class RunFrameEvent extends LiveInferenceEvent {
  final CameraImage image; // CameraFrame from UI
  RunFrameEvent(this.image);
}
