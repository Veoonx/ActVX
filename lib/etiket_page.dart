import 'package:flutter/material.dart';

class EtiketPage extends StatelessWidget {
  const EtiketPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Ürün Etiket Dökümü"),
      ),
      body: const Center(
        child: Text("Etiket Sayfası"),
      ),
    );
  }
}