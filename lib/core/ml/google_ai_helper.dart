import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:google_mlkit_commons/google_mlkit_commons.dart';

InputImage cameraFrameToInputImage(CameraImage image) {
  final plane = image.planes.first;

  final metadata = InputImageMetadata(
    size: Size(image.width.toDouble(), image.height.toDouble()),
    rotation: InputImageRotation.rotation0deg,
    format: InputImageFormat.yuv420,
    bytesPerRow: plane.bytesPerRow,
  );

  return InputImage.fromBytes(bytes: plane.bytes, metadata: metadata);
}
