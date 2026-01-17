import 'dart:async';
import 'dart:ui';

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
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );

    await _controller!.initialize();

    // Start camera stream
    await _controller!.startImageStream(_onCameraImage);

    // Load model
    context.read<LiveInferenceBloc>().add(LoadModelEvent());

    setState(() {});
  }

  void _onCameraImage(CameraImage image) {
    _frameCount++;
    if (_frameCount % _frameSkip != 0) return;

    context.read<LiveInferenceBloc>().add(RunFrameEvent(image));
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null || !_controller!.value.isInitialized) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Emotion Detection'),
        backgroundColor: Colors.deepPurple,
        centerTitle: true,
      ),
      body: Column(
        children: [
          // Camera + Face box
          Expanded(
            flex: 3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CameraPreview(_controller!),

                BlocBuilder<LiveInferenceBloc, LiveInferenceState>(
                  buildWhen: (prev, curr) =>
                      curr is FaceDetectedState || curr is NoFaceState,
                  builder: (context, state) {
                    if (state is FaceDetectedState) {
                      return CustomPaint(
                        painter: FacePainter(state.faceRect),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ],
            ),
          ),

          // Emotion panel
          Expanded(
            flex: 2,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: BlocBuilder<LiveInferenceBloc, LiveInferenceState>(
                builder: (context, state) {
                  if (state is InferenceResultState) {
                    final emotion = state.label.toLowerCase();
                    final emoji = _getEmojiForEmotion(emotion);
                    final color = _getColorForEmotion(emotion);

                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(emoji, style: const TextStyle(fontSize: 72)),
                        const SizedBox(height: 12),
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
                          "Confidence: ${(state.score * 100).toStringAsFixed(1)}%",
                          style: TextStyle(
                            fontSize: 18,
                            color: Colors.grey.shade300,
                          ),
                        ),
                      ],
                    );
                  }

                  if (state is NoFaceState) {
                    return const Center(
                      child: Text(
                        "No face detected",
                        style: TextStyle(fontSize: 20, color: Colors.white70),
                      ),
                    );
                  }

                  if (state is InferenceLoadingState) {
                    return const Center(
                      child: Text(
                        "Analyzing...",
                        style: TextStyle(fontSize: 20, color: Colors.white),
                      ),
                    );
                  }

                  return const Center(
                    child: Text(
                      "Looking for face...",
                      style: TextStyle(fontSize: 18, color: Colors.white70),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- UI Helpers ----------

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
class FacePainter extends CustomPainter {
  final Rect faceRect;

  FacePainter(this.faceRect);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.greenAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    canvas.drawRect(faceRect, paint);
  }

  @override
  bool shouldRepaint(covariant FacePainter oldDelegate) => true;
}
