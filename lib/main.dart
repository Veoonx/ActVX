import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'api_service.dart';
import 'login_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ActVXApp());
}

class ActVXApp extends StatefulWidget {
  const ActVXApp({super.key});

  @override
  State<ActVXApp> createState() => _ActVXAppState();
}

class _ActVXAppState extends State<ActVXApp> with WidgetsBindingObserver {
  bool isBackground = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Uygulama arka plandan tamamen kapatılırken tetiklenir
    if (state == AppLifecycleState.detached) {
    print("UYGULAMA KAPATILDI/DETACHED -> Oturum Kapatılıyor.");
    ApiService.logout();
   }
 } 

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: LoginPage(),
    );
  }
}
