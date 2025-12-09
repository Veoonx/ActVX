// lib/api_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'session.dart';

class ApiService {
  static const String centralBase = "http://78.135.64.145:12048/api";

  // ==================== LOGIN ====================
  static Future<Session> login({
    required String username,
    required String password,
    required String deviceId,
  }) async {
    final uri = Uri.parse(
      "$centralBase/login/auth"
      "?username=${Uri.encodeQueryComponent(username)}"
      "&password=${Uri.encodeQueryComponent(password)}"
      "&deviceId=${Uri.encodeQueryComponent(deviceId)}",
    );
    try {
      final res = await http.get(uri, headers: {"Accept": "application/json"}).timeout(const Duration(seconds: 15));
      print("LOGIN CALL: $uri | STATUS: ${res.statusCode}");
      print("LOGIN BODY: ${res.body}");
      Map<String, dynamic> data;
      try {
        data = json.decode(utf8.decode(res.bodyBytes));
      } catch (_) {
        return Session(success: false, message: "Sunucu yanıtı çözülemedi.");
      }
      final s = Session.fromJson(data);
      if (s.success) {
        final sp = await SharedPreferences.getInstance();
        var cleanUrl = (s.localApiUrl ?? "")
            .replaceAll(RegExp(r'/+$'), '')
            .replaceAll(RegExp(r'/api/islem/execute$'), '');
        await sp.remove("localApiUrl");
        await sp.setString("localApiUrl", cleanUrl);
        await sp.setString("username", s.username ?? "");
        await sp.setString("firmaKodu", s.firmaKodu ?? "");
        await sp.setString("firmaAdi", s.firmaAdi ?? "");
        await sp.setString("localApiKey", s.localApiKey ?? "");
        await sp.setString("deviceId", deviceId);
        print("LOGIN SUCCESS → localApiUrl: $cleanUrl");
        print("LOGIN SUCCESS → localApiKey: ${s.localApiKey}");
      }
      return s;
    } catch (e) {
      print("LOGIN ERROR: $e");
      return Session(success: false, message: "Bağlantı hatası: $e");
    }
  }

  // ==================== LOGOUT ====================
  static Future<void> logout() async {
    final sp = await SharedPreferences.getInstance();
    final username = sp.getString("username") ?? "";
    final deviceId = sp.getString("deviceId") ?? "";
    final remember = sp.getBool("rememberMe") ?? false;
    final savedUser = sp.getString("savedUser");
    final savedPass = sp.getString("savedPass");

    if (username.isNotEmpty && deviceId.isNotEmpty) {
      final uri = Uri.parse("$centralBase/login/logout?username=$username&deviceId=$deviceId");
      try {
        await http.get(uri, headers: {"Accept": "application/json"});
        print("LOGOUT CALL: $uri");
      } catch (_) {}
    }

    await sp.clear();
    if (remember) {
      await sp.setBool("rememberMe", true);
      if (savedUser != null) await sp.setString("savedUser", savedUser);
      if (savedPass != null) await sp.setString("savedPass", savedPass);
    }
  }

  // ==================== LOCAL HEADERS ====================
  static Future<Map<String, String>> localHeaders() async {
    final sp = await SharedPreferences.getInstance();
    final apiKey = sp.getString("localApiKey") ?? "";
    final headers = {
      "Accept": "application/json",
      "Content-Type": "application/json",
      "X-API-KEY": apiKey,
    };
    print("LOCAL HEADERS: $headers");
    return headers;
  }

  // ==================== MENU ====================
  static Future<(bool, Map<String, dynamic>?)> fetchMenu() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final username = sp.getString("username") ?? "";
      if (username.isEmpty) {
        return (false, {"message": "Kullanıcı bilgisi bulunamadı."});
      }
      final uri = Uri.parse("$centralBase/menu/list?username=${Uri.encodeQueryComponent(username)}");
      final res = await http.get(uri, headers: {"Accept": "application/json"}).timeout(const Duration(seconds: 10));
      print("MENU CALL: $uri | STATUS: ${res.statusCode}");
      print("MENU BODY: ${res.body}");
      Map<String, dynamic> data;
      try {
        data = json.decode(utf8.decode(res.bodyBytes));
      } catch (_) {
        return (false, {"message": "Sunucu yanıtı çözülemedi."});
      }
      return data["success"] == true ? (true, data) : (false, data);
    } catch (e) {
      return (false, {"message": e.toString()});
    }
  }
  
  // >>>>>>>>>>>>>>>>>> İŞLEM METODLARI <<<<<<<<<<<<<<<<<<

