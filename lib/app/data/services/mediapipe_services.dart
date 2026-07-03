import 'dart:ui';
import 'dart:typed_data';
import 'package:get/get.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

class MediaPipeService extends GetxService {
  Interpreter? _interpreter;
  bool isModelLoaded = false;
  final int inputSize = 256;

  Future<MediaPipeService> init() async {
    await _loadModel();
    return this;
  }

  Future<void> _loadModel() async {
    try {
      _interpreter = await Interpreter.fromAsset('assets/face_landmark.tflite');
      isModelLoaded = true;
      print("🎯 [MediaPipeService] Model face_landmark.tflite berhasil dimuat!");
    } catch (e) {
      print("❌ [MediaPipeService] Gagal memuat model TFLite dari asset: $e");
    }
  }

  /// Memproses array byte NV21, merotasi Y-plane, meng-crop area wajah berdasarkan bounding box,
  /// dan mengubahnya langsung ke tensor input float32 [1, 256, 256, 3] untuk model landmark.
  Future<List<dynamic>> extractLandmarksFromNV21(
    Uint8List nv21Bytes, 
    int width, 
    int height,
    Rect boundingBox,
    InputImageRotation rotation,
  ) async {
    if (!isModelLoaded || _interpreter == null) return [];

    try {
      final int ySize = width * height;
      final Uint8List yPlane = nv21Bytes.sublist(0, ySize);

      // 1. Rotasi Y-plane ke orientasi layar HP yang aktif (Portrait)
      final Uint8List rotatedY = _rotateYPlane(yPlane, width, height, rotation);
      int rotatedWidth = width;
      int rotatedHeight = height;
      if (rotation == InputImageRotation.rotation90deg || rotation == InputImageRotation.rotation270deg) {
        rotatedWidth = height;
        rotatedHeight = width;
      }

      // 2. Crop area wajah berdasarkan bounding box ML Kit dan perkecil ke 256x256
      var inputTensor = [
        _cropAndResizeYPlane(rotatedY, rotatedWidth, rotatedHeight, boundingBox, inputSize)
      ];

      // Dapatkan spesifikasi semua output tensor dari model
      final outputTensors = _interpreter!.getOutputTensors();
      
      // Siapkan alokasi penampung dinamis untuk semua output tensor agar tidak ada Null Check Operator error
      final Map<int, Object> outputTensor = {};
      int landmarkTensorIdx = 0;
      
      for (int i = 0; i < outputTensors.length; i++) {
        outputTensor[i] = _createBufferForShape(outputTensors[i].shape);
        // Cari index tensor yang menampung 1404 koordinat landmark (468 * 3)
        if (outputTensors[i].shape.contains(1404)) {
          landmarkTensorIdx = i;
        }
      }

      // Jalankan kalkulasi interpreter di level C++ native
      _interpreter!.runForMultipleInputs([inputTensor], outputTensor);

      // Ambil data output landmark yang sudah di-flatten secara aman
      final List<double> flatOutput = _flattenList(outputTensor[landmarkTensorIdx]);

      // Rekonstruksi data flat ke dalam format 468 titik landmark [x, y, z]
      final List<List<double>> landmarks = [];
      for (int i = 0; i < 468; i++) {
        final int idx = i * 3;
        if (idx + 2 < flatOutput.length) {
          landmarks.add([
            flatOutput[idx],     // x
            flatOutput[idx + 1], // y
            flatOutput[idx + 2], // z
          ]);
        }
      }

      return landmarks;
    } catch (e) {
      print("❌ [MediaPipeService] Gagal memproses tensor: $e");
      return [];
    }
  }

  Uint8List _rotateYPlane(Uint8List src, int width, int height, InputImageRotation rotation) {
    final int size = width * height;
    final Uint8List dest = Uint8List(size);
    if (rotation == InputImageRotation.rotation90deg) {
      int destIdx = 0;
      for (int x = 0; x < width; x++) {
        for (int y = height - 1; y >= 0; y--) {
          dest[destIdx++] = src[y * width + x];
        }
      }
      return dest;
    } else if (rotation == InputImageRotation.rotation270deg) {
      int destIdx = 0;
      for (int x = width - 1; x >= 0; x--) {
        for (int y = 0; y < height; y++) {
          dest[destIdx++] = src[y * width + x];
        }
      }
      return dest;
    } else if (rotation == InputImageRotation.rotation180deg) {
      int destIdx = 0;
      for (int i = size - 1; i >= 0; i--) {
        dest[destIdx++] = src[i];
      }
      return dest;
    }
    return src; // rotation0deg
  }

  List<List<List<double>>> _cropAndResizeYPlane(
    Uint8List rotatedY, 
    int rotatedWidth, 
    int rotatedHeight, 
    Rect box, 
    int targetSize,
  ) {
    int left = box.left.toInt().clamp(0, rotatedWidth - 1);
    int top = box.top.toInt().clamp(0, rotatedHeight - 1);
    int right = box.right.toInt().clamp(0, rotatedWidth - 1);
    int bottom = box.bottom.toInt().clamp(0, rotatedHeight - 1);
    
    int boxWidth = right - left;
    int boxHeight = bottom - top;
    
    if (boxWidth <= 0 || boxHeight <= 0) {
      return List.generate(targetSize, (y) => List.generate(targetSize, (x) => List.filled(3, 0.0)));
    }

    return List.generate(
      targetSize,
      (y) => List.generate(
        targetSize,
        (x) {
          int srcX = left + (x * boxWidth / targetSize).toInt();
          int srcY = top + (y * boxHeight / targetSize).toInt();
          
          int idx = (srcY * rotatedWidth) + srcX;
          double r = rotatedY[idx.clamp(0, rotatedY.length - 1)] / 255.0;
          return [r, r, r];
        },
      ),
    );
  }

  dynamic _createBufferForShape(List<int> shape) {
    if (shape.isEmpty) return 0.0;
    return _createBufferForShapeRecursive(shape, 0);
  }

  dynamic _createBufferForShapeRecursive(List<int> shape, int index) {
    int size = shape[index];
    if (index == shape.length - 1) {
      return List<double>.filled(size, 0.0);
    }
    return List.generate(size, (i) => _createBufferForShapeRecursive(shape, index + 1));
  }

  List<double> _flattenList(dynamic nestedList) {
    final List<double> result = [];
    if (nestedList is List) {
      for (var element in nestedList) {
        if (element is num) {
          result.add(element.toDouble());
        } else {
          result.addAll(_flattenList(element));
        }
      }
    }
    return result;
  }

  @override
  void onClose() {
    _interpreter?.close();
    super.onClose();
  }
}