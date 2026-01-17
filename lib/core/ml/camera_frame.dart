import 'package:camera/camera.dart';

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