// 1. STOK KONTROL (GÜNCELLENDİ: requiredQty Parametresi)
  static Future<Map<String, dynamic>> checkInventory({
    required String warehouse,
    required String itemCode,
    String colorCode = "",
    String dim1 = "",
    String lotCode = "",
    double qty = 1.0, // Bu artık "Toplam İhtiyaç" (Sepet + Okutulan)
  }) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return {"success": false, "permit": false, "available": 0, "message": "API URL Yok"};

    // URL'de qty -> requiredQty olarak haritalanıyor
    final uri = Uri.parse("$url/api/islem/check-stock"
        "?warehouse=${Uri.encodeQueryComponent(warehouse)}"
        "&item=${Uri.encodeQueryComponent(itemCode)}"
        "&color=${Uri.encodeQueryComponent(colorCode)}"
        "&dim1=${Uri.encodeQueryComponent(dim1)}"
        "&lot=${Uri.encodeQueryComponent(lotCode)}"
        "&requiredQty=$qty"); // <-- DEĞİŞİKLİK BURADA

    try {
      final headers = await localHeaders();
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 8));

      if (res.statusCode != 200) {
        return {"success": false, "permit": false, "available": 0, "message": "Sunucu hatası: ${res.statusCode}"};
      }

      final data = json.decode(utf8.decode(res.bodyBytes));

      if (data["success"] == true) {
        double balance = (data["balance"] as num).toDouble();
        bool isNegativeAllowed = data["isAllowed"] == true;
        bool permit = data["permit"] == true; 

        return {
          "success": true,
          "permit": permit,
          "available": balance,
          "message": data["message"] ?? (permit ? "Stok uygun." : "Yetersiz Envanter.")
        };
      }
      return {"success": false, "permit": false, "available": 0, "message": "Veri alınamadı"};
    } catch (e) {
      return {"success": false, "permit": false, "available": 0, "message": "Bağlantı hatası: $e"};
    }
  }

  // 2. LOT BARKODU İÇİN ÖZEL KONTROL (GÜNCELLENDİ: Multiplier Eklendi)
  static Future<Map<String, dynamic>> checkLotInventory({
    required String warehouse,
    required String barcode,
    int multiplier = 1, // <-- YENİ EKLENDİ
  }) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    
    // URL'e &multiplier=... eklendi
    final uri = Uri.parse("$url/api/islem/check-lot-stock"
        "?warehouse=${Uri.encodeQueryComponent(warehouse)}"
        "&barcode=${Uri.encodeQueryComponent(barcode)}"
        "&multiplier=$multiplier"); 

    try {
      final headers = await localHeaders();
      final res = await http.get(uri, headers: headers);

      if (res.statusCode == 200) {
        return json.decode(utf8.decode(res.bodyBytes));
      } else {
        return {"success": false, "message": "Sunucu hatası: ${res.statusCode}"};
      }
    } catch (e) {
      return {"success": false, "message": "Bağlantı hatası: $e"};
    }
  }
  // ==================== 3. SERİ NO KONTROL ====================
  static Future<Map<String, dynamic>> checkSerialInventory({
    required String serialNumber,
    required String warehouseCode,
    int transType = 2, 
  }) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    
    final uri = Uri.parse("$url/api/islem/check-serial-inventory"
        "?serial=${Uri.encodeQueryComponent(serialNumber)}"
        "&warehouse=${Uri.encodeQueryComponent(warehouseCode)}"
        "&transType=$transType");

    try {
      final headers = await localHeaders();
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      
      if (res.statusCode != 200) {
        return {"success": false, "message": "Sunucu hatası: ${res.statusCode}"};
      }
      
      return json.decode(utf8.decode(res.bodyBytes));
    } catch (e) {
      return {"success": false, "message": "Bağlantı hatası: $e"};
    }
  }
 

  // ==================== LOT LİSTESİ ÇEKME ====================
  static Future<List<Map<String, dynamic>>> getItemLots(String warehouse, String item, {String color = "", String dim1 = ""}) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return [];

    final uri = Uri.parse("$url/api/islem/get-lots"
        "?warehouse=${Uri.encodeQueryComponent(warehouse)}"
        "&item=${Uri.encodeQueryComponent(item)}"
        "&color=${Uri.encodeQueryComponent(color)}"
        "&dim1=${Uri.encodeQueryComponent(dim1)}");

    try {
      final headers = await localHeaders();
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      
      if (res.statusCode != 200) return [];
      
      final data = json.decode(utf8.decode(res.bodyBytes));
      if (data["success"] == true) {
        return List<Map<String, dynamic>>.from(data["data"]);
      }
      return [];
    } catch (e) {
      return [];
    }
  }
  
  // ==================== LOT BARKOD SORGULAMA ====================
  static Future<Map<String, dynamic>?> lookupLotBarcode(String barcode) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return null;
    
    final uri = Uri.parse("$url/api/islem/lookup-lot?barcode=${Uri.encodeQueryComponent(barcode)}");
    final headers = await localHeaders();
    
    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      
      final data = json.decode(utf8.decode(res.bodyBytes));
      return data;
    } catch (e) {
      return null;
    }
  }
  
  // ==================== DEPO LİSTESİ ====================
  static Future<List<Map<String, String>>> warehouses({String? officeCode, bool onlyOffice = false}) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return [];

    List<String> params = [];
    if (officeCode != null && officeCode.isNotEmpty) {
      params.add("office=${Uri.encodeQueryComponent(officeCode)}");
    }
    if (onlyOffice) params.add("onlyOffice=true");
    
    String query = params.isNotEmpty ? "?${params.join('&')}" : "";

    final uri = Uri.parse("$url/api/islem/warehouses$query");
    final headers = await localHeaders();
    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return [];
      
      final data = json.decode(utf8.decode(res.bodyBytes));
      if (data["success"] != true) return [];
      
      final list = data["data"] as List<dynamic>;
      return list.map((e) {
        return {
          "code": (e["code"] ?? e["Code"] ?? e["WarehouseCode"] ?? "").toString(),
          "name": (e["name"] ?? e["Name"] ?? e["WarehouseName"] ?? "").toString(),
          "companyCode": (e["companyCode"] ?? e["CompanyCode"] ?? "1").toString(),
          "officeCode": (e["officeCode"] ?? e["OfficeCode"] ?? "").toString(),
        };
      }).toList();
    } catch (e) {
      return [];
    }
  }

  // ==================== BARKOD LOOKUP ====================
  static Future<Map<String, dynamic>?> lookupBarcode(String barcode) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return null;
    final uri = Uri.parse("$url/api/islem/lookup?barcode=${Uri.encodeQueryComponent(barcode)}");
    final headers = await localHeaders();
    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final data = json.decode(utf8.decode(res.bodyBytes));
      return data["success"] == true ? data : null;
    } catch (e) {
      return null;
    }
  }

  // ==================== OFİS LİSTESİ ====================
  static Future<List<Map<String, String>>> offices() async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return [];
    final uri = Uri.parse("$url/api/islem/offices");
    final headers = await localHeaders();
    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return [];
      final data = json.decode(utf8.decode(res.bodyBytes));
      if (data["success"] != true) return [];
      final list = data["data"] as List<dynamic>;
      return list.map((e) => {
        "code": (e["OfficeCode"] ?? e["officeCode"] ?? "").toString(),
        "name": (e["OfficeName"] ?? e["officeName"] ?? "").toString(),
      }).toList();
    } catch (e) {
      return [];
    }
  }

  // ==================== MAĞAZA LİSTESİ ====================
  static Future<List<Map<String, String>>> stores({required String officeCode}) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return [];
    final uri = Uri.parse("$url/api/islem/stores?office=${Uri.encodeQueryComponent(officeCode)}");
    final headers = await localHeaders();
    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return [];
      final data = json.decode(utf8.decode(res.bodyBytes));
      if (data["success"] != true) return [];
      final list = data["data"] as List<dynamic>;
      return list.map((e) => {
        "code": (e["CurrAccCode"] ?? e["code"] ?? "").toString(),
        "name": (e["CurrAccName"] ?? e["name"] ?? "").toString(),
      }).toList();
    } catch (e) {
      return [];
    }
  }

  // ==================== SAYIM EKLE / GÜNCELLE ====================
  static Future<Map<String, dynamic>> sayimEkle({
    required Map<String, dynamic> header,
    required List<Map<String, dynamic>> lines,
    String? innerNumber,
  }) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return {"success": false, "message": "Local API URL bulunamadı."};
    final uri = Uri.parse("$url/api/islem/sayim-ekle");
    final headers = await localHeaders();

    final body = json.encode({
      "Header": header,
      "Lines": lines.map((line) {
        final l = <String, dynamic>{
          "ItemCode": line["ItemCode"]?.toString() ?? "",
          "ColorCode": line["ColorCode"]?.toString() ?? "",
          "ItemDim1Code": line["ItemDim1Code"]?.toString() ?? "",
          "ItemDim2Code": line["ItemDim2Code"]?.toString() ?? "",
          "ItemDim3Code": line["ItemDim3Code"]?.toString() ?? "",
          "Qty": line["Qty"] ?? 0,
        };
        if (line["InnerLineID"] != null && line["InnerLineID"].toString().isNotEmpty) {
          l["InnerLineID"] = line["InnerLineID"].toString(); 
        }
        return l;
      }).toList(),
      if (innerNumber != null && innerNumber.isNotEmpty) "InnerNumber": innerNumber,
    });

    try {
      final res = await http.post(uri, headers: headers, body: body).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) return {"success": false, "message": "HTTP ${res.statusCode}"};
      
      final data = json.decode(utf8.decode(res.bodyBytes));
      return {
        "success": data["success"] == true,
        "message": data["message"]?.toString() ?? "",
        "InnerNumber": data["InnerNumber"]?.toString() ?? innerNumber ?? "",
      };
    } catch (e) {
      return {"success": false, "message": "Bağlantı hatası: $e"};
    }
  }

  // ==================== MEVCUT SAYIM SATIRLARINI GETİR ====================
  static Future<List<Map<String, dynamic>>?> getSayimLines(String innerNumber) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return null;

    final uri = Uri.parse("$url/api/islem/sayim-getir?innerNumber=${Uri.encodeQueryComponent(innerNumber)}");
    final headers = await localHeaders();

    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;

      final data = json.decode(utf8.decode(res.bodyBytes));
      if (data["success"] != true) return null;
      if (data["data"] == null || (data["data"] is! List)) return null;

      final lines = (data["data"] as List<dynamic>).map((e) {
        final qtyValue = e["Qty"]?.toString() ?? "0";
        final qty = double.tryParse(qtyValue) ?? 0;
        return {
          "InnerLineID": e["InnerLineID"]?.toString(),
          "ItemCode": e["ItemCode"]?.toString() ?? "",
          "ColorCode": e["ColorCode"]?.toString() ?? "",
          "ItemDim1Code": e["ItemDim1Code"]?.toString() ?? "",
          "ItemDim2Code": e["ItemDim2Code"]?.toString() ?? "",
          "ItemDim3Code": e["ItemDim3Code"]?.toString() ?? "",
          "Qty": qty.round(),
        };
      }).toList();
      return lines;
    } catch (e) {
      return null;
    }
  }

  // ==================== SAYIM HEADER BİLGİLERİNİ GETİR ====================
  static Future<Map<String, dynamic>?> getSayimHeader(String innerNumber) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return null;

    final uri = Uri.parse("$url/api/islem/sayim-header?innerNumber=${Uri.encodeQueryComponent(innerNumber)}");
    final headers = await localHeaders();

    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;

      final data = json.decode(utf8.decode(res.bodyBytes));
      if (data["success"] != true || data["data"] == null) return null;
      return Map<String, dynamic>.from(data["data"]);
    } catch (e) {
      return null;
    }
  }

  // ==================== TRANSFER FİŞİ GETİR (MAĞAZA) ====================
  static Future<Map<String, dynamic>?> getTransfer(String docNo) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return null;

    final uri = Uri.parse("$url/api/islem/transfer-getir?docNo=${Uri.encodeQueryComponent(docNo)}");
    final headers = await localHeaders();

    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final data = json.decode(utf8.decode(res.bodyBytes));
      if (data["success"] == true) return data;
      return null;
    } catch (_) {
      return null;
    }
  }

  // ==================== ÜRÜN ARAMA ====================
  static Future<List<Map<String, dynamic>>> searchItems(String query) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return [];
    
    final uri = Uri.parse("$url/api/islem/search-items?q=${Uri.encodeQueryComponent(query)}");
    final headers = await localHeaders();
    
    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return [];
      final data = json.decode(utf8.decode(res.bodyBytes));
      if (data["success"] == true) {
        return List<Map<String, dynamic>>.from(data["data"]);
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  // ==================== VARYANTLARI GETİR ====================
  static Future<List<Map<String, dynamic>>> getItemVariants(String itemCode) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return [];

    final uri = Uri.parse("$url/api/islem/item-variants?itemCode=${Uri.encodeQueryComponent(itemCode)}");
    final headers = await localHeaders();

    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return [];
      final data = json.decode(utf8.decode(res.bodyBytes));
      if (data["success"] == true) {
        return List<Map<String, dynamic>>.from(data["data"]);
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  // ==================== MAĞAZA TRANSFER (SHIPMENT) POST ====================
  static Future<Map<String, dynamic>> magazaTransfer({
    required Map<String, dynamic> header,
    required List<Map<String, dynamic>> lines,
    required String fromWarehouse,
    required String toWarehouse,
  }) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return {"success": false, "message": "Local API URL yok."};

    final uri = Uri.parse("$url/api/islem/magaza-transfer");
    final headers = await localHeaders();

    final body = json.encode({
      "Header": header,
      "Lines": lines,
      "Extras": {
        "FromWarehouse": fromWarehouse,
        "ToWarehouse": toWarehouse,
      }
    });

    try {
      final res = await http.post(uri, headers: headers, body: body).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) return {"success": false, "message": "HTTP Hatası: ${res.statusCode}"};
      final data = json.decode(utf8.decode(res.bodyBytes));
      return data;
    } catch (e) {
      return {"success": false, "message": "Bağlantı hatası: $e"};
    }
  }

  // ==================== HEDEF MAĞAZALAR ====================
  static Future<List<Map<String, String>>> getTargetStores() async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return [];

    final uri = Uri.parse("$url/api/islem/target-stores");
    final headers = await localHeaders();

    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return [];

      final data = json.decode(utf8.decode(res.bodyBytes));
      if (data["success"] != true || data["data"] == null) return [];

      final list = data["data"] as List<dynamic>;
      return list.map((e) {
        final code = (e["storeCode"] ?? e["StoreCode"] ?? e["code"] ?? "").toString().trim();
        final name = (e["storeName"] ?? e["StoreName"] ?? e["name"] ?? "İsim Yok").toString();
        final officeCode = (e["officeCode"] ?? e["OfficeCode"] ?? "M").toString();
        return {"code": code, "name": name, "officeCode": officeCode};
      }).where((store) => store["code"]!.isNotEmpty).toList();
    } catch (e) {
      return [];
    }
  }

  // ==================== STOK TRANSFER (Ofis Depolar Arası) ====================
  static Future<Map<String, dynamic>> stokTransfer({
    required Map<String, dynamic> header,
    required List<Map<String, dynamic>> lines,
    required String fromWarehouse,
    required String toWarehouse,
  }) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    final uri = Uri.parse("$url/api/islem/stok-transfer");
    final headers = await localHeaders();

    final mappedLines = lines.map((line) {
      return {
        "ItemCode": line["ItemCode"],
        "ColorCode": line["ColorCode"] ?? "",
        "ItemDim1Code": line["ItemDim1Code"] ?? "",
        "ItemDim2Code": line["ItemDim2Code"] ?? "",
        "ItemDim3Code": line["ItemDim3Code"] ?? "",
        "Qty": line["Qty"],
        "LotCode": line["LotCode"] ?? "",
        "SerialNumberCode": line["SerialNumberCode"] ?? "",
        "TempID": line["TempID"] ?? 0 
      };
    }).toList();

    final body = json.encode({
      "Header": header,
      "Lines": mappedLines,
      "Extras": {
        "FromWarehouse": fromWarehouse,
        "ToWarehouse": toWarehouse,
      }
    });

    try {
      final res = await http.post(uri, headers: headers, body: body).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) return {"success": false, "message": "HTTP ${res.statusCode}"};
      return json.decode(utf8.decode(res.bodyBytes));
    } catch (e) {
      return {"success": false, "message": "Bağlantı hatası: $e"};
    }
  }
  
  // ==================== SERİ NO DOĞRULAMA (BASİT) ====================
  static Future<Map<String, dynamic>> validateSerial(String itemCode, String serialNumber, String warehouseCode) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    final uri = Uri.parse("$url/api/islem/validate-serial"
        "?itemCode=${Uri.encodeQueryComponent(itemCode)}"
        "&serialNumber=${Uri.encodeQueryComponent(serialNumber)}"
        "&warehouseCode=${Uri.encodeQueryComponent(warehouseCode)}");
    final headers = await localHeaders();

    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return {"success": false, "message": "Sunucu hatası"};
      return json.decode(utf8.decode(res.bodyBytes));
    } catch (e) {
      return {"success": false, "message": "Bağlantı hatası: $e"};
    }
  }

