import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class FaceDetectorService {
  late final FaceDetector _detector;

  FaceDetectorService() {
    _detector = FaceDetector(
      options: FaceDetectorOptions(
        performanceMode: FaceDetectorMode.fast,
        enableLandmarks: false,
        enableContours: false,
      ),
    );
  }

  Future<List<Face>> detect(InputImage image) async {
    return await _detector.processImage(image);
  }

  void dispose() {
    _detector.close();
  }
}
