import 'package:flutter/material.dart';
import '../api_service.dart';
import 'transfer_lines_page.dart';

class TransferHeaderPage extends StatefulWidget {
  const TransferHeaderPage({super.key});

  @override
  State<TransferHeaderPage> createState() => _TransferHeaderPageState();
}

class _TransferHeaderPageState extends State<TransferHeaderPage> {
  List<Map<String, String>> allWarehouses = [];
  String? fromWarehouse;
  String? toWarehouse;
  
  final TextEditingController _docNoController = TextEditingController();
  bool _isLoadingDoc = false;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _loadWarehouses();
  }

  Future<void> _loadWarehouses() async {
    final list = await ApiService.warehouses(onlyOffice: true);
    if (mounted) {
      setState(() {
        allWarehouses = list;
        loading = false;
      });
    }
  }

  // --- FİŞ ÇAĞIRMA (GÜNCELLENDİ) ---
  Future<void> _loadDocument() async {
    final docNo = _docNoController.text.trim();
    if (docNo.isEmpty) return;

    setState(() => _isLoadingDoc = true);
    FocusScope.of(context).unfocus();

    // 1. API'den Veriyi Çek
    final result = await ApiService.getStokTransfer(docNo);
    setState(() => _isLoadingDoc = false);

    // 2. Hata Kontrolü
    if (result == null || result["success"] != true) {
      String msg = result?["message"] ?? "Fiş bulunamadı veya bağlantı hatası!";
      if(mounted) _showErrorDialog(msg);
      return;
    }

    final header = result["header"];
    final List<dynamic> lines = result["lines"]; 

    final fromW = header["FromWarehouse"];
    final toW = header["ToWarehouse"];

    setState(() {
      if (allWarehouses.any((w) => w["code"] == fromW)) fromWarehouse = fromW;
      if (allWarehouses.any((w) => w["code"] == toW)) toWarehouse = toW;
    });

    // 3. VERİYİ PARSE ET (KRİTİK KISIM)
    // C#'tan gelen yapıyı (Group ve SubItems dahil) koruyarak listeye çeviriyoruz.
    final List<Map<String, dynamic>> parsedLines = [];

    for (var item in lines) {
      // Gelen her satırı Map'e çevir
      Map<String, dynamic> mapItem = Map<String, dynamic>.from(item);
      
      // Qty alanını güvenli bir şekilde double yap
      if (mapItem["Qty"] != null) {
        mapItem["Qty"] = double.tryParse(mapItem["Qty"].toString()) ?? 0.0;
      }

      // isGroup kontrolü (API'den bool veya string gelebilir, garantiye alalım)
      bool isGroup = false;
      if (mapItem["isGroup"] != null) {
         String gVal = mapItem["isGroup"].toString().toLowerCase();
         if (gVal == "true" || gVal == "1") isGroup = true;
      }
      mapItem["isGroup"] = isGroup;

      // Eğer Grup ise (Lot), altındaki subItems listesini de düzeltelim
      if (isGroup && mapItem["subItems"] != null) {
         List<dynamic> rawSubs = mapItem["subItems"];
         // Alt listeyi de güvenli Map listesine çevir
         mapItem["subItems"] = rawSubs.map((s) {
            var sMap = Map<String, dynamic>.from(s);
            if(sMap["Qty"] != null) {
               sMap["Qty"] = double.tryParse(sMap["Qty"].toString()) ?? 0.0;
            }
            return sMap;
         }).toList();
      }

      parsedLines.add(mapItem);
    }

    if(mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Fiş Yüklendi: ${parsedLines.length} kalem"), backgroundColor: Colors.green));
      _goNext(existingLines: parsedLines, docNo: docNo);
    }
  }

  void _goNext({List<Map<String, dynamic>>? existingLines, String? docNo}) {
    if (fromWarehouse == null || toWarehouse == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Lütfen depoları seçiniz.")));
      return;
    }
    if (fromWarehouse == toWarehouse) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Kaynak ve Hedef aynı olamaz!")));
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TransferLinesPage(
          fromWarehouse: fromWarehouse!,
          toWarehouse: toWarehouse!,
          existingLines: existingLines,
          existingDocNo: docNo,
        ),
      ),
    );
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Hata"),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Tamam"))
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Depolar Arası Transfer")),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Card(
                    color: Colors.blue[50],
                    child: Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _docNoController,
                              decoration: const InputDecoration(
                                labelText: "Fiş No (Düzenleme)",
                                hintText: "Örn: 1-WT-50",
                                border: OutlineInputBorder(),
                                filled: true, fillColor: Colors.white,
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: _isLoadingDoc ? null : _loadDocument,
                            icon: _isLoadingDoc 
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white))
                              : const Icon(Icons.download),
                          )
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(labelText: "Çıkış Deposu", border: OutlineInputBorder()),
                    value: fromWarehouse,
                    items: allWarehouses.map((w) => DropdownMenuItem(value: w["code"], child: Text("${w["name"]} (${w["code"]})"))).toList(),
                    onChanged: (v) => setState(() => fromWarehouse = v),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(labelText: "Hedef Depo", border: OutlineInputBorder()),
                    value: toWarehouse,
                    items: allWarehouses.map((w) => DropdownMenuItem(value: w["code"], child: Text("${w["name"]} (${w["code"]})"))).toList(),
                    onChanged: (v) => setState(() => toWarehouse = v),
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      onPressed: () => _goNext(),
                      child: const Text("DEVAM ET"),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}