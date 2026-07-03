import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/home_controller.dart';
import 'widgets/face_overlay_painter.dart';

class HomeView extends GetView<HomeController> {
  const HomeView({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // Mendapatkan ukuran layar untuk kalkulasi responsif pencerminan koordinat
    final screenSize = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          'Face Recognition (Hybrid AI)',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        backgroundColor: Colors.blueAccent,
        centerTitle: true,
        elevation: 0,
      ),
      body: Obx(() {
        // 1. Loading jika kamera belum siap
        if (!controller.isCameraInitialized.value) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(color: Colors.blueAccent),
                SizedBox(height: 16),
                Text(
                  'Menginisialisasi Kamera & Model...',
                  style: TextStyle(color: Colors.white, fontSize: 16),
                ),
              ],
            ),
          );
        }

        // 2. Tampilan Utama saat Kamera Aktif
        return Stack(
          fit: StackFit.expand,
          children: [
            // Layer Belakang: Aliran Kamera Live (Hanya dibangun sekali ketika kamera aktif)
            Transform.scale(
              scale: 1.0,
              child: Center(
                child: CameraPreview(controller.cameraController!),
              ),
            ),

            // Layer Depan: CustomPaint untuk menggambar Bounding Box Wajah (Reaktif via Obx terpisah)
            Obx(() => CustomPaint(
              size: screenSize,
              painter: FaceOverlayPainter(
                faces: controller.detectedFaces.toList(),
                absoluteImageSize: Size(
                  controller.cameraController!.value.previewSize!.height,
                  controller.cameraController!.value.previewSize!.width,
                ),
                isFrontCamera: controller.cameraController?.description.lensDirection == CameraLensDirection.front,
              ),
            )),

            // Layer Info Status Komputasi (Reaktif via Obx terpisah)
            Positioned(
              bottom: 30,
              left: 20,
              right: 20,
              child: Obx(() {
                final hasFace = controller.detectedFaces.isNotEmpty;
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white24, width: 1),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            hasFace ? Icons.face : Icons.person_search,
                            color: hasFace ? Colors.greenAccent : Colors.amberAccent,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            hasFace ? 'Wajah Terdeteksi' : 'Mencari Wajah...',
                            style: const TextStyle(color: Colors.white, fontSize: 14),
                          ),
                        ],
                      ),
                      // Indikator Status Pipeline Deteksi
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: controller.isProcessing.value ? Colors.orange : Colors.green,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ],
        );
      }),
    );
  }
}