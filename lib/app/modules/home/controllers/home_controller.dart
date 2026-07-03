import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class HomeController extends GetxController {
  CameraController? cameraController;
  late FaceDetector _faceDetector;
  
  var isCameraInitialized = false.obs;
  var isProcessing = false.obs;
  
  var detectedFaces = <Face>[].obs;

  DateTime? _lastProcessedTime;

  @override
  void onInit() {
    super.onInit();
    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        performanceMode: FaceDetectorMode.fast,
      ),
    );
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) return;
    
    final frontCam = cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.front);

    cameraController = CameraController(frontCam, ResolutionPreset.medium, enableAudio: false);
    await cameraController!.initialize();
    isCameraInitialized.value = true;

    cameraController!.startImageStream((cameraImage) => _processFrame(cameraImage));
  }

  Future<void> _processFrame(CameraImage image) async {
    if (isProcessing.value) return;

    // Batasi deteksi wajah ke maksimum ~12 FPS (interval 80ms) agar preview kamera tetap lancar dan tidak tersendat
    final now = DateTime.now();
    if (_lastProcessedTime != null && now.difference(_lastProcessedTime!).inMilliseconds < 80) {
      return;
    }
    _lastProcessedTime = now;
    isProcessing.value = true;

    try {
      // 1. Konversi frame kamera ke format input ML Kit
      final inputImage = _convertCameraImageToInputImage(image);
      final faces = await _faceDetector.processImage(inputImage);
      detectedFaces.value = faces;
    } catch (e) {
      print("Error dalam pipeline deteksi: $e");
    } finally {
      isProcessing.value = false;
    }
  }

  InputImageRotation _getRotationCompensation() {
    if (cameraController == null) return InputImageRotation.rotation0deg;

    final sensorOrientation = cameraController!.description.sensorOrientation;
    int rotationCompensation = 0;
    
    // Map device orientation to degrees
    final deviceOrientation = cameraController!.value.deviceOrientation;
    switch (deviceOrientation) {
      case DeviceOrientation.portraitUp:
        rotationCompensation = 0;
        break;
      case DeviceOrientation.landscapeLeft:
        rotationCompensation = 90;
        break;
      case DeviceOrientation.portraitDown:
        rotationCompensation = 180;
        break;
      case DeviceOrientation.landscapeRight:
        rotationCompensation = 270;
        break;
    }

    int rotationDegrees;
    if (cameraController!.description.lensDirection == CameraLensDirection.front) {
      rotationDegrees = (sensorOrientation + rotationCompensation) % 360;
    } else {
      rotationDegrees = (sensorOrientation - rotationCompensation + 360) % 360;
    }

    // Map degrees to InputImageRotation
    switch (rotationDegrees) {
      case 0:
        return InputImageRotation.rotation0deg;
      case 90:
        return InputImageRotation.rotation90deg;
      case 180:
        return InputImageRotation.rotation180deg;
      case 270:
        return InputImageRotation.rotation270deg;
      default:
        return InputImageRotation.rotation0deg;
    }
  }

  Uint8List _getNV21Bytes(CameraImage image) {
    final int width = image.width;
    final int height = image.height;
    final Uint8List yPlaneBytes = image.planes[0].bytes;
    final Uint8List uPlaneBytes = image.planes[1].bytes;
    final Uint8List vPlaneBytes = image.planes[2].bytes;

    final int yRowStride = image.planes[0].bytesPerRow;
    final int uRowStride = image.planes[1].bytesPerRow;
    final int vRowStride = image.planes[2].bytesPerRow;

    final int uPixelStride = image.planes[1].bytesPerPixel ?? 1;
    final int vPixelStride = image.planes[2].bytesPerPixel ?? 1;

    final int ySize = width * height;
    final int uvSize = (width * height) ~/ 2;
    final Uint8List nv21Bytes = Uint8List(ySize + uvSize);

    // Copy Y plane, removing row-stride padding if any
    if (yRowStride == width) {
      nv21Bytes.setRange(0, ySize, yPlaneBytes);
    } else {
      for (int h = 0; h < height; h++) {
        nv21Bytes.setRange(
          h * width,
          (h + 1) * width,
          yPlaneBytes,
          h * yRowStride,
        );
      }
    }

    // Interleave V and U planes for NV21
    int nv21Idx = ySize;
    for (int h = 0; h < height ~/ 2; h++) {
      for (int w = 0; w < width ~/ 2; w++) {
        final int uIdx = (h * uRowStride) + (w * uPixelStride);
        final int vIdx = (h * vRowStride) + (w * vPixelStride);
        
        if (nv21Idx < nv21Bytes.length) {
          nv21Bytes[nv21Idx++] = vPlaneBytes[vIdx];
        }
        if (nv21Idx < nv21Bytes.length) {
          nv21Bytes[nv21Idx++] = uPlaneBytes[uIdx];
        }
      }
    }

    return nv21Bytes;
  }

  InputImage _convertCameraImageToInputImage(CameraImage image) {
    final rotation = _getRotationCompensation();

    if (Platform.isAndroid) {
      // Android: Gunakan format NV21 karena ML Kit dari bytes di Android hanya mendukung NV21 / YV12.
      // Byte NV21 yang dihasilkan dari _getNV21Bytes sudah dibersihkan dari row padding/stride.
      final nv21Bytes = _getNV21Bytes(image);
      final metadata = InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: InputImageFormat.nv21,
        bytesPerRow: image.width,
      );
      return InputImage.fromBytes(bytes: nv21Bytes, metadata: metadata);
    } else {
      // iOS / Lainnya: Gunakan byte gabungan dari semua plane (misalnya BGRA8888)
      final WriteBuffer allBytes = WriteBuffer();
      for (final Plane plane in image.planes) {
        allBytes.putUint8List(plane.bytes);
      }
      final bytes = allBytes.done().buffer.asUint8List();

      final metadata = InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: InputImageFormatValue.fromRawValue(image.format.raw) ?? InputImageFormat.nv21,
        bytesPerRow: image.planes[0].bytesPerRow,
      );

      return InputImage.fromBytes(bytes: bytes, metadata: metadata);
    }
  }

  @override
  void onClose() {
    cameraController?.dispose();
    _faceDetector.close();
    super.onClose();
  }
}