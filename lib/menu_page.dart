import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'login_page.dart';
import 'transfer_header_page.dart';
import 'magaza_transfer_page.dart';
import 'sayim_header_page.dart';
import 'transfer_fatura_page.dart';
import 'etiket_page.dart';
import 'bekleyen_transferler_page.dart';

class MenuPage extends StatefulWidget {
  const MenuPage({super.key});

  @override
  State<MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<MenuPage> {
  Map<String, List<dynamic>> groupedModules = {};
  String firmaAdi = "";
  String username = "";
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _loadMenu();
  }

  Future<void> _loadMenu() async {
    final sp = await SharedPreferences.getInstance();
    username = sp.getString("username") ?? "";
    firmaAdi = sp.getString("firmaAdi") ?? "";

    final uri = Uri.parse("${ApiService.centralBase}/menu/list?username=$username");
    
    try {
      final res = await http.get(uri, headers: {"Accept": "application/json"});
      final data = json.decode(utf8.decode(res.bodyBytes));
      
      if (data["success"] == true) {
        List<dynamic> rawList = data["data"] ?? [];
        Map<String, List<dynamic>> groups = {};
        for (var item in rawList) {
          String cat = item["kategori"] ?? "Diğer";
          if (!groups.containsKey(cat)) groups[cat] = [];
          groups[cat]!.add(item);
        }
        if (mounted) {
          setState(() {
            firmaAdi = data["firmaadi"] ?? firmaAdi;
            groupedModules = groups;
            loading = false;
          });
        }
      } else {
        if (mounted) setState(() => loading = false);
      }
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _logout() async {
    await ApiService.logout();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
  }

  // ✅ MENÜ YÖNLENDİRMELERİ
  Widget _getPage(String modulKodu) {
    print("Navigasyon İsteği: $modulKodu"); 

    switch (modulKodu) {
      
      // --- DAHİLİ SÜREÇLER ---
      case 'DAHILI_SAYIM': 
        return const SayimHeaderPage();
      case 'DAHILI_MAGAZA_TRANSFER': 
        return const MagazaTransferPage();
      case 'DAHILI_OFIS_TRANSFER': 
        return const TransferHeaderPage();
        
      // ✅ 1. OFİS TRANSFER ONAY (FİŞ)
      case 'ONAY_OFIS_FIS': 
      case 'DAHILI_OFIS_ONAY_FIS':
        return const BekleyenTransferlerPage(
          title: "Ofis Transfer Onay (Fiş)", 
          type: 1, // 1: Ofis Transfer
          mode: 'DOC' // Fiş Bazlı
        );

      // ✅ 2. OFİS TRANSFER ONAY (ÜRÜN)
      case 'ONAY_OFIS_URUN': 
      case 'DAHILI_OFIS_ONAY_URUN':
        return const BekleyenTransferlerPage(
          title: "Ofis Transfer Onay (Ürün)", 
          type: 1, // 1: Ofis Transfer
          mode: 'ITEM' // Ürün Bazlı
        );

      // ✅ 3. MAĞAZA İRSALİYE ONAY (FİŞ) - YENİ EKLENDİ
      case 'DAHILI_GELEN_ONAY_FIS': // SQL'deki kod
      case 'ONAY_MAGAZA_FIS':       // Alternatif kod
        return const BekleyenTransferlerPage(
          title: "Mağazaya Gelen İrsaliyeler (Fiş)", 
          type: 2, // 2: Mağaza İrsaliye
          mode: 'DOC' // Fiş Bazlı
        );

// ✅ 4. MAĞAZA İRSALİYE ONAY (ÜRÜN)
      case 'DAHILI_GELEN_ONAY_URUN': // SQL'den gelen kod bu
      case 'ONAY_MAGAZA_URUN':       // Yedek kod
        return const BekleyenTransferlerPage(
          title: "Mağaza Mal Kabul (Kontrollü)", 
          type: 2, // Type 2 = Mağaza İrsaliyesi (trShipment tabloları)
          mode: 'ITEM' // ITEM = Ürün bazlı detaylı okutma ekranını açar
        );
        
      // --- DİĞER ---
      case 'ALIS_FATURA': return const TransferFaturaPage(); 
      case 'SATIS_FATURA': return const TransferFaturaPage(); 
      case 'ETIKET_DOKUM': return const EtiketPage();

      default:
        return Scaffold(
          appBar: AppBar(title: Text(modulKodu)),
          body: Center(child: Text("$modulKodu modülü yapım aşamasında.")),
        );
    }
  }

  Icon _getCategoryIcon(String category) {
    switch (category) {
      case "Toptan Alış": return const Icon(Icons.shopping_cart, color: Colors.green);
      case "Toptan Satış": return const Icon(Icons.sell, color: Colors.orange);
      case "Dahili Süreç": return const Icon(Icons.sync_alt, color: Colors.blue);
      case "Etiket": return const Icon(Icons.qr_code, color: Colors.purple);
      default: return const Icon(Icons.folder, color: Colors.grey);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("ActVX - $firmaAdi"),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(8),
                children: groupedModules.entries.map((entry) {
                  final categoryName = entry.key;
                  final modulesList = entry.value;

                  return Card(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    elevation: 2,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    child: ExpansionTile(
                      initiallyExpanded: false, 
                      leading: _getCategoryIcon(categoryName),
                      title: Text(
                        categoryName,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      children: modulesList.map((m) {
                        return ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.only(left: 24, right: 16),
                          leading: const Icon(Icons.circle, size: 8, color: Colors.blueGrey),
                          title: Text(
                            m["modulAdi"] ?? "İsimsiz Modül",
                            style: const TextStyle(fontSize: 15),
                          ),
                          trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.grey),
                          onTap: () {
                            final String code = m["modulKodu"] ?? "";
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => _getPage(code)),
                            );
                          },
                        );
                      }).toList(),
                    ),
                  );
                }).toList(),
              ),
      ),
    );
  }
}