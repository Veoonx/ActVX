import 'package:flutter/material.dart';
import 'api_service.dart';
import 'transfer_kabul_page.dart';

class BekleyenTransferlerPage extends StatefulWidget {
  final String title;
  final int type; // 1: Ofis Transfer, 2: Mağaza İrsaliye
  final String mode; // 'DOC': Fiş Bazlı, 'ITEM': Ürün Bazlı

  const BekleyenTransferlerPage({
    super.key,
    required this.title,
    required this.type,
    required this.mode,
  });

  @override
  State<BekleyenTransferlerPage> createState() => _BekleyenTransferlerPageState();
}

class _BekleyenTransferlerPageState extends State<BekleyenTransferlerPage> {
  List<Map<String, dynamic>> list = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => loading = true);
    final data = await ApiService.getPendingTransfers(widget.type);
    
    if (mounted) {
      setState(() {
        list = data;
        loading = false;
      });
    }
  }

  // --- TIKLAMA YÖNETİCİSİ ---
  void _onCardTap(Map<String, dynamic> item) {
    print("📢 TIKLANDI: ${item['DocNo']} - Mod: ${widget.mode}");
    
    // GÖRSEL GERİ BİLDİRİM
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Seçildi: ${item['DocNo']}"), 
        duration: const Duration(milliseconds: 300),
        backgroundColor: Colors.blueGrey,
      )
    );

    if (widget.mode == 'ITEM') {
      _goToDetail(item);
    } else {
      _approveDoc(item["DocNo"]);
    }
  }

  // --- FİŞ BAZLI HIZLI ONAY ---
  Future<void> _approveDoc(String docNo) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Hızlı Onay"),
        content: Text("$docNo numaralı fişi kontrol etmeden onaylıyor musunuz?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("İPTAL")),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true), 
            style: FilledButton.styleFrom(backgroundColor: Colors.green),
            child: const Text("ONAYLA"),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => loading = true);
    
    // ✅ HATA BURADAYDI, DÜZELTİLDİ: widget.type eklendi
    final res = await ApiService.approveTransferDoc(docNo, widget.type);
    
    setState(() => loading = false);

    if (!mounted) return;
    
    if (res["success"] == true) {
      _showMessage("Transfer Başarıyla Onaylandı ✅", Colors.green);
      _loadData(); 
    } else {
      _showError(res['message']);
    }
  }

  void _showMessage(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: color)
    );
  }

  void _showError(String? msg) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Hata"),
        content: Text(msg ?? "İşlem başarısız."),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("TAMAM"))],
      ),
    );
  }

  // --- ÜRÜN BAZLI KONTROL SAYFASINA GİT ---
  void _goToDetail(Map<String, dynamic> item) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TransferKabulPage(
          docNo: item["DocNo"],
          fromWarehouse: item["FromWarehouse"],
          toWarehouse: item["ToWarehouse"],
          type: widget.type,
        ),
      ),
    ).then((val) {
      if (val == true) _loadData(); 
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : list.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.check_circle_outline, size: 64, color: Colors.grey),
                      const SizedBox(height: 16),
                      Text("Bekleyen işlem yok.", style: TextStyle(color: Colors.grey[600], fontSize: 16)),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(8),
                    itemCount: list.length,
                    itemBuilder: (ctx, i) {
                      final item = list[i];
                      
                      // 🔥 GARANTİ YÖNTEM: GestureDetector 🔥
                      return GestureDetector(
                        onTap: () => _onCardTap(item),
                        behavior: HitTestBehavior.opaque, 
                        child: Card(
                          elevation: 4,
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Row(
                              children: [
                                // SOL İKON
                                CircleAvatar(
                                  radius: 24,
                                  backgroundColor: Colors.blue[50],
                                  child: Icon(
                                    widget.mode == 'ITEM' ? Icons.playlist_add_check : Icons.inventory_2, 
                                    color: Colors.blue[800],
                                    size: 28,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                
                                // ORTA BİLGİLER
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item["DocNo"] ?? "", 
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          const Icon(Icons.warehouse, size: 14, color: Colors.grey),
                                          const SizedBox(width: 4),
                                          Text(
                                            "${item['FromWarehouse']} -> ${item['ToWarehouse']}",
                                            style: const TextStyle(fontSize: 13, color: Colors.black87),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        "Tarih: ${item['Date']}",
                                        style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                                      ),
                                    ],
                                  ),
                                ),

                                // SAĞ İKON/BUTON
                                if (widget.mode == 'DOC')
                                  IgnorePointer(
                                    child: ElevatedButton(
                                      onPressed: () {}, 
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.green, 
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: const Text("ONAYLA", style: TextStyle(fontSize: 12)),
                                    ),
                                  )
                                else
                                  const Icon(Icons.arrow_forward_ios, size: 18, color: Colors.grey),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}