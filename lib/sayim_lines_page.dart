import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../api_service.dart';

class SayimLinesPage extends StatefulWidget {
  final int companyCode;
  final String officeCode;
  final int storeTypeCode;
  final String? storeCode;
  final String warehouseCode;
  final String? innerNumber;
  final List<Map<String, dynamic>>? existingLines;

  const SayimLinesPage({
    super.key,
    required this.companyCode,
    required this.officeCode,
    required this.storeTypeCode,
    this.storeCode,
    required this.warehouseCode,
    this.innerNumber,
    this.existingLines,
  });

  @override
  State<SayimLinesPage> createState() => _SayimLinesPageState();
}

class _SayimLinesPageState extends State<SayimLinesPage> {
  final List<Map<String, dynamic>> _lines = [];
  bool _isSending = false;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    if (widget.existingLines != null) {
      _lines.addAll(widget.existingLines!);
    }
  }

  // --- MANUEL ARAMA ---
  void _showManualSearch() {
    showDialog(
      context: context,
      builder: (ctx) {
        String query = "";
        List<Map<String, dynamic>> results = [];
        bool searching = false;
        bool hasSearched = false;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> doSearch() async {
              if (query.length < 2) return;
              FocusManager.instance.primaryFocus?.unfocus();
              setDialogState(() { searching = true; hasSearched = true; results = []; });
              
              final res = await ApiService.searchItems(query);
              
              if (context.mounted) {
                setDialogState(() { results = res; searching = false; });
              }
            }

            return AlertDialog(
              title: const Text("Ürün Ara"),
              content: SizedBox(
                width: double.maxFinite,
                height: MediaQuery.of(context).size.height * 0.6,
                child: Column(
                  children: [
                    TextField(
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: "Ad, Kod veya Barkod...",
                        suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: doSearch),
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (v) => query = v,
                      onSubmitted: (_) => doSearch(),
                    ),
                    const SizedBox(height: 10),
                    if (searching) const LinearProgressIndicator(),
                    Expanded(
                      child: results.isEmpty 
                        ? (hasSearched && !searching ? const Center(child: Text("Bulunamadı", style: TextStyle(color:Colors.grey))) : const SizedBox.shrink())
                        : ListView.separated(
                            itemCount: results.length,
                            separatorBuilder: (_,__) => const Divider(height: 1),
                            itemBuilder: (ctx, i) {
                              final item = results[i];
                              return ListTile(
                                title: Text(item["ItemCode"], style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text(item["ItemName"] ?? ""),
                                onTap: () {
                                  Navigator.pop(context);
                                  _onItemSelected(item["ItemCode"]); 
                                },
                              );
                            },
                          ),
                    )
                  ],
                ),
              ),
              actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text("KAPAT"))],
            );
          },
        );
      },
    );
  }

  // --- MİKTAR GÜNCELLEME ---
  void _editLine(int index) {
    final line = _lines[index];
    final qtyController = TextEditingController(text: line['Qty'].toString());

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("${line['ItemCode']} Güncelle"),
        content: TextField(
          controller: qtyController,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: "Yeni Miktar", border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("İPTAL")),
          FilledButton(
            onPressed: () {
              final newQty = int.tryParse(qtyController.text) ?? 0;
              if (newQty > 0) {
                setState(() => _lines[index]['Qty'] = newQty);
                Navigator.pop(ctx);
              }
            },
            child: const Text("GÜNCELLE"),
          )
        ],
      ),
    );
  }

  Future<void> _onItemSelected(String itemCode) async {
    setState(() => _isProcessing = true);
    final variants = await ApiService.getItemVariants(itemCode);
    setState(() => _isProcessing = false);

    if (variants.isEmpty) {
      if (!mounted) return;
      _showQtyDialog(itemCode, "", "");
    } else {
      if (!mounted) return;
      _showVariantDialog(itemCode, variants);
    }
  }

  void _showVariantDialog(String itemCode, List<Map<String, dynamic>> variants) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("$itemCode Varyant Seç"),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: variants.length,
            separatorBuilder: (_,__) => const Divider(),
            itemBuilder: (ctx, i) {
              final v = variants[i];
              return ListTile(
                title: Text("${v['ColorName']} (${v['ColorCode']})"),
                subtitle: Text("Beden: ${v['Dim1Name']}"),
                onTap: () {
                  Navigator.pop(context);
                  _showQtyDialog(itemCode, v['ColorCode'], v['ItemDim1Code']);
                },
              );
            },
          ),
        ),
      ),
    );
  }

  void _showQtyDialog(String itemCode, String colorCode, String dim1) {
    final qtyController = TextEditingController(text: "1");
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("$itemCode - $colorCode $dim1"),
        content: TextField(
          controller: qtyController,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: "Miktar", border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("İPTAL")),
          FilledButton(
            onPressed: () {
              final qty = int.tryParse(qtyController.text) ?? 1;
              Navigator.pop(context);
              _addLine(itemCode, colorCode, dim1, qty);
            },
            child: const Text("EKLE"),
          )
        ],
      ),
    );
  }

  void _addLine(String itemCode, String colorCode, String dim1, int qty) {
    setState(() {
      _lines.add({
        "ItemCode": itemCode,
        "ColorCode": colorCode,
        "ItemDim1Code": dim1,
        "ItemDim2Code": "",
        "ItemDim3Code": "",
        "Qty": qty,
        // Yeni eklenen satırda InnerLineID olmaz, güncellemede sorun çıkmaz
      });
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Eklendi"), duration: Duration(milliseconds: 500)));
  }

  Future<void> _scanBarcode() async {
    final controller = MobileScannerController();
    String? code;

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        contentPadding: EdgeInsets.zero,
        content: SizedBox(
          width: 300, height: 300,
          child: MobileScanner(
            controller: controller,
            onDetect: (capture) {
              final b = capture.barcodes.firstOrNull?.rawValue;
              if (b != null) {
                code = b;
                controller.stop();
                Navigator.pop(ctx);
              }
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("İPTAL"))],
      ),
    );

    if (code != null) {
      final res = await ApiService.lookupBarcode(code!);
      if (res != null && res["data"] != null) {
        final d = res["data"];
        if (!mounted) return;
        _showQtyDialog(d["ItemCode"], d["ColorCode"], d["ItemDim1Code"] ?? "");
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Barkod bulunamadı"), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _saveSayim() async {
    if (_lines.isEmpty) return;
    setState(() => _isSending = true);

    final header = {
      "CompanyCode": widget.companyCode,
      "OfficeCode": widget.officeCode,
      "StoreTypeCode": widget.storeTypeCode,
      "WarehouseCode": widget.warehouseCode,
      "StoreCode": widget.storeCode, // Opsiyonel (Eğer mağaza seçildiyse)
      "CreatedUserName": "ActVX_Mobile",
    };

    final result = await ApiService.sayimEkle(
      header: header,
      lines: _lines,
      innerNumber: widget.innerNumber, // Varsa güncelleme yapar
    );

    setState(() => _isSending = false);

    if (!mounted) return;
    if (result["success"] == true) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          title: const Text("✅ İşlem Başarılı"),
          content: Text(widget.innerNumber != null 
            ? "Sayım Güncellendi.\nNo: ${result['InnerNumber']}"
            : "Sayım Kaydedildi.\nNo: ${result['InnerNumber']}"),
          actions: [
            TextButton(
              onPressed: () { 
                Navigator.pop(context); 
                Navigator.pop(context); 
              }, 
              child: const Text("TAMAM")
            )
          ],
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Hata: ${result['message']}")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.innerNumber ?? "Yeni Sayım"),
            Text(widget.warehouseCode, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ],
        ),
      ),
      body: Column(
        children: [
          // Butonlar
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _scanBarcode,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text("BARKOD"),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50), 
                      backgroundColor: Colors.blue[900], 
                      foregroundColor: Colors.white
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _showManualSearch,
                    icon: const Icon(Icons.search),
                    label: const Text("MANUEL"),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50), 
                      backgroundColor: Colors.orange[800], 
                      foregroundColor: Colors.white
                    ),
                  ),
                ),
              ],
            ),
          ),
          
          if (_isProcessing) const LinearProgressIndicator(),

          // Liste
          Expanded(
            child: ListView.builder(
              itemCount: _lines.length,
              itemBuilder: (ctx, i) {
                final line = _lines[i];
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: ListTile(
                    onTap: () => _editLine(i),
                    leading: CircleAvatar(
                      backgroundColor: Colors.blue[100],
                      child: Text("${line['Qty']}", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue[900])),
                    ),
                    title: Text("${line['ItemCode']} - ${line['ColorCode']}"),
                    subtitle: Text("Beden: ${line['ItemDim1Code']}"),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit, color: Colors.blue),
                          onPressed: () => _editLine(i),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          onPressed: () => setState(() => _lines.removeAt(i)),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          // Kaydet Butonu
          Container(
            padding: const EdgeInsets.all(16),
            width: double.infinity,
            child: FilledButton(
              onPressed: _isSending ? null : _saveSayim,
              style: FilledButton.styleFrom(padding: const EdgeInsets.all(16), backgroundColor: Colors.green[700]),
              child: _isSending 
                ? const CircularProgressIndicator(color: Colors.white) 
                : Text(widget.innerNumber != null ? "GÜNCELLE VE KAYDET" : "SAYIMI KAYDET", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          )
        ],
      ),
    );
  }
}