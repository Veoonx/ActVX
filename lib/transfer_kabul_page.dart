import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../api_service.dart';

class TransferKabulPage extends StatefulWidget {
  final String docNo;
  final String fromWarehouse;
  final String toWarehouse;
  final int type; // 1: Ofis Transfer, 2: Mağaza İrsaliye

  const TransferKabulPage({
    super.key,
    required this.docNo,
    required this.fromWarehouse,
    required this.toWarehouse,
    required this.type,
  });

  @override
  State<TransferKabulPage> createState() => _TransferKabulPageState();
}

class _TransferKabulPageState extends State<TransferKabulPage> {
  List<Map<String, dynamic>> _lines = [];
  bool _isLoading = true;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  // --- 1. Transfer Detaylarını Çek ---
  Future<void> _loadDetails() async {
    Map<String, dynamic>? result;

    // ✅ DÜZELTME: Type'a göre doğru tablodan veri çeken metodu seçiyoruz
    if (widget.type == 2) {
      // Type 2: Mağaza İrsaliyesi (trShipmentHeader)
      result = await ApiService.getTransfer(widget.docNo); 
    } else {
      // Type 1: Ofis Transferi (trInnerHeader)
      result = await ApiService.getStokTransfer(widget.docNo);
    }
    
    if (mounted) {
      if (result != null && result["success"] == true) {
        final List<dynamic> rawLines = result["lines"] ?? [];
        setState(() {
          _lines = rawLines.map((e) => {
            "ItemCode": e["ItemCode"],
            "ColorCode": e["ColorCode"],
            "ItemDim1Code": e["ItemDim1Code"],
            "ExpectedQty": (e["Qty"] as num).toInt(),
            "ScannedQty": 0,
          }).toList();
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Fiş detayları alınamadı (Tablo Hatası)."), backgroundColor: Colors.red)
        );
      }
    }
  }

  // --- 2. Barkod Okutma ---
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
      _processBarcode(code!);
    }
  }

  // --- 3. Barkod İşleme ---
  Future<void> _processBarcode(String barcode) async {
    final res = await ApiService.lookupBarcode(barcode);
    
    if (res != null && res["data"] != null) {
      final d = res["data"];
      final itemCode = d["ItemCode"];
      final colorCode = d["ColorCode"];
      final dim1 = d["ItemDim1Code"] ?? "";

      final index = _lines.indexWhere((line) => 
        line["ItemCode"] == itemCode && 
        line["ColorCode"] == colorCode && 
        line["ItemDim1Code"] == dim1
      );

      if (index != -1) {
        setState(() {
          _lines[index]["ScannedQty"] += 1;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("$itemCode Okundu (+1)"), backgroundColor: Colors.green, duration: const Duration(milliseconds: 600))
        );
      } else {
        _showErrorDialog("Bu ürün bu transfer fişinde YOK!\n\nKod: $itemCode");
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Barkod tanımsız!"), backgroundColor: Colors.red));
    }
  }

  void _showErrorDialog(String msg) {
    showDialog(
      context: context, 
      builder: (ctx) => AlertDialog(
        title: const Text("Hata", style: TextStyle(color: Colors.red)), 
        content: Text(msg), 
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("TAMAM"))],
      )
    );
  }

  // --- 4. Elle Miktar Düzenleme ---
  void _editQty(int index) {
    final line = _lines[index];
    final controller = TextEditingController(text: line["ScannedQty"].toString());

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("${line['ItemCode']} Miktar"),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(labelText: "Okunan Miktar", border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("İPTAL")),
          FilledButton(
            onPressed: () {
              final val = int.tryParse(controller.text);
              if (val != null && val >= 0) {
                setState(() => _lines[index]["ScannedQty"] = val);
                Navigator.pop(ctx);
              }
            }, 
            child: const Text("KAYDET")
          )
        ],
      ),
    );
  }

  // --- 5. Kaydet ve Gönder ---
  Future<void> _completeTransfer() async {
    bool hasMismatch = false;
    for (var line in _lines) {
      if (line["ScannedQty"] != line["ExpectedQty"]) {
        hasMismatch = true;
        break;
      }
    }

    if (hasMismatch) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text("Miktar Uyuşmazlığı ⚠️"),
          content: const Text(
            "Okunan miktarlar ile beklenen miktarlar tutmuyor.\n\n"
            "Onaylarsanız sadece okuttuğunuz miktar stoğa girecektir.\n"
            "Devam etmek istiyor musunuz?"
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("İPTAL")),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true), 
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              child: const Text("EVET, ONAYLA"),
            ),
          ],
        ),
      );
      if (proceed != true) return;
    }

    setState(() => _isSending = true);
    
    // API Çağrısı (widget.type parametresini de gönderiyoruz)
    final res = await ApiService.approveTransferItems(widget.docNo, widget.type, _lines);
    
    setState(() => _isSending = false);

    if (!mounted) return;

    if (res["success"] == true) {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text("✅ İşlem Başarılı"),
          content: Text(res["message"] ?? "Transfer onaylandı."),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx); 
                Navigator.pop(context, true); 
              }, 
              child: const Text("TAMAM")
            )
          ],
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Hata: ${res['message']}"), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    int totalExpected = _lines.fold(0, (sum, item) => sum + (item["ExpectedQty"] as int));
    int totalScanned = _lines.fold(0, (sum, item) => sum + (item["ScannedQty"] as int));
    double progress = totalExpected == 0 ? 0 : totalScanned / totalExpected;
    if (progress > 1) progress = 1;

    return Scaffold(
      appBar: AppBar(title: Text("Kontrol: ${widget.docNo}")),
      body: _isLoading 
        ? const Center(child: CircularProgressIndicator())
        : Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                color: Colors.blue[50],
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("Kaynak: ${widget.fromWarehouse}", style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text("Hedef: ${widget.toWarehouse}", style: const TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                    Column(
                      children: [
                        Text("$totalScanned / $totalExpected", style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.blue)),
                        const Text("OKUNAN", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))
                      ],
                    )
                  ],
                ),
              ),
              LinearProgressIndicator(value: progress, minHeight: 8, backgroundColor: Colors.grey[300], color: totalScanned >= totalExpected ? Colors.green : Colors.orange),
              
              Expanded(
                child: ListView.separated(
                  itemCount: _lines.length,
                  separatorBuilder: (ctx, i) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final line = _lines[i];
                    final expected = line["ExpectedQty"];
                    final scanned = line["ScannedQty"];
                    bool isMatch = scanned == expected;
                    bool isOver = scanned > expected;

                    return ListTile(
                      onTap: () => _editQty(i),
                      leading: CircleAvatar(
                        backgroundColor: isMatch ? Colors.green[100] : (isOver ? Colors.red[100] : Colors.grey[200]),
                        child: Icon(
                          isMatch ? Icons.check : (isOver ? Icons.priority_high : Icons.hourglass_empty),
                          color: isMatch ? Colors.green : (isOver ? Colors.red : Colors.grey),
                        ),
                      ),
                      title: Text("${line['ItemCode']} - ${line['ColorCode']}", style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text("Beden: ${line['ItemDim1Code']}"),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: isMatch ? Colors.green : (scanned == 0 ? Colors.grey[300] : Colors.orange),
                          borderRadius: BorderRadius.circular(12)
                        ),
                        child: Text(
                          "$scanned / $expected", 
                          style: TextStyle(fontWeight: FontWeight.bold, color: isMatch ? Colors.white : Colors.black87)
                        ),
                      ),
                    );
                  },
                ),
              ),

              Padding(
                padding: const EdgeInsets.all(12.0),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: ElevatedButton.icon(
                          onPressed: _scanBarcode, 
                          icon: const Icon(Icons.qr_code_scanner), 
                          label: const Text("BARKOD"),
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.blue[800], foregroundColor: Colors.white),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: ElevatedButton.icon(
                          onPressed: _isSending ? null : _completeTransfer, 
                          icon: const Icon(Icons.check_circle), 
                          label: _isSending 
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                            : const Text("ONAYLA"),
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.green[700], foregroundColor: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            ],
          ),
    );
  }
}