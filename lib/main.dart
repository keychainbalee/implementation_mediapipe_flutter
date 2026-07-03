import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:implementasi_mediapipeface/app/routes/app_pages.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(
    GetMaterialApp(
      title: "Face Recognition Hybrid",
      initialRoute: AppPages.INITIAL,
      getPages: AppPages.routes,
      debugShowCheckedModeBanner: false,
    ),
  );
}