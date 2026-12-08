import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/scan_response.dart';
import '../models/app_models.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  String? _serverUrl;
  String? _token;
  UserSession? _currentUser;
  final String _deviceName = Platform.localHostname;

  String? get serverUrl => _serverUrl;
  bool get isConnected => _serverUrl != null && _serverUrl!.isNotEmpty;
  bool get isLoggedIn => _token != null && _token!.isNotEmpty;
  UserSession? get currentUser => _currentUser;

  static const String _prefKeyServer = 'blueledger_server_url';
  static const String _prefKeyToken = 'blueledger_token';
  static const String _prefKeyUser = 'blueledger_user';

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _serverUrl = prefs.getString(_prefKeyServer);
    _token = prefs.getString(_prefKeyToken);
    final userJson = prefs.getString(_prefKeyUser);
    if (userJson != null && userJson.isNotEmpty) {
      try {
        _currentUser = UserSession.fromJson(jsonDecode(userJson));
      } catch (_) {
        _currentUser = null;
      }
    }
  }

  Future<void> setServerUrl(String url) async {
    String cleanUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      cleanUrl = 'http://$cleanUrl';
    }
    _serverUrl = cleanUrl;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKeyServer, cleanUrl);
  }

  Future<void> clearServer() async {
    _serverUrl = null;
    _token = null;
    _currentUser = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefKeyServer);
    await prefs.remove(_prefKeyToken);
    await prefs.remove(_prefKeyUser);
  }

  Future<void> clearSession() async {
    _token = null;
    _currentUser = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefKeyToken);
    await prefs.remove(_prefKeyUser);
  }

  Map<String, String> _headers({bool json = false}) {
    final headers = <String, String>{
      'X-Device-Name': _deviceName,
    };
    if (json) headers['Content-Type'] = 'application/json';
    if (_token != null && _token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  Future<bool> testConnection(String url) async {
    String cleanUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      cleanUrl = 'http://$cleanUrl';
    }
    try {
      final response = await http
          .get(
            Uri.parse('$cleanUrl/api/status'),
            headers: {'X-Device-Name': _deviceName},
          )
          .timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['status'] == 'ok' || data['appName'] == 'BlueLedger';
      }
    } catch (_) {}
    return false;
  }

  // ─── Auth ──────────────────────────────────────────────────────────────────

  Future<UserSession?> login(String username, String password) async {
    if (!isConnected || _serverUrl == null) return null;
    try {
      final response = await http
          .post(
            Uri.parse('$_serverUrl/api/login'),
            headers: _headers(json: true),
            body: jsonEncode({'username': username, 'password': password}),
          )
          .timeout(const Duration(seconds: 10));

      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode == 200 && data['success'] == true) {
        _token = data['token']?.toString();
        _currentUser = UserSession.fromJson(data['user']);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefKeyToken, _token ?? '');
        await prefs.setString(_prefKeyUser, jsonEncode(_currentUser!.toJson()));
        return _currentUser;
      }
    } catch (_) {}
    return null;
  }

  Future<UserSession?> loginWithQrToken(String qrToken) async {
    if (!isConnected || _serverUrl == null) return null;
    try {
      final response = await http
          .post(
            Uri.parse('$_serverUrl/api/qr-login'),
            headers: _headers(json: true),
            body: jsonEncode({'token': qrToken.trim()}),
          )
          .timeout(const Duration(seconds: 10));

      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode == 200 && data['success'] == true) {
        _token = data['token']?.toString();
        _currentUser = UserSession.fromJson(data['user']);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefKeyToken, _token ?? '');
        await prefs.setString(_prefKeyUser, jsonEncode(_currentUser!.toJson()));
        return _currentUser;
      }
    } catch (_) {}
    return null;
  }

  String? getImageUrl(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    final clean = path.trim();
    if (clean.startsWith('http://') || clean.startsWith('https://')) return clean;
    if (_serverUrl == null) return null;
    String fn = clean;
    if (fn.contains('/') || fn.contains('\\')) {
      fn = fn.split(RegExp(r'[/\\]')).last;
    }
    return '$_serverUrl/api/images/$fn';
  }

  Future<void> logout() async {
    if (isConnected && _serverUrl != null) {
      try {
        await http
            .post(Uri.parse('$_serverUrl/api/logout'), headers: _headers())
            .timeout(const Duration(seconds: 4));
      } catch (_) {}
    }
    await clearSession();
  }

  // ─── Dashboard ─────────────────────────────────────────────────────────────

  Future<DashboardSummary?> fetchDashboard() async {
    if (!isConnected || _serverUrl == null) return null;
    try {
      final response = await http
          .get(Uri.parse('$_serverUrl/api/dashboard'), headers: _headers())
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return null;
      }
      if (response.statusCode == 200) {
        return DashboardSummary.fromJson(jsonDecode(utf8.decode(response.bodyBytes)));
      }
    } catch (_) {}
    return null;
  }

  // ─── Categories ────────────────────────────────────────────────────────────

  Future<List<CategoryItem>> fetchCategories() async {
    final result = <CategoryItem>[];
    if (!isConnected || _serverUrl == null) return result;
    try {
      final response = await http
          .get(Uri.parse('$_serverUrl/api/categories'), headers: _headers())
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return result;
      }
      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        final list = data['categories'] as List? ?? [];
        for (final c in list) {
          result.add(CategoryItem.fromJson(c));
        }
      }
    } catch (_) {}
    return result;
  }

  // ─── Products ──────────────────────────────────────────────────────────────

  Future<List<ProductItem>> searchProducts(String query) async {
    final result = <ProductItem>[];
    if (!isConnected || _serverUrl == null) return result;
    try {
      final uri = Uri.parse('$_serverUrl/api/products')
          .replace(queryParameters: {'search': query.trim()});
      final response = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 10));

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return result;
      }
      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        final list = data['products'] as List? ?? [];
        for (final p in list) {
          result.add(ProductItem.fromJson(p));
        }
      }
    } catch (_) {}
    return result;
  }

  Future<Map<String, dynamic>> addProduct({
    required String name,
    String? barcode,
    String? reference,
    int? categoryId,
    required double purchasePrice,
    required double sellingPrice,
    double minSellingPrice = 0,
    required double stockQuantity,
    double minStockAlert = 0,
    double tvaRate = 0,
    String unit = 'PIECE',
    String? baseUnitLabel,
    List<ProductPackagingItem> packagings = const [],
    String? imagePath,
  }) async {
    if (!isConnected || _serverUrl == null) {
      return {'success': false, 'error': 'Serveur non connecté'};
    }
    try {
      final response = await http
          .post(
            Uri.parse('$_serverUrl/api/products'),
            headers: _headers(json: true),
            body: jsonEncode({
              'name': name,
              if (barcode != null && barcode.isNotEmpty) 'barcode': barcode,
              if (reference != null && reference.isNotEmpty) 'reference': reference,
              'categoryId': categoryId,
              'purchasePrice': purchasePrice,
              'sellingPrice': sellingPrice,
              'minSellingPrice': minSellingPrice,
              'stockQuantity': stockQuantity,
              'minStockAlert': minStockAlert,
              'tvaRate': tvaRate,
              'unit': unit,
              if (baseUnitLabel != null && baseUnitLabel.isNotEmpty) 'baseUnitLabel': baseUnitLabel,
              'packagings': packagings.map((e) => e.toJson()).toList(),
              if (imagePath != null && imagePath.isNotEmpty) 'imagePath': imagePath,
            }),
          )
          .timeout(const Duration(seconds: 15));

      final data = _decodeBody(response);
      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return {'success': false, 'error': 'Session expirée'};
      }
      if (response.statusCode == 200) {
        return data ?? {'success': true};
      }
      return {'success': false, 'error': data?['error']?.toString() ?? 'Erreur'};
    } catch (_) {
      return {'success': false, 'error': 'Impossible d\'atteindre le serveur'};
    }
  }

  Map<String, dynamic>? _decodeBody(http.Response response) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> _sendJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    if (!isConnected || _serverUrl == null) {
      return {'success': false, 'error': 'Serveur non connecté'};
    }
    try {
      var uri = Uri.parse('$_serverUrl$path');
      if (query != null && query.isNotEmpty) {
        uri = uri.replace(queryParameters: query);
      }
      final encoded = body == null ? null : jsonEncode(body);
      final response = switch (method.toUpperCase()) {
        'POST' => await http
            .post(uri, headers: _headers(json: body != null), body: encoded)
            .timeout(timeout),
        'PUT' => await http
            .put(uri, headers: _headers(json: body != null), body: encoded)
            .timeout(timeout),
        'DELETE' => await http
            .delete(uri, headers: _headers(json: body != null), body: encoded)
            .timeout(timeout),
        _ => await http.get(uri, headers: _headers()).timeout(timeout),
      };
      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return {'success': false, 'error': 'Session expirée'};
      }
      final data = _decodeBody(response);
      return data ?? {'success': response.statusCode >= 200 && response.statusCode < 300};
    } catch (_) {
      return {'success': false, 'error': 'Impossible d\'atteindre le serveur'};
    }
  }

  // ─── Categories (write) ─────────────────────────────────────────────────────

  Future<Map<String, dynamic>> createCategory({
    required String name,
    String? description,
  }) {
    return _sendJson(
      'POST',
      '/api/categories',
      body: {
        'name': name,
        if (description != null && description.isNotEmpty) 'description': description,
      },
    );
  }

  Future<Map<String, dynamic>> updateCategory(
    int id, {
    String? name,
    String? description,
    String? imagePath,
  }) {
    return _sendJson(
      'PUT',
      '/api/categories/$id',
      body: {
        if (name != null) 'name': name,
        if (description != null) 'description': description,
        if (imagePath != null) 'imagePath': imagePath,
      },
    );
  }

  Future<Map<String, dynamic>> deleteCategory(int id) {
    return _sendJson('DELETE', '/api/categories/$id');
  }

  // ─── Products (write) ───────────────────────────────────────────────────────

  Future<Map<String, dynamic>> updateProduct(
    int id, {
    String? name,
    String? barcode,
    String? reference,
    int? categoryId,
    double? purchasePrice,
    double? sellingPrice,
    double? minSellingPrice,
    double? minStockAlert,
    double? tvaRate,
    String? unit,
    String? baseUnitLabel,
    List<ProductPackagingItem>? packagings,
    String? imagePath,
  }) {
    return _sendJson(
      'PUT',
      '/api/products/$id',
      body: {
        if (name != null) 'name': name,
        if (barcode != null) 'barcode': barcode,
        if (reference != null) 'reference': reference,
        if (categoryId != null) 'categoryId': categoryId,
        if (purchasePrice != null) 'purchasePrice': purchasePrice,
        if (sellingPrice != null) 'sellingPrice': sellingPrice,
        if (minSellingPrice != null) 'minSellingPrice': minSellingPrice,
        if (minStockAlert != null) 'minStockAlert': minStockAlert,
        if (tvaRate != null) 'tvaRate': tvaRate,
        if (unit != null) 'unit': unit,
        if (baseUnitLabel != null) 'baseUnitLabel': baseUnitLabel,
        if (packagings != null) 'packagings': packagings.map((e) => e.toJson()).toList(),
        if (imagePath != null) 'imagePath': imagePath,
      },
    );
  }

  Future<Map<String, dynamic>> deleteProduct(int id) {
    return _sendJson('DELETE', '/api/products/$id');
  }

  Future<Map<String, dynamic>> adjustStock(int id, double newStock, String reason) {
    return _sendJson(
      'POST',
      '/api/products/$id/stock',
      body: {
        'stockQuantity': newStock,
        'reason': reason,
      },
    );
  }

  // ─── Clients & credits ──────────────────────────────────────────────────────

  Future<List<ClientItem>> fetchClients({
    String search = '',
    String filter = 'ALL',
  }) async {
    final result = <ClientItem>[];
    final res = await _sendJson(
      'GET',
      '/api/clients',
      query: {
        if (search.isNotEmpty) 'search': search,
        if (filter != 'ALL') 'filter': filter,
      },
    );
    final list = res['clients'] as List? ?? [];
    for (final c in list) {
      result.add(ClientItem.fromJson(c));
    }
    return result;
  }

  Future<ClientDetail?> fetchClientDetail(int id) async {
    final res = await _sendJson('GET', '/api/clients/$id');
    if (res['client'] == null) return null;
    return ClientDetail.fromJson(res);
  }

  Future<List<FactureItem>> fetchClientFactures(int clientId) async {
    final result = <FactureItem>[];
    final res = await _sendJson('GET', '/api/clients/$clientId/factures');
    final list = res['factures'] as List? ?? [];
    for (final f in list) {
      result.add(FactureItem.fromJson(f));
    }
    return result;
  }

  Future<List<CreditMovementItem>> fetchClientMovements(int clientId) async {
    final result = <CreditMovementItem>[];
    final res = await _sendJson('GET', '/api/clients/$clientId/movements');
    final list = res['movements'] as List? ?? [];
    for (final m in list) {
      result.add(CreditMovementItem.fromJson(m));
    }
    return result;
  }

  Future<Map<String, dynamic>> createClient({
    required String nom,
    required String telephone,
    String? cin,
    String? email,
    double maxCreditLimit = 0,
  }) {
    return _sendJson(
      'POST',
      '/api/clients',
      body: {
        'nom': nom,
        'telephone': telephone,
        if (cin != null && cin.isNotEmpty) 'cin': cin,
        if (email != null && email.isNotEmpty) 'email': email,
        'maxCreditLimit': maxCreditLimit,
      },
    );
  }

  Future<Map<String, dynamic>> updateClient(
    int id, {
    String? nom,
    String? telephone,
    String? cin,
    String? email,
    double? maxCreditLimit,
  }) {
    return _sendJson(
      'PUT',
      '/api/clients/$id',
      body: {
        if (nom != null) 'nom': nom,
        if (telephone != null) 'telephone': telephone,
        if (cin != null) 'cin': cin,
        if (email != null) 'email': email,
        if (maxCreditLimit != null) 'maxCreditLimit': maxCreditLimit,
      },
    );
  }

  Future<Map<String, dynamic>> deleteClient(int id) {
    return _sendJson('DELETE', '/api/clients/$id');
  }

  Future<Map<String, dynamic>> addDirectCredit(
    int clientId, {
    required double amount,
    String description = '',
  }) {
    return _sendJson(
      'POST',
      '/api/clients/$clientId/credit',
      body: {
        'amount': amount,
        'description': description,
      },
    );
  }

  // ─── Payments ───────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> payInvoice(
    int invoiceId, {
    required double amount,
    String mode = 'CASH',
    String reference = '',
    String note = '',
  }) {
    return _sendJson(
      'POST',
      '/api/payments/invoice',
      body: {
        'invoiceId': invoiceId,
        'amount': amount,
        'paymentMode': mode,
        'reference': reference,
        'note': note,
      },
    );
  }

  Future<Map<String, dynamic>> payClientCredit(
    int clientId, {
    required double amount,
    String mode = 'CASH',
    String reference = '',
    String note = '',
  }) {
    return _sendJson(
      'POST',
      '/api/payments/client',
      body: {
        'clientId': clientId,
        'amount': amount,
        'paymentMode': mode,
        'reference': reference,
        'note': note,
      },
    );
  }

  // ─── Factures ───────────────────────────────────────────────────────────────

  Future<List<FactureItem>> fetchFactures({
    String status = 'ALL',
    String search = '',
  }) async {
    final result = <FactureItem>[];
    final res = await _sendJson(
      'GET',
      '/api/factures',
      query: {
        if (status != 'ALL') 'status': status,
        if (search.isNotEmpty) 'search': search,
      },
    );
    final list = res['factures'] as List? ?? [];
    for (final f in list) {
      result.add(FactureItem.fromJson(f));
    }
    return result;
  }

  Future<FactureDetail?> fetchFactureDetail(int id) async {
    final res = await _sendJson('GET', '/api/factures/$id');
    if (res['facture'] == null) return null;
    return FactureDetail.fromJson(res);
  }

  // ─── Repairs / SAV ──────────────────────────────────────────────────────────

  Future<List<RepairItem>> fetchRepairs({
    String search = '',
    String status = 'ALL',
  }) async {
    final result = <RepairItem>[];
    final res = await _sendJson(
      'GET',
      '/api/repairs',
      query: {
        if (search.isNotEmpty) 'search': search,
        if (status != 'ALL') 'status': status,
      },
    );
    final list = res['repairs'] as List? ?? [];
    for (final r in list) {
      result.add(RepairItem.fromJson(r));
    }
    return result;
  }

  Future<RepairItem?> fetchRepair(int id) async {
    final res = await _sendJson('GET', '/api/repairs/$id');
    final r = res['repair'];
    if (r == null) return null;
    return RepairItem.fromJson(r);
  }

  Future<Map<String, dynamic>> createRepair({
    required String customerName,
    required String customerPhone,
    required String deviceBrand,
    required String deviceModel,
    String color = '',
    String serialNumber = '',
    required String problemDescription,
    String diagnosis = '',
    double estimatedPrice = 0,
    double estimatedPriceHt = 0,
    double repairCost = 0,
    double minSellingPrice = 0,
    double advancePaid = 0,
    double tvaRate = 0,
  }) {
    return _sendJson(
      'POST',
      '/api/repairs',
      body: {
        'customerName': customerName,
        'customerPhone': customerPhone,
        'deviceBrand': deviceBrand,
        'deviceModel': deviceModel,
        if (color.isNotEmpty) 'color': color,
        if (serialNumber.isNotEmpty) 'serialNumber': serialNumber,
        'problemDescription': problemDescription,
        if (diagnosis.isNotEmpty) 'diagnosis': diagnosis,
        'estimatedPrice': estimatedPrice,
        'estimatedPriceHt': estimatedPriceHt,
        'repairCost': repairCost,
        'minSellingPrice': minSellingPrice,
        'advancePaid': advancePaid,
        'tvaRate': tvaRate,
      },
    );
  }

  Future<Map<String, dynamic>> updateRepair(
    int id, {
    String? customerName,
    String? customerPhone,
    String? deviceBrand,
    String? deviceModel,
    String? color,
    String? serialNumber,
    String? problemDescription,
    String? diagnosis,
    double? estimatedPrice,
    double? estimatedPriceHt,
    double? repairCost,
    double? minSellingPrice,
    double? advancePaid,
    double? tvaRate,
  }) {
    return _sendJson(
      'PUT',
      '/api/repairs/$id',
      body: {
        if (customerName != null) 'customerName': customerName,
        if (customerPhone != null) 'customerPhone': customerPhone,
        if (deviceBrand != null) 'deviceBrand': deviceBrand,
        if (deviceModel != null) 'deviceModel': deviceModel,
        if (color != null) 'color': color,
        if (serialNumber != null) 'serialNumber': serialNumber,
        if (problemDescription != null) 'problemDescription': problemDescription,
        if (diagnosis != null) 'diagnosis': diagnosis,
        if (estimatedPrice != null) 'estimatedPrice': estimatedPrice,
        if (estimatedPriceHt != null) 'estimatedPriceHt': estimatedPriceHt,
        if (repairCost != null) 'repairCost': repairCost,
        if (minSellingPrice != null) 'minSellingPrice': minSellingPrice,
        if (advancePaid != null) 'advancePaid': advancePaid,
        if (tvaRate != null) 'tvaRate': tvaRate,
      },
    );
  }

  Future<Map<String, dynamic>> updateRepairStatus(int id, String status) {
    return _sendJson('POST', '/api/repairs/$id/status', body: {'status': status});
  }

  Future<Map<String, dynamic>> annulRepair(int id) {
    return _sendJson('POST', '/api/repairs/$id/annuler');
  }

  /// Envoie une photo vers la galerie d'un dossier SAV (max 6 côté serveur).
  /// Retourne l'id de la photo créée, ou null en cas d'échec.
  Future<int?> uploadRepairPhoto(int repairId, File imageFile, {String? caption}) async {
    if (!isConnected || _serverUrl == null) return null;
    try {
      final bytes = await imageFile.readAsBytes();
      var url = '$_serverUrl/api/repairs/$repairId/photos';
      if (caption != null && caption.trim().isNotEmpty) {
        url += '?caption=${Uri.encodeQueryComponent(caption.trim())}';
      }
      final response = await http
          .post(
            Uri.parse(url),
            headers: {
              'Content-Type': 'image/jpeg',
              'Authorization': 'Bearer $_token',
              'X-Device-Name': _deviceName,
            },
            body: bytes,
          )
          .timeout(const Duration(seconds: 25));
      if (response.statusCode == 200) {
        final data = _decodeBody(response);
        if (data?['success'] == true) {
          return (data?['photoId'] as num?)?.toInt();
        }
      }
    } catch (_) {}
    return null;
  }

  /// Supprime une photo de la galerie d'un dossier SAV.
  Future<bool> deleteRepairPhoto(int photoId) async {
    if (!isConnected || _serverUrl == null) return false;
    try {
      final response = await http
          .delete(
            Uri.parse('$_serverUrl/api/repairs/photos/$photoId'),
            headers: {
              'Authorization': 'Bearer $_token',
              'X-Device-Name': _deviceName,
            },
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return _decodeBody(response)?['success'] == true;
      }
    } catch (_) {}
    return false;
  }

  // ─── Phones ─────────────────────────────────────────────────────────────────

  Future<List<PhoneItem>> fetchPhones({
    String search = '',
    String status = 'ALL',
  }) async {
    final result = <PhoneItem>[];
    final res = await _sendJson(
      'GET',
      '/api/phones',
      query: {
        if (search.isNotEmpty) 'search': search,
        if (status != 'ALL') 'status': status,
      },
    );
    final list = res['phones'] as List? ?? [];
    for (final p in list) {
      result.add(PhoneItem.fromJson(p));
    }
    return result;
  }

  Future<PhoneItem?> fetchPhone(int id) async {
    final res = await _sendJson('GET', '/api/phones/$id');
    final p = res['phone'];
    if (p == null) return null;
    return PhoneItem.fromJson(p);
  }

  Future<Map<String, dynamic>> createPhone({
    String imei = '',
    String imei2 = '',
    String serialNumber = '',
    required String brand,
    required String model,
    String storage = '',
    String ram = '',
    String color = '',
    required String condition,
    double purchasePrice = 0,
    required double sellingPrice,
    double minSellingPrice = 0,
    double tvaRate = 0,
    String imagePath = '',
  }) {
    return _sendJson(
      'POST',
      '/api/phones',
      body: {
        if (imei.isNotEmpty) 'imei': imei,
        if (imei2.isNotEmpty) 'imei2': imei2,
        if (serialNumber.isNotEmpty) 'serialNumber': serialNumber,
        'brand': brand,
        'model': model,
        if (storage.isNotEmpty) 'storage': storage,
        if (ram.isNotEmpty) 'ram': ram,
        if (color.isNotEmpty) 'color': color,
        'condition': condition,
        'purchasePrice': purchasePrice,
        'sellingPrice': sellingPrice,
        'minSellingPrice': minSellingPrice,
        'tvaRate': tvaRate,
        if (imagePath.isNotEmpty) 'imagePath': imagePath,
      },
    );
  }

  Future<Map<String, dynamic>> updatePhone(
    int id, {
    String? imei,
    String? imei2,
    String? serialNumber,
    String? brand,
    String? model,
    String? storage,
    String? ram,
    String? color,
    String? condition,
    double? purchasePrice,
    double? sellingPrice,
    double? minSellingPrice,
    double? tvaRate,
    String? imagePath,
  }) {
    return _sendJson(
      'PUT',
      '/api/phones/$id',
      body: {
        if (imei != null) 'imei': imei,
        if (imei2 != null) 'imei2': imei2,
        if (serialNumber != null) 'serialNumber': serialNumber,
        if (brand != null) 'brand': brand,
        if (model != null) 'model': model,
        if (storage != null) 'storage': storage,
        if (ram != null) 'ram': ram,
        if (color != null) 'color': color,
        if (condition != null) 'condition': condition,
        if (purchasePrice != null) 'purchasePrice': purchasePrice,
        if (sellingPrice != null) 'sellingPrice': sellingPrice,
        if (minSellingPrice != null) 'minSellingPrice': minSellingPrice,
        if (tvaRate != null) 'tvaRate': tvaRate,
        if (imagePath != null) 'imagePath': imagePath,
      },
    );
  }

  Future<Map<String, dynamic>> updatePhoneStatus(int id, String status) {
    return _sendJson('POST', '/api/phones/$id/status', body: {'status': status});
  }

  // ─── Photo upload (returns server filePath) ────────────────────────────────

  Future<String?> uploadProductPhoto(File imageFile) async {
    if (!isConnected || _serverUrl == null) return null;
    try {
      final bytes = await imageFile.readAsBytes();
      final response = await http
          .post(
            Uri.parse('$_serverUrl/api/photo'),
            headers: {
              'Content-Type': 'image/jpeg',
              'Authorization': 'Bearer $_token',
              'X-Device-Name': _deviceName,
            },
            body: bytes,
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) {
        final data = _decodeBody(response);
        final path = data?['filePath']?.toString() ?? data?['filename']?.toString();
        if (path != null && path.isNotEmpty) return path;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _handleUnauthorized() async {
    await clearSession();
  }

  // ─── Existing companion features ───────────────────────────────────────────

  Future<ScanResponse?> sendScan(String code) async {
    if (!isConnected || _serverUrl == null) return null;
    try {
      final response = await http
          .post(
            Uri.parse('$_serverUrl/api/scan'),
            headers: _headers(json: true),
            body: jsonEncode({'code': code.trim()}),
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        return ScanResponse.fromJson(data);
      }
    } catch (_) {}
    return null;
  }

  Future<bool> uploadPhoto(File imageFile) async {
    if (!isConnected || _serverUrl == null) return false;
    try {
      final bytes = await imageFile.readAsBytes();
      final response = await http
          .post(
            Uri.parse('$_serverUrl/api/photo'),
            headers: {
              'Content-Type': 'image/jpeg',
              'X-Device-Name': _deviceName,
            },
            body: bytes,
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        return data['success'] == true;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> ping() async {
    if (!isConnected || _serverUrl == null) return false;
    try {
      final response = await http
          .get(
            Uri.parse('$_serverUrl/api/ping'),
            headers: _headers(),
          )
          .timeout(const Duration(seconds: 3));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}
