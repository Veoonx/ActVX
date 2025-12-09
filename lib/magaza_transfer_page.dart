import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../api_service.dart';

class MagazaTransferPage extends StatefulWidget {
  const MagazaTransferPage({super.key});

  @override
  State<MagazaTransferPage> createState() => _MagazaTransferPageState();
}

class _MagazaTransferPageState extends State<MagazaTransferPage> {
  List<Map<String, String>> sourceWarehouses = [];
  List<Map<String, String>> allWarehouses = [];
  List<Map<String, String>> targetStores = [];
  List<Map<String, String>> targetWarehouses = [];

  String? selectedSourceWarehouse;
  String? selectedTargetStoreCode;
  String? selectedTargetWarehouseCode;

  final TextEditingController _docNoController = TextEditingController();
  bool _isLoadingDoc = false;

  bool loading = true;
  int companyCode = 1;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    final warehouses = await ApiService.warehouses();
    final stores = await ApiService.getTargetStores();

    if (mounted) {
      setState(() {
        allWarehouses = warehouses;
        sourceWarehouses = warehouses;
        targetStores = stores;
        loading = false;
      });
    }
  }

  Future<void> _loadDocument() async {
    final docNo = _docNoController.text.trim();
    if (docNo.isEmpty) return;

    setState(() => _isLoadingDoc = true);
    FocusScope.of(context).unfocus();

    final result = await ApiService.getTransfer(docNo);
    setState(() => _isLoadingDoc = false);

    if (result == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Fiş bulunamadı!"), backgroundColor: Colors.red),
      );
      return;
    }

    final header = result["header"];
    final lines = result["lines"] as List<dynamic>;

    final fromWare = header["FromWarehouse"];
    final targetStore = header["TargetStoreCode"];
    final toWare = header["ToWarehouse"];

    setState(() {
      if (sourceWarehouses.any((w) => w["code"] == fromWare)) {
        selectedSourceWarehouse = fromWare;
      }
      if (targetStores.any((s) => s["code"] == targetStore)) {
        _onTargetStoreChanged(targetStore);
      }
    });

    Future.delayed(const Duration(milliseconds: 200), () {
      if (mounted) {
        setState(() => selectedTargetWarehouseCode = toWare);
      }
    });

    final parsedLines = lines.map((e) => {
      "ItemCode": e["ItemCode"],
      "ColorCode": e["ColorCode"],
      "ItemDim1Code": e["ItemDim1Code"],
      "Qty": (e["Qty"] as num).toInt(),
    }).toList();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Fiş Yüklendi: ${parsedLines.length} satır"), backgroundColor: Colors.green),
      );
    }

    _goNext(existingLines: parsedLines, docNo: docNo);
  }

  void _onTargetStoreChanged(String? storeCode) {
    if (storeCode == null) {
      setState(() {
        selectedTargetStoreCode = null;
        targetWarehouses = [];
        selectedTargetWarehouseCode = null;
      });
      return;
    }

    final storeObj = targetStores.firstWhere((s) => s["code"] == storeCode, orElse: () => {});
    final officeCode = storeObj["officeCode"];

    final filtered = allWarehouses.where((w) => w["officeCode"] == officeCode).toList();

    setState(() {
      selectedTargetStoreCode = storeCode;
      targetWarehouses = filtered;

      if (filtered.length == 1) {
        selectedTargetWarehouseCode = filtered.first["code"];
      } else {
        selectedTargetWarehouseCode = null;
      }
    });
  }

  void _goNext({List<Map<String, dynamic>>? existingLines, String? docNo}) {
    if (selectedSourceWarehouse == null || selectedTargetStoreCode == null || selectedTargetWarehouseCode == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Lütfen tüm depo seçimlerini yapınız.")),
      );
      return;
    }

    if (selectedSourceWarehouse == selectedTargetWarehouseCode) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Kaynak ve Hedef depo aynı olamaz!")),
      );
      return;
    }

    final sourceObj = sourceWarehouses.firstWhere((w) => w["code"] == selectedSourceWarehouse);
    final sourceOffice = sourceObj["officeCode"] ?? "M";
    final storeName = targetStores.firstWhere((s) => s["code"] == selectedTargetStoreCode)["name"]!;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MagazaTransferLinesPage(
          fromWarehouse: selectedSourceWarehouse!,
          toWarehouse: selectedTargetWarehouseCode!,
          toStoreName: storeName,
          officeCode: sourceOffice,
          companyCode: companyCode,
          existingLines: existingLines,
          existingDocNo: docNo,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Mağazaya Sevk")),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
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
                                hintText: "Örn: 1-S-6-105",
                                isDense: true,
                                border: OutlineInputBorder(),
                                fillColor: Colors.white, filled: true
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: _isLoadingDoc ? null : _loadDocument,
                            icon: _isLoadingDoc
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : const Icon(Icons.download),
                          )
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(labelText: "Kaynak Depo", border: OutlineInputBorder()),
                    value: selectedSourceWarehouse,
                    items: sourceWarehouses.map((w) => DropdownMenuItem(value: w["code"], child: Text("${w['name']} (${w['code']})"))).toList(),
                    onChanged: (v) => setState(() => selectedSourceWarehouse = v),
                  ),
                  const SizedBox(height: 16),

                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(labelText: "Hedef Mağaza", border: OutlineInputBorder()),
                    value: selectedTargetStoreCode,
                    items: targetStores.map((s) => DropdownMenuItem(value: s["code"], child: Text(s["name"]!))).toList(),
                    onChanged: _onTargetStoreChanged,
                  ),
                  const SizedBox(height: 16),

                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(labelText: "Hedef Depo", border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF1F8E9)),
                    value: selectedTargetWarehouseCode,
                    hint: const Text("Önce Mağaza Seçiniz"),
                    items: targetWarehouses.map((w) => DropdownMenuItem(value: w["code"], child: Text("${w['name']} (${w['code']})"))).toList(),
                    onChanged: (v) => setState(() => selectedTargetWarehouseCode = v),
                  ),

                  const SizedBox(height: 30),
                  SizedBox(
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: () => _goNext(),
                      icon: const Icon(Icons.arrow_forward),
                      label: const Text("SEVKİYATA BAŞLA"),
                    ),
                  )
                ],
              ),
            ),
    );
  }
}

class MagazaTransferLinesPage extends StatefulWidget {
  final String fromWarehouse;
  final String toWarehouse;
  final String toStoreName;
  final String officeCode;
  final int companyCode;
  final List<Map<String, dynamic>>? existingLines;
  final String? existingDocNo;

  const MagazaTransferLinesPage({
    super.key,
    required this.fromWarehouse,
    required this.toWarehouse,
    required this.toStoreName,
    required this.officeCode,
    required this.companyCode,
    this.existingLines,
    this.existingDocNo,
  });

  @override
  State<MagazaTransferLinesPage> createState() => _MagazaTransferLinesPageState();
}

class _MagazaTransferLinesPageState extends State<MagazaTransferLinesPage> {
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
              
              setDialogState(() {
                searching = true;
                hasSearched = true;
                results = [];
              });
              
              final res = await ApiService.searchItems(query);

              if (context.mounted) {
                setDialogState(() {
                  results = res;
                  searching = false;
                });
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
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                      onChanged: (v) => query = v,
                      onSubmitted: (_) => doSearch(),
                    ),
                    const SizedBox(height: 10),
                    if (searching) const LinearProgressIndicator(),
                    
                    Expanded(
                      child: results.isEmpty
                        ? (hasSearched && !searching
                            ? const Center(child: Text("Sonuç bulunamadı", style: TextStyle(color: Colors.grey)))
                            : const SizedBox.shrink())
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

  void _editLine(int index) {
    final line = _lines[index];
    final qtyController = TextEditingController(text: line['Qty'].toString());

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("${line['ItemCode']} Güncelle"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("${line['ColorCode']} - ${line['ItemDim1Code']}", style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 16),
            TextField(
              controller: qtyController,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: "Yeni Miktar", border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("İPTAL")),
          FilledButton(
            onPressed: () {
              final newQty = int.tryParse(qtyController.text) ?? 0;
              if (newQty > 0) {
                setState(() {
                  _lines[index]['Qty'] = newQty;
                });
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Miktar Güncellendi"), duration: Duration(milliseconds: 500)));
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

    if (!mounted) return;

    if (variants.isEmpty) {
      _showQtyDialog(itemCode, "", "");
    } else {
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
                leading: const Icon(Icons.palette, color: Colors.orange),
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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(itemCode, style: const TextStyle(fontWeight: FontWeight.bold)),
            Text("$colorCode $dim1", style: const TextStyle(fontSize: 14, color: Colors.grey)),
          ],
        ),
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
        "Qty": qty,
      });
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Eklendi"), duration: Duration(milliseconds: 500), backgroundColor: Colors.green));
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
      if (!mounted) return;
      if (res != null && res["data"] != null) {
        final d = res["data"];
        _showQtyDialog(d["ItemCode"], d["ColorCode"], d["ItemDim1Code"] ?? "");
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Barkod bulunamadı"), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _saveTransfer() async {
    if (_lines.isEmpty) return;
    setState(() => _isSending = true);

    final header = {
      "CompanyCode": widget.companyCode,
      "OfficeCode": widget.officeCode,
      "CreatedUserName": "ActVX_Mobile",
      if (widget.existingDocNo != null) "ShippingNumber": widget.existingDocNo,
    };

    final result = await ApiService.magazaTransfer(
      header: header,
      lines: _lines,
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
          content: Text(widget.existingDocNo != null
            ? "Fiş Güncellendi.\nNo: ${result['InnerNumber']}"
            : "Yeni Fiş Oluşturuldu.\nNo: ${result['InnerNumber']}"),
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
            Text(widget.existingDocNo ?? "Yeni Sevkiyat"),
            Text(widget.toStoreName, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ],
        ),
      ),
      body: Column(
        children: [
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
          
          Container(
            padding: const EdgeInsets.all(16),
            width: double.infinity,
            child: FilledButton(
              onPressed: _isSending ? null : _saveTransfer,
              style: FilledButton.styleFrom(padding: const EdgeInsets.all(16), backgroundColor: Colors.green[700]),
              child: _isSending
                ? const CircularProgressIndicator(color: Colors.white)
                : Text(widget.existingDocNo != null ? "GÜNCELLE VE KAYDET" : "KAYDET VE GÖNDER", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          )
        ],
      ),
    );
  }
}