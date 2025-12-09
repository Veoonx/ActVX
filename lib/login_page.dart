import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'session.dart';
import 'menu_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _u = TextEditingController();
  final _p = TextEditingController();
  bool rememberMe = false;
  bool loading = false;
  bool obscure = true;
  String deviceId = "";
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    _loadSavedLogin();
  }

  Future<void> _loadSavedLogin() async {
    final sp = await SharedPreferences.getInstance();

    deviceId = sp.getString("deviceId") ?? "dev_${DateTime.now().millisecondsSinceEpoch}";
    await sp.setString("deviceId", deviceId);

    rememberMe = sp.getBool("rememberMe") ?? false;

    if (rememberMe) {
      _u.text = sp.getString("savedUser") ?? "";
      _p.text = sp.getString("savedPass") ?? "";
    }

    setState(() {});
  }

  Future<void> _login() async {
    setState(() {
      loading = true;
      errorMessage = null;
    });

    final Session s = await ApiService.login(
      username: _u.text.trim(),
      password: _p.text.trim(),
      deviceId: deviceId,
    );

    setState(() => loading = false);

    if (!s.success) {
      setState(() => errorMessage = s.message ?? "Giriş başarısız.");
      return;
    }

    final sp = await SharedPreferences.getInstance();
    await sp.setBool("rememberMe", rememberMe);

    if (rememberMe) {
      await sp.setString("savedUser", _u.text.trim());
      await sp.setString("savedPass", _p.text.trim());
    } else {
      await sp.remove("savedUser");
      await sp.remove("savedPass");
    }

    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const MenuPage()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1A237E), Color(0xFF0D47A1)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Container(
                width: 340,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.13),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white.withOpacity(0.25)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      "ActVX",
                      style: TextStyle(fontSize: 30, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _u,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: "Kullanıcı Adı",
                        labelStyle: const TextStyle(color: Colors.white70),
                        enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white54)),
                        focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: Colors.white)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _p,
                      obscureText: obscure,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: "Şifre",
                        labelStyle: const TextStyle(color: Colors.white70),
                        suffixIcon: IconButton(
                          icon: Icon(obscure ? Icons.visibility : Icons.visibility_off, color: Colors.white70),
                          onPressed: () => setState(() => obscure = !obscure),
                        ),
                        enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white54)),
                        focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: Colors.white)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Checkbox(
                          value: rememberMe,
                          onChanged: (v) => setState(() => rememberMe = v!),
                          checkColor: Colors.black,
                          activeColor: Colors.white,
                        ),
                        const Text("Beni Hatırla", style: TextStyle(color: Colors.white)),
                      ],
                    ),
                    if (errorMessage != null) ...[
                      Text(errorMessage!, style: const TextStyle(color: Colors.amber)),
                      const SizedBox(height: 10),
                    ],
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: loading ? null : _login,
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
                        child: loading
                            ? const CircularProgressIndicator(color: Colors.black)
                            : const Text("Giriş Yap"),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