// ==================== STOK TRANSFER FİŞİ GETİR (DÜZENLEME) ====================
  static Future<Map<String, dynamic>?> getStokTransfer(String docNo) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    
    // C# tarafındaki Route ismiyle aynı olmalı: "get-stok-transfer"
    final uri = Uri.parse("$url/api/islem/get-stok-transfer?docNo=${Uri.encodeQueryComponent(docNo)}");
    final headers = await localHeaders();

    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 15));
      
      // Sunucu hatası varsa null dön
      if (res.statusCode != 200) return null;
      
      // JSON'u çöz
      final data = json.decode(utf8.decode(res.bodyBytes));
      
      // Başarılı da olsa başarısız da olsa datayı dön (Hata mesajını UI'da göstermek için)
      return data;
      
    } catch (_) { 
      return null; 
    }
  }
  // ==================== BEKLEYEN TRANSFERLERİ GETİR ====================
  static Future<List<Map<String, dynamic>>> getPendingTransfers(int type) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    if (url.isEmpty) return [];

    final uri = Uri.parse("$url/api/islem/bekleyen-transferler?type=$type");
    final headers = await localHeaders();

    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return [];
      
      final data = json.decode(utf8.decode(res.bodyBytes));
      if (data["success"] == true) {
        return List<Map<String, dynamic>>.from(data["data"]);
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  // ==================== TRANSFER ONAYLA (FİŞ BAZLI) ====================
  static Future<Map<String, dynamic>> approveTransferDoc(String docNo, int type) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    final uri = Uri.parse("$url/api/islem/transfer-onayla-doc");
    final headers = await localHeaders();

    final body = json.encode({
      "DocNo": docNo,
      "User": sp.getString("username") ?? "Mobile",
      "Type": type
    });

    try {
      final res = await http.post(uri, headers: headers, body: body);
      return json.decode(utf8.decode(res.bodyBytes));
    } catch (e) {
      return {"success": false, "message": "Bağlantı hatası: $e"};
    }
  }

  // ==================== TRANSFER ONAYLA (ÜRÜN BAZLI) ====================
  static Future<Map<String, dynamic>> approveTransferItems(String docNo, int type, List<Map<String, dynamic>> lines) async {
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString("localApiUrl") ?? "";
    final uri = Uri.parse("$url/api/islem/transfer-onayla-urun");
    final headers = await localHeaders();

    final body = json.encode({
      "DocNo": docNo,
      "User": sp.getString("username") ?? "Mobile",
      "Type": type, 
      "Lines": lines.map((e) => {
        "ItemCode": e["ItemCode"],
        "ColorCode": e["ColorCode"],
        "ItemDim1Code": e["ItemDim1Code"],
        "ScannedQty": e["ScannedQty"]
      }).toList()
    });

    try {
      final res = await http.post(uri, headers: headers, body: body);
      return json.decode(utf8.decode(res.bodyBytes));
    } catch (e) {
      return {"success": false, "message": "Hata: $e"};
    }
  }
}