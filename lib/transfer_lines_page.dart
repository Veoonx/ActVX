import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api_service.dart';

class TransferLinesPage extends StatefulWidget {
  final String fromWarehouse;
  final String toWarehouse;
  final List<Map<String, dynamic>>? existingLines;
  final String? existingDocNo;

  const TransferLinesPage({
    super.key,
    required this.fromWarehouse,
    required this.toWarehouse,
    this.existingLines,
    this.existingDocNo,
  });

  @override
  State<TransferLinesPage> createState() => _TransferLinesPageState();
}

class _TransferLinesPageState extends State<TransferLinesPage> {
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

  // ✅ TOPLAM MİKTAR HESAPLAMA
  double get _totalQty {
    double total = 0;
    for (var line in _lines) {
      if (line["isGroup"] == true) {
        double packQty = (line["Qty"] as num).toDouble();
        List<dynamic> subs = line["subItems"] ?? [];
        double subTotal = 0;
        for (var s in subs) {
          subTotal += (s["Qty"] as num).toDouble();
        }
        total += (packQty * subTotal);
      } else {
        total += (line["Qty"] as num).toDouble();
      }
    }
    return total;
  }

  // ✅ YARDIMCI: Sepetteki Mevcut Miktarı Hesapla (Sanal Stok Kontrolü İçin)
  double _getExistingQtyInBasket({String? itemCode, String? colorCode, String? dim1, String? lotCode}) {
    double total = 0;
    for (var line in _lines) {
      // Lot ise LotCode'a bak
      if (lotCode != null && lotCode.isNotEmpty) {
        // Hem LotCode (S-L) hem de okutulan Barkod (L00...) üzerinden kontrol edebiliriz
        // Garanti olsun diye LotCode eşitliğine bakıyoruz
        if (line['LotCode'] == lotCode || (line['LotBarcode'] != null && line['LotBarcode'] == lotCode)) {
           // Lot satırlarında Qty paket sayısıdır. 
           // Ancak API'ye sorarken 'Paket Sayısı' soracağımız için burada paket sayısını topluyoruz.
           total += (line['Qty'] as num).toDouble();
        }
      } 
      // Normal ürün ise varyant özelliklerine bak
      else {
        if (line['ItemCode'] == itemCode && 
            line['ColorCode'] == colorCode && 
            line['ItemDim1Code'] == dim1) {
          total += (line['Qty'] as num).toDouble();
        }
      }
    }
    return total;
  }

  // ... (MANUEL ARAMA KISMI AYNEN KALIYOR) ...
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
                        hintText: "Ad veya Barkod...",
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
                          ? (hasSearched && !searching ? const Center(child: Text("Bulunamadı", style: TextStyle(color: Colors.grey))) : const SizedBox.shrink())
                          : ListView.separated(
                              itemCount: results.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (ctx, i) {
                                final item = results[i];
                                return ListTile(
                                  title: Text(item["ItemCode"], style: const TextStyle(fontWeight: FontWeight.bold)),
                                  subtitle: Text(item["ItemName"] ?? ""),
                                  onTap: () {
                                    Navigator.pop(context);
                                    _onItemSelected(item, scannedBarcode: null);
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

  // ========================================================================
  // 2. SATIR DÜZENLEME
  // ========================================================================
  void _editLine(int index) {
    final line = _lines[index];

    if (line['isGroup'] == true) {
      _showGroupDetails(line);
      return;
    }

    if (line['SerialNumberCode'] != null && line['SerialNumberCode'].toString().isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Seri Numaralı ürün miktarı değiştirilemez. Silip tekrar okutunuz.")));
      return;
    }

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
              final newQty = double.tryParse(qtyController.text) ?? 0;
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

  // ✅ LOT DETAY PENCERESİ (UI Düzeltmesi)
  void _showGroupDetails(Map<String, dynamic> groupLine) {
    List<dynamic> subItems = groupLine['subItems'] ?? [];
    String realLot = groupLine['LotCode'] ?? ""; 
    String barcode = groupLine['LotBarcode'] ?? ""; 

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Lot Detayı", style: TextStyle(fontSize: 18)),
            Text("Barkod: $barcode", style: const TextStyle(fontSize: 12, color: Colors.grey)),
            Text("Kod: $realLot", style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.blue)),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: subItems.length,
            separatorBuilder: (_, __) => const Divider(),
            itemBuilder: (context, index) {
              var item = subItems[index];
              return ListTile(
                dense: true,
                title: Text("${item['ItemCode']} - ${item['ColorCode']}"),
                subtitle: Text("Beden: ${item['ItemDim1Code']}"),
                trailing: Text("Adet: ${item['Qty']}", style: const TextStyle(fontWeight: FontWeight.bold)),
              );
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("KAPAT"))],
      ),
    );
  }

  // ========================================================================
  // 3. BARKOD OKUMA (LOT KONTROLLÜ + SEPET SAYIMI)
  // ========================================================================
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
                code = b.trim();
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
      setState(() => _isProcessing = true);

      // ----------------------------------------------------------------------
      // A) LOT BARKODU KONTROLÜ
      // ----------------------------------------------------------------------
      
      // 1. Önce sepette bu barkoddan (veya lottan) kaç paket var sayıyoruz.
      // Henüz gerçek LotCode'u bilmiyoruz (API dönecek), bu yüzden 'code' (barkod) üzerinden
      // bir ön sayım yapıyoruz. Kullanıcı aynı barkodu okutuyorsa sayar.
      int existingPacks = 0;
      for(var l in _lines) {
         if(l['LotBarcode'] == code) { 
             existingPacks += (l['Qty'] as num).toInt(); 
         }
      }

      // 2. API'ye "Mevcut + 1" kadar stok var mı diye soruyoruz (Multiplier)
      final stockCheck = await ApiService.checkLotInventory(
        warehouse: widget.fromWarehouse,
        barcode: code!,
        multiplier: existingPacks + 1, // <--- KRİTİK EKLENTİ
      );

      if (stockCheck["success"] == true) {
        if (stockCheck["data"] != null) {
          if (stockCheck["permit"] == true) {
            
            var rawData = List<dynamic>.from(stockCheck["data"]);
            
            // C#'tan gelen "LotCode" (S-L) bilgisini alıyoruz
            String realLotCode = "";
            if (rawData.isNotEmpty) {
               realLotCode = rawData.first["LotCode"]?.toString() ?? code!;
            }

            // Gelen veriyi Flutter modeline çevir
            List<Map<String, dynamic>> mappedList = rawData.map((e) {
              return {
                "ItemCode": e["Item"],
                "ColorCode": e["Color"],
                "ItemDim1Code": e["Dim1"],
                "Qty": e["Qty"],
                "LotCode": realLotCode
              };
            }).toList();

            _addLotGroup(code!, realLotCode, mappedList);
            
            setState(() => _isProcessing = false);
            return;
          } else {
             // Stok Yetersiz
             setState(() => _isProcessing = false);
             if (mounted) _showErrorDialog(stockCheck["message"] ?? "Stok Yetersiz.");
             return;
          }
        }
      }

      // ----------------------------------------------------------------------
      // B) NORMAL BARKOD
      // ----------------------------------------------------------------------
      final resEan = await ApiService.lookupBarcode(code!);
      if (resEan != null && resEan["data"] != null) {
        setState(() => _isProcessing = false);
        if (!mounted) return;
        _onItemSelected(resEan["data"], scannedBarcode: code);
        return;
      }

      // ----------------------------------------------------------------------
      // C) SERİ NO (Sepet Kontrolü Dahil)
      // ----------------------------------------------------------------------
      if (!mounted) return;
      
      // Seri numarasında "Multiplier" olmaz, "Already Exists" olur.
      bool exists = _lines.any((e) => e['SerialNumberCode'] == code);
      if (exists) {
         setState(() => _isProcessing = false);
         if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Bu seri numarası zaten listede!"), backgroundColor: Colors.orange));
         return;
      }

      await _validateAndAddDirectSerial(code!);
      if (mounted && _isProcessing) setState(() => _isProcessing = false);
    }
  }

  // ✅ LOT EKLEME
  void _addLotGroup(String scannedBarcode, String realLotCode, List<Map<String, dynamic>> subItems) {
    String mainItemCode = "LOT";
    String mainColor = "";

    if (subItems.isNotEmpty) {
      mainItemCode = subItems.first["ItemCode"] ?? "LOT";
      mainColor = subItems.first["ColorCode"] ?? "";
    }

    setState(() {
      _lines.add({
        "isGroup": true,
        "LotBarcode": scannedBarcode, // L000... (Ekranda göstermek için)
        "LotCode": realLotCode,       // S-L      (Veritabanı için)
        "ItemCode": mainItemCode,     // 1010004
        "ColorCode": mainColor,
        "ItemDim1Code": "ASORTİ",
        "Qty": 1.0,
        "subItems": subItems
      });
    });

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Lot Eklendi: $realLotCode"), backgroundColor: Colors.green));
  }

  // ========================================================================
  // 4. NORMAL ÜRÜN İŞLEMLERİ (SEPET KONTROLÜ EKLENDİ)
  // ========================================================================
  Future<void> _onItemSelected(Map<String, dynamic> itemData, {String? scannedBarcode}) async {
    final itemCode = itemData["ItemCode"];
    final bool isSerial = (itemData["UseSerialNumber"] == true);
    final bool isLot = (itemData["UseBatch"] == true);
    String fixedColor = itemData["ColorCode"]?.toString() ?? "";
    String fixedDim1 = itemData["ItemDim1Code"]?.toString() ?? "";

    if (isSerial || (fixedColor.isNotEmpty)) {
      _processItemAdd(itemCode, fixedColor, fixedDim1, isSerial, isLot, scannedBarcode: scannedBarcode);
      return;
    }
    setState(() => _isProcessing = true);
    final variants = await ApiService.getItemVariants(itemCode);
    setState(() => _isProcessing = false);

    if (variants.isEmpty) {
      if (!mounted) return;
      _processItemAdd(itemCode, "", "", isSerial, isLot, scannedBarcode: scannedBarcode);
    } else {
      if (!mounted) return;
      _showVariantDialog(itemCode, variants, isSerial, isLot, scannedBarcode: scannedBarcode);
    }
  }

  void _showVariantDialog(String itemCode, List<Map<String, dynamic>> variants, bool isSerial, bool isLot, {String? scannedBarcode}) {
     showDialog(context: context, builder: (ctx) => AlertDialog(title: Text("$itemCode Varyant Seç"), content: SizedBox(width: double.maxFinite, child: ListView.separated(shrinkWrap: true, itemCount: variants.length, itemBuilder: (ctx, i) { final v = variants[i]; return ListTile(title: Text("${v['ColorName']} (${v['ColorCode']})"), subtitle: Text("Beden: ${v['Dim1Name']}"), onTap: () { Navigator.pop(context); _processItemAdd(itemCode, v['ColorCode'], v['ItemDim1Code'], isSerial, isLot, scannedBarcode: scannedBarcode); }); }, separatorBuilder: (_,__) => const Divider()))));
  }

  void _processItemAdd(String itemCode, String colorCode, String dim1, bool isSerial, bool isLot, {String? scannedBarcode}) {
    if (isSerial) {
      _showSerialDialog(itemCode, colorCode, dim1);
    } else if (isLot) {
      _showLotListSelection(itemCode, colorCode, dim1);
    } else {
      _showQtyDialog(itemCode, colorCode, dim1, scannedBarcode: scannedBarcode);
    }
  }

  void _showLotListSelection(String itemCode, String colorCode, String dim1) async {
    setState(() => _isProcessing = true);
    final lots = await ApiService.getItemLots(widget.fromWarehouse, itemCode, color: colorCode, dim1: dim1);
    setState(() => _isProcessing = false);
    if (lots.isEmpty) { if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Bu depoda Lot bulunamadı!"), backgroundColor: Colors.red)); return; }
    if(!mounted) return;
    showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text("Lot Seç"), content: SizedBox(width: double.maxFinite, child: ListView.separated(shrinkWrap: true, itemCount: lots.length, itemBuilder: (context, index) { final lot = lots[index]; return ListTile(title: Text("${lot['LotCode']}"), trailing: const Icon(Icons.chevron_right), onTap: () { Navigator.pop(ctx); _showQtyDialog(itemCode, colorCode, dim1, lotCode: lot['LotCode']); }); }, separatorBuilder: (_,__) => const Divider()))));
  }

  // ✅ NORMAL STOK KONTROLÜ (Sepet Miktarı Eklendi)
  void _showQtyDialog(String itemCode, String colorCode, String dim1, {String? scannedBarcode, String? lotCode}) {
    final qtyController = TextEditingController(text: "1");
    showDialog(context: context, builder: (ctx) => AlertDialog(title: Text("$itemCode\n${colorCode} $dim1"), content: Column(mainAxisSize: MainAxisSize.min, children: [ if(lotCode != null) Text("Lot: $lotCode", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue)), TextField(controller: qtyController, autofocus: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: "Miktar", border: OutlineInputBorder()))]), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("İPTAL")), FilledButton(onPressed: () async { 
        final qty = double.tryParse(qtyController.text) ?? 1; 
        
        showDialog(context: context, barrierDismissible: false, builder: (c) => const Center(child: CircularProgressIndicator()));
        
        // 1. Sepetteki Miktarı Hesapla
        double existing = _getExistingQtyInBasket(itemCode: itemCode, colorCode: colorCode, dim1: dim1, lotCode: lotCode);
        
        // 2. API'ye Toplamı Sor
        final check = await ApiService.checkInventory(warehouse: widget.fromWarehouse, itemCode: itemCode, colorCode: colorCode, dim1: dim1, lotCode: lotCode ?? "", qty: existing + qty); // <--- DEĞİŞİKLİK BURADA
        
        if (mounted) Navigator.pop(context); 
        
        if (check["success"] == true) { 
            if (check["permit"] == true) { 
                if (mounted) Navigator.pop(ctx); 
                _addLine(itemCode, colorCode, dim1, qty, lotCode: lotCode); 
            } else { 
                if (mounted) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("HATA: ${check['message']} (Mevcut: ${check['available']})"), backgroundColor: Colors.red, duration: const Duration(seconds: 3))); } 
            } 
        } else { 
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Stok kontrolü yapılamadı."))); 
        } 
    }, child: const Text("EKLE"))]));
  }

  void _showSerialDialog(String itemCode, String colorCode, String dim1) {
     final serialController = TextEditingController(); showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text("Seri No Gir"), content: TextField(controller: serialController, autofocus: true, onSubmitted: (val){ if(val.isNotEmpty) { Navigator.pop(ctx); _validateAndAddSerial(itemCode, val); } }), actions: [TextButton(onPressed: ()=>Navigator.pop(ctx), child: const Text("İPTAL")), FilledButton(onPressed: (){ if(serialController.text.isNotEmpty){ Navigator.pop(ctx); _validateAndAddSerial(itemCode, serialController.text); }}, child: const Text("EKLE"))]));
  }

  Future<void> _validateAndAddSerial(String itemCode, String serialNumber) async {
     bool alreadyExists = _lines.any((element) => element['SerialNumberCode'] == serialNumber); if (alreadyExists) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Bu seri numarası zaten listede var!"), backgroundColor: Colors.orange)); return; } setState(() => _isProcessing = true); final check = await ApiService.checkSerialInventory(serialNumber: serialNumber, warehouseCode: widget.fromWarehouse, transType: 2); if (check["success"] != true) { setState(() => _isProcessing = false); if(mounted) _showErrorDialog(check["message"] ?? "Seri işlemine izin verilmedi."); return; } final res = await ApiService.validateSerial(itemCode, serialNumber, widget.fromWarehouse); setState(() => _isProcessing = false); if(res["success"]==true) { final d = res["data"]; _addLine(itemCode, d["ColorCode"], d["ItemDim1Code"], 1, serialCode: serialNumber); } else { if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res["message"]??"Hata"), backgroundColor: Colors.red)); }
  }

  Future<void> _validateAndAddDirectSerial(String code) async {
     bool alreadyExists = _lines.any((element) => element['SerialNumberCode'] == code); if (alreadyExists) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Bu seri numarası zaten listede var!"), backgroundColor: Colors.orange)); return; } setState(() => _isProcessing = true); final check = await ApiService.checkSerialInventory(serialNumber: code, warehouseCode: widget.fromWarehouse, transType: 2); if (check["success"] != true) { setState(() => _isProcessing = false); if(mounted) _showErrorDialog(check["message"] ?? "Seri işlemine izin verilmedi."); return; } final res = await ApiService.validateSerial("", code, widget.fromWarehouse); setState(() => _isProcessing = false); if(res["success"]==true) { final d = res["data"]; _addLine(d["ItemCode"], d["ColorCode"], d["ItemDim1Code"], 1, serialCode: code); } else { if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Bulunamadı"), backgroundColor: Colors.red)); }
  }

  void _addLine(String itemCode, String colorCode, String dim1, double qty, {String? lotCode, String? serialCode}) {
    setState(() { if (serialCode != null && serialCode.isNotEmpty) { _lines.add({"ItemCode": itemCode, "ColorCode": colorCode, "ItemDim1Code": dim1, "ItemDim2Code": "", "ItemDim3Code": "", "LotCode": "", "SerialNumberCode": serialCode, "Qty": 1.0}); } else if (lotCode != null && lotCode.isNotEmpty) { _lines.add({"ItemCode": itemCode, "ColorCode": colorCode, "ItemDim1Code": dim1, "ItemDim2Code": "", "ItemDim3Code": "", "LotCode": lotCode, "SerialNumberCode": "", "Qty": qty}); } else { _lines.add({"ItemCode": itemCode, "ColorCode": colorCode, "ItemDim1Code": dim1, "ItemDim2Code": "", "ItemDim3Code": "", "LotCode": "", "SerialNumberCode": "", "Qty": qty}); } }); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Eklendi"), duration: Duration(milliseconds: 500)));
  }

  // ========================================================================
  // 5. GÖNDERME İŞLEMİ (GÜNCELLENDİ: Gerçek LotCode Kullanımı)
  // ========================================================================
  Future<void> _sendTransfer() async {
    if (_lines.isEmpty) return;
    setState(() => _isSending = true);

    final sp = await SharedPreferences.getInstance();
    final companyCode = int.tryParse(sp.getString("firmaKodu") ?? "1") ?? 1;

    List<Map<String, dynamic>> flatLines = [];
    int groupIdCounter = 0;

    for (var line in _lines) {
      if (line["isGroup"] == true) {
        List<dynamic> subItems = line["subItems"] ?? [];
        double multiplier = (line["Qty"] as num).toDouble();
        
        // Veritabanına kaydederken BARKODU değil, GERÇEK LOT KODUNU (S-L) gönderiyoruz.
        String realLot = line["LotCode"] ?? ""; 

        for (int m = 0; m < multiplier; m++) {
          int currentBatchId = ++groupIdCounter;
          for (var sub in subItems) {
            flatLines.add({
              "ItemCode": sub["ItemCode"],
              "ColorCode": sub["ColorCode"],
              "ItemDim1Code": sub["ItemDim1Code"],
              "ItemDim2Code": "",
              "ItemDim3Code": "",
              "LotCode": realLot, // <-- ÖNEMLİ: S-L buraya gidiyor
              "SerialNumberCode": "",
              "Qty": (sub["Qty"] as num).toDouble(),
              "TempID": currentBatchId
            });
          }
        }
      } else {
        int currentId = ++groupIdCounter;
        flatLines.add({ ...line, "TempID": currentId });
      }
    }

    final header = {
      "CompanyCode": companyCode,
      "OfficeCode": "M",
      "CreatedUserName": sp.getString("username") ?? "ActVX_Mobile",
      if (widget.existingDocNo != null) "InnerNumber": widget.existingDocNo,
    };

    final result = await ApiService.stokTransfer(
      header: header,
      lines: flatLines,
      fromWarehouse: widget.fromWarehouse,
      toWarehouse: widget.toWarehouse,
    );

    setState(() => _isSending = false);

    if (!mounted) return;
    if (result["success"] == true) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          title: const Text("✅ İşlem Başarılı"),
          content: Text(widget.existingDocNo != null ? "Fiş Güncellendi.\nNo: ${result['InnerNumber']}" : "Yeni Fiş Oluşturuldu.\nNo: ${result['InnerNumber']}"),
          actions: [TextButton(onPressed: () { Navigator.pop(context); Navigator.pop(context); }, child: const Text("TAMAM"))],
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Hata: ${result['message']}")));
    }
  }

  void _showErrorDialog(String message) {
     showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text("⚠️ İşlem Engellendi", style: TextStyle(color: Colors.red)), content: Text(message), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("TAMAM"))]));
  }

  // ========================================================================
  // ARAYÜZ (GÜNCELLENDİ: Kart Görünümü)
  // ========================================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Text(widget.existingDocNo ?? "Yeni Depo Transfer"),
            Text("${widget.fromWarehouse} -> ${widget.toWarehouse}", style: const TextStyle(fontSize: 12)),
            Text("Toplam Adet: ${_totalQty.toStringAsFixed(0)}", style: const TextStyle(fontSize: 14, color: Colors.blue, fontWeight: FontWeight.bold))
          ])),
      body: Column(
        children: [
          Padding(
              padding: const EdgeInsets.all(8.0),
              child: Row(children: [
                Expanded(child: ElevatedButton.icon(onPressed: _scanBarcode, icon: const Icon(Icons.qr_code), label: const Text("BARKOD"), style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: Colors.blue[900], foregroundColor: Colors.white))),
                const SizedBox(width: 8),
                Expanded(child: ElevatedButton.icon(onPressed: _showManualSearch, icon: const Icon(Icons.search), label: const Text("MANUEL"), style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: Colors.orange[800], foregroundColor: Colors.white)))
              ])),
          if (_isProcessing) const LinearProgressIndicator(),
          Expanded(
            child: ListView.builder(
              itemCount: _lines.length,
              itemBuilder: (ctx, i) {
                final line = _lines[i];

                // --- LOT KART TASARIMI ---
                if (line["isGroup"] == true) {
                  return Card(
                    color: Colors.orange[50],
                    margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: ListTile(
                      leading: const Icon(Icons.layers, color: Colors.orange),
                      
                      // Barkod (Okunan)
                      title: Text(
                        "Barkod: ${line['LotBarcode'] ?? line['LotCode']}", 
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.grey)
                      ),
                      
                      // Gerçek Lot Kodu (S-L) ve Ürün
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                           const SizedBox(height: 4),
                           Text("Lot No: ${line['LotCode']}  |  Ürün: ${line['ItemCode']}", style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 16)),
                           const SizedBox(height: 4),
                           Text("İçerik: ${(line['subItems'] as List).length} Çeşit", style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                      
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text("Adet: ${line['Qty'].toString().replaceAll(RegExp(r'\.0$'), '')}", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => setState(() => _lines.removeAt(i))),
                        ],
                      ),
                      onTap: () => _editLine(i),
                    ),
                  );
                }

                // --- NORMAL ÜRÜN KART TASARIMI ---
                String extraInfo = "";
                if (line['SerialNumberCode'] != null && line['SerialNumberCode'].toString().isNotEmpty) {
                  extraInfo = "SN: ${line['SerialNumberCode']}";
                } else if (line['LotCode'] != null && line['LotCode'].toString().isNotEmpty) {
                  extraInfo = "Lot: ${line['LotCode']}";
                }
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: ListTile(
                    onTap: () => _editLine(i),
                    leading: CircleAvatar(
                      backgroundColor: Colors.blue[100],
                      child: Text("${line['Qty'].toString().replaceAll(RegExp(r'\.0$'), '')}", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue[900])),
                    ),
                    title: Text("${line['ItemCode']} - ${line['ColorCode']}"),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("Beden: ${line['ItemDim1Code']}"),
                        if (extraInfo.isNotEmpty) Text(extraInfo, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => _editLine(i)),
                        IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => setState(() => _lines.removeAt(i))),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            child: Container(
              padding: const EdgeInsets.all(16),
              width: double.infinity,
              child: FilledButton(
                onPressed: _isSending ? null : _sendTransfer,
                style: FilledButton.styleFrom(padding: const EdgeInsets.all(16), backgroundColor: Colors.green[700]),
                child: _isSending ? const CircularProgressIndicator(color: Colors.white) : Text(widget.existingDocNo != null ? "GÜNCELLE VE KAYDET" : "KAYDET VE GÖNDER", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
            ),
          )
        ],
      ),
    );
  }
}