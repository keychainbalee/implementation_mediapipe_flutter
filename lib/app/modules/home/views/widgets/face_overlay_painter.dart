import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class FaceOverlayPainter extends CustomPainter {
  final List<Face> faces;
  final Size absoluteImageSize;
  final bool isFrontCamera;

  FaceOverlayPainter({
    required this.faces,
    required this.absoluteImageSize,
    this.isFrontCamera = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Hitung rasio penskalaan koordinat gambar kamera ke layar HP
    final double scaleX = size.width / absoluteImageSize.width;
    final double scaleY = size.height / absoluteImageSize.height;

    // Desain Pen untuk sudut (Corner Bracket) agar terlihat premium dan futuristik (neon cyan)
    final cornerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round
      ..color = Colors.cyanAccent;

    // --- GAMBAR KOTAK WAJAH ---
    for (Face face in faces) {
      double left = face.boundingBox.left * scaleX;
      double right = face.boundingBox.right * scaleX;

      // Cerminkan koordinat X jika menggunakan kamera depan agar sesuai dengan preview cermin
      if (isFrontCamera) {
        final double tempLeft = left;
        left = size.width - right;
        right = size.width - tempLeft;
      }

      final double top = face.boundingBox.top * scaleY;
      final double bottom = face.boundingBox.bottom * scaleY;

      // Buat Rect dengan sedikit margin agar lebih rapi melingkari wajah
      final rect = Rect.fromLTRB(left, top, right, bottom);
      
      // Gambarkan kotak transparan tipis di belakang
      final backgroundPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.white.withValues(alpha: 0.2);
      canvas.drawRect(rect, backgroundPaint);

      // Menggambar 4 sudut siku-siku (high-tech overlay)
      final double cornerLength = (rect.width * 0.15).clamp(15.0, 30.0);
      
      // Top-Left corner
      canvas.drawLine(Offset(rect.left, rect.top), Offset(rect.left + cornerLength, rect.top), cornerPaint);
      canvas.drawLine(Offset(rect.left, rect.top), Offset(rect.left, rect.top + cornerLength), cornerPaint);

      // Top-Right corner
      canvas.drawLine(Offset(rect.right, rect.top), Offset(rect.right - cornerLength, rect.top), cornerPaint);
      canvas.drawLine(Offset(rect.right, rect.top), Offset(rect.right, rect.top + cornerLength), cornerPaint);

      // Bottom-Left corner
      canvas.drawLine(Offset(rect.left, rect.bottom), Offset(rect.left + cornerLength, rect.bottom), cornerPaint);
      canvas.drawLine(Offset(rect.left, rect.bottom), Offset(rect.left, rect.bottom - cornerLength), cornerPaint);

      // Bottom-Right corner
      canvas.drawLine(Offset(rect.right, rect.bottom), Offset(rect.right - cornerLength, rect.bottom), cornerPaint);
      canvas.drawLine(Offset(rect.right, rect.bottom), Offset(rect.right, rect.bottom - cornerLength), cornerPaint);
    }
  }

  @override
  bool shouldRepaint(covariant FaceOverlayPainter oldDelegate) {
    return oldDelegate.faces != faces || oldDelegate.isFrontCamera != isFrontCamera;
  }
}