import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api_service.dart';
import 'sayim_lines_page.dart';

class SayimHeaderPage extends StatefulWidget {
  const SayimHeaderPage({super.key});

  @override
  State<SayimHeaderPage> createState() => _SayimHeaderPageState();
}

class _SayimHeaderPageState extends State<SayimHeaderPage> {
  List<Map<String, String>> offices = [];
  List<Map<String, String>> warehouses = []; 
  List<Map<String, String>> stores = [];

  String? selectedOffice;
  String? selectedWarehouse;
  String? selectedStore;

  final TextEditingController _docNoController = TextEditingController();
  bool _isLoadingDoc = false;

  bool isStoreRequired = false;
  bool loading = true;
  int companyCode = 1;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    final sp = await SharedPreferences.getInstance();
    companyCode = int.tryParse(sp.getString("firmaKodu") ?? "1") ?? 1;

    // Ofisleri çek
    final officeList = await ApiService.offices();
    
    if (mounted) {
      setState(() {
        offices = officeList;
        loading = false;
      });
    }
  }

  // --- OFİS SEÇİLİNCE ---
  Future<void> _onOfficeChanged(String? officeCode) async {
    setState(() {
      selectedOffice = officeCode;
      selectedWarehouse = null;
      selectedStore = null;
      warehouses = [];
      stores = [];
    });

    if (officeCode == null) return;

    // 1. Depoları Yükle (Sadece seçili ofise ait)
    final wList = await ApiService.warehouses(officeCode: officeCode);
    
    // 2. Mağazaları Yükle (Sadece seçili ofise ait)
    final sList = await ApiService.stores(officeCode: officeCode);

    if (mounted) {
      setState(() {
        warehouses = wList;
        stores = sList;
        
        // Tek depo varsa otomatik seç
        if (warehouses.length == 1) selectedWarehouse = warehouses.first["code"];
      });
    }
  }

  // --- FİŞ ÇAĞIRMA (DÜZENLEME) ---
  Future<void> _loadDocument() async {
    final docNo = _docNoController.text.trim();
    if (docNo.isEmpty) return;

    setState(() => _isLoadingDoc = true);
    FocusScope.of(context).unfocus();

    // Sayım Başlığını Getir
    final header = await ApiService.getSayimHeader(docNo);
    
    if (header == null) {
      setState(() => _isLoadingDoc = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Fiş bulunamadı!"), backgroundColor: Colors.red));
      return;
    }

    // Sayım Satırlarını Getir
    final lines = await ApiService.getSayimLines(docNo);
    setState(() => _isLoadingDoc = false);

    if (lines == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Fiş satırları okunamadı!"), backgroundColor: Colors.orange));
      return;
    }

    // UI Doldur
    final officeCode = header["OfficeCode"];
    final warehouseCode = header["WarehouseCode"];
    final storeCode = header["StoreCode"];
    final isStoreReq = header["IsStoreRequired"] == true;

    // Önce Ofise göre listeleri yüklememiz lazım
    if (officeCode != null) {
        // Ofis listesinde var mı?
        if (offices.any((o) => o["code"] == officeCode)) {
            setState(() => selectedOffice = officeCode);
            // Listeleri çek
            await _onOfficeChanged(officeCode);
        }
    }

    // Şimdi diğer seçimleri yap
    setState(() {
       if (warehouses.any((w) => w["code"] == warehouseCode)) selectedWarehouse = warehouseCode;
       
       isStoreRequired = isStoreReq;
       if (isStoreReq && storeCode != null) {
           if (stores.any((s) => s["code"] == storeCode)) selectedStore = storeCode;
       }
    });

    // Satırları hazırla
    final parsedLines = lines.map((e) => {
      "InnerLineID": e["InnerLineID"], // Güncelleme için ID şart
      "ItemCode": e["ItemCode"],
      "ColorCode": e["ColorCode"],
      "ItemDim1Code": e["ItemDim1Code"],
      "ItemDim2Code": e["ItemDim2Code"],
      "ItemDim3Code": e["ItemDim3Code"],
      "Qty": (e["Qty"] as num).toInt(),
    }).toList();

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Fiş Yüklendi: ${parsedLines.length} satır"), backgroundColor: Colors.green));

    _goNext(existingLines: parsedLines, docNo: docNo);
  }

  void _goNext({List<Map<String, dynamic>>? existingLines, String? docNo}) {
    if (selectedOffice == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Lütfen Ofis seçiniz.")));
      return;
    }
    if (selectedWarehouse == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Lütfen Depo seçiniz.")));
      return;
    }
    if (isStoreRequired && selectedStore == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Mağaza seçimi zorunludur.")));
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SayimLinesPage(
          companyCode: companyCode,
          officeCode: selectedOffice!,
          storeTypeCode: 5,
          storeCode: isStoreRequired ? selectedStore : null,
          warehouseCode: selectedWarehouse!,
          innerNumber: docNo, // Fiş No (Varsa)
          existingLines: existingLines, // Satırlar (Varsa)
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Sayım Başlat")),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // --- FİŞ ÇAĞIRMA ---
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
                                hintText: "Örn: 1-C-123",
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

                  // OFİS
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(labelText: "Ofis", border: OutlineInputBorder(), prefixIcon: Icon(Icons.business)),
                    value: selectedOffice,
                    items: offices.map((o) => DropdownMenuItem(value: o["code"], child: Text(o["name"]!))).toList(),
                    onChanged: _onOfficeChanged,
                  ),
                  const SizedBox(height: 16),

                  // DEPO
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(labelText: "Depo", border: OutlineInputBorder(), prefixIcon: Icon(Icons.warehouse)),
                    value: selectedWarehouse,
                    items: warehouses.map((w) => DropdownMenuItem(value: w["code"], child: Text("${w["name"]} (${w["code"]})"))).toList(),
                    onChanged: (v) => setState(() => selectedWarehouse = v),
                  ),
                  const SizedBox(height: 16),

                  // MAĞAZA AYARI
                  SwitchListTile(
                    title: const Text("Mağaza Sayımı"),
                    subtitle: const Text("Mağaza seçimi zorunlu olur"),
                    value: isStoreRequired,
                    onChanged: (val) {
                        setState(() {
                            isStoreRequired = val;
                            if(!val) selectedStore = null;
                        });
                    },
                  ),
                  
                  if (isStoreRequired) 
                    Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: DropdownButtonFormField<String>(
                          decoration: const InputDecoration(labelText: "Mağaza", border: OutlineInputBorder(), prefixIcon: Icon(Icons.store)),
                          value: selectedStore,
                          items: stores.map((s) => DropdownMenuItem(value: s["code"], child: Text(s["name"]!))).toList(),
                          onChanged: (v) => setState(() => selectedStore = v),
                        ),
                    ),

                  const SizedBox(height: 32),
                  SizedBox(
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: () => _goNext(), 
                      icon: const Icon(Icons.arrow_forward),
                      label: const Text("SAYIMA BAŞLA"),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}