import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'screens/auth_register_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await MobileAds.instance.initialize();
  runApp(const XeOmApp());
}

class XeOmApp extends StatelessWidget {
  const XeOmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Xe Ôm Gần Đây',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const AuthRegisterScreen(),
    );
  }
}
