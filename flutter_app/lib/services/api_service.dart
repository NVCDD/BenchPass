import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/models.dart';
import 'auth_storage.dart';

class ApiException implements Exception {
  final String message;
  final int statusCode;
  ApiException(this.message, this.statusCode);
  @override
  String toString() => message;
}

class ApiService {
  static Future<Map<String, String>> _headers({bool auth = true}) async {
    final h = <String, String>{'Content-Type': 'application/json'};
    if (auth) {
      final token = await AuthStorage.getValidToken();
      if (token != null) {
        h['Authorization'] = 'Bearer $token';
        h['X-Session-Token'] = token;
      }
    }
    return h;
  }

  static Map<String, dynamic> _decode(http.Response res) {
    Map<String, dynamic> data;
    try {
      data = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException('Unexpected server response (${res.statusCode}).', res.statusCode);
    }
    if (res.statusCode >= 400 || data['ok'] == false) {
      throw ApiException(data['error']?.toString() ?? 'Request failed', res.statusCode);
    }
    return data;
  }

  // ---- Auth, CAPTCHA & Email OTP ----

  static Future<Map<String, dynamic>> fetchCaptcha() async {
    final res = await http.get(Uri.parse('${ApiConfig.baseUrl}/captcha.php'));
    return _decode(res);
  }

  static Future<Map<String, dynamic>> sendOtp(String email) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/send_otp.php'),
      headers: await _headers(auth: false),
      body: jsonEncode({'email': email}),
    );
    return _decode(res);
  }

  static Future<Map<String, dynamic>> verifyOtp(String email, String otp) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/verify_otp.php'),
      headers: await _headers(auth: false),
      body: jsonEncode({'email': email, 'otp': otp}),
    );
    return _decode(res);
  }

  static Future<AppUser> register({
    required String fullName,
    required String email,
    required String password,
    required String role,
    required String idNumber,
    required String department,
    required String captchaToken,
    required String captchaAnswer,
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/register.php'),
      headers: await _headers(auth: false),
      body: jsonEncode({
        'full_name': fullName,
        'email': email,
        'password': password,
        'role': role,
        'student_or_staff_id': idNumber,
        'department': department,
        'captcha_token': captchaToken,
        'captcha_answer': captchaAnswer,
      }),
    );
    final data = _decode(res);
    final user = AppUser.fromJson(data['user']);
    await AuthStorage.saveSession(
      token: data['token'].toString(),
      expiresAt: data['expires_at'].toString(),
      user: user,
    );
    return user;
  }

  static Future<AppUser> login({
    required String email,
    required String password,
    required String captchaToken,
    required String captchaAnswer,
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/login.php'),
      headers: await _headers(auth: false),
      body: jsonEncode({
        'email': email,
        'password': password,
        'captcha_token': captchaToken,
        'captcha_answer': captchaAnswer,
      }),
    );
    final data = _decode(res);
    final user = AppUser.fromJson(data['user']);
    await AuthStorage.saveSession(
      token: data['token'].toString(),
      expiresAt: data['expires_at'].toString(),
      user: user,
    );
    return user;
  }

  static Future<AppUser?> restoreSession() async {
    final token = await AuthStorage.getValidToken();
    if (token == null) return null;
    try {
      final res = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/session.php'),
        headers: await _headers(auth: true),
      );
      final data = _decode(res);
      final user = AppUser.fromJson(data['user']);
      await AuthStorage.saveSession(
        token: token,
        expiresAt: data['expires_at'].toString(),
        user: user,
      );
      return user;
    } catch (_) {
      await AuthStorage.clear();
      return null;
    }
  }

  static Future<void> logout() async {
    try {
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/logout.php'),
        headers: await _headers(auth: true),
      );
    } catch (_) {}
    await AuthStorage.clear();
  }

  // ---- Metadata ----

  static Future<({List<CategoryItem> categories, List<LabBay> labs})> fetchMeta() async {
    final res = await http.get(Uri.parse('${ApiConfig.baseUrl}/meta.php'));
    final data = _decode(res);
    final cats = (data['categories'] as List)
        .map((e) => CategoryItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final labs = (data['labs_bays'] as List)
        .map((e) => LabBay.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return (categories: cats, labs: labs);
  }

  // ---- Borrower Endpoints ----

  static Future<({List<EquipmentItem> items, bool borrowerConflict, String? conflictMessage})>
      searchEquipment({
    int? categoryId,
    int? labBayId,
    required String startTime,
    required String endTime,
    String? query,
  }) async {
    final qp = <String, String>{
      'start_time': startTime,
      'end_time': endTime,
      if (categoryId != null) 'category_id': categoryId.toString(),
      if (labBayId != null) 'lab_bay_id': labBayId.toString(),
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
    };
    final uri = Uri.parse('${ApiConfig.baseUrl}/equipment_search.php').replace(queryParameters: qp);
    final res = await http.get(uri, headers: await _headers());
    final data = _decode(res);
    final items = (data['items'] as List)
        .map((e) => EquipmentItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return (
      items: items,
      borrowerConflict: data['borrower_conflict'] == true,
      conflictMessage: data['conflict_message']?.toString(),
    );
  }

  static Future<List<LoanItem>> fetchBorrowerLoans() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/loans.php'),
      headers: await _headers(),
    );
    final data = _decode(res);
    return (data['loans'] as List)
        .map((e) => LoanItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<void> createLoan({
    required int equipmentId,
    required int quantity,
    required String startTime,
    required String endTime,
    String? notes,
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/loans.php'),
      headers: await _headers(),
      body: jsonEncode({
        'equipment_id': equipmentId,
        'quantity': quantity,
        'start_time': startTime,
        'end_time': endTime,
        'notes': notes ?? '',
      }),
    );
    _decode(res);
  }

  static Future<void> updateBorrowerLoan(int loanId, String action) async {
    final res = await http.patch(
      Uri.parse('${ApiConfig.baseUrl}/loans.php'),
      headers: await _headers(),
      body: jsonEncode({'loan_id': loanId, 'action': action}),
    );
    _decode(res);
  }

  // ---- Attendant Endpoints ----

  static Future<List<EquipmentItem>> fetchAttendantInventory() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/attendant_inventory.php'),
      headers: await _headers(),
    );
    final data = _decode(res);
    return (data['items'] as List)
        .map((e) => EquipmentItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<void> createEquipment({
    required String name,
    required int categoryId,
    required int labBayId,
    required String specs,
    required int totalStock,
    required List<Map<String, dynamic>> windows,
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/attendant_inventory.php'),
      headers: await _headers(),
      body: jsonEncode({
        'name': name,
        'category_id': categoryId,
        'lab_bay_id': labBayId,
        'specs': specs,
        'total_stock': totalStock,
        'windows': windows,
      }),
    );
    _decode(res);
  }

  static Future<void> updateEquipment({
    required int id,
    required String name,
    required String specs,
    required int totalStock,
  }) async {
    final res = await http.put(
      Uri.parse('${ApiConfig.baseUrl}/attendant_inventory.php'),
      headers: await _headers(),
      body: jsonEncode({
        'id': id,
        'name': name,
        'specs': specs,
        'total_stock': totalStock,
      }),
    );
    _decode(res);
  }

  static Future<void> addAvailabilityWindow({
    required int equipmentId,
    required int dayOfWeek,
    required String startTime,
    required String endTime,
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/attendant_windows.php'),
      headers: await _headers(),
      body: jsonEncode({
        'equipment_id': equipmentId,
        'day_of_week': dayOfWeek,
        'start_time': startTime,
        'end_time': endTime,
      }),
    );
    _decode(res);
  }

  static Future<void> deleteAvailabilityWindow(int windowId) async {
    final res = await http.delete(
      Uri.parse('${ApiConfig.baseUrl}/attendant_windows.php?id=$windowId'),
      headers: await _headers(),
    );
    _decode(res);
  }

  static Future<List<LoanItem>> fetchAttendantLoans() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/attendant_loans.php'),
      headers: await _headers(),
    );
    final data = _decode(res);
    return (data['loans'] as List)
        .map((e) => LoanItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<void> updateAttendantLoanStatus(int loanId, String status) async {
    final res = await http.patch(
      Uri.parse('${ApiConfig.baseUrl}/attendant_loans.php'),
      headers: await _headers(),
      body: jsonEncode({'loan_id': loanId, 'status': status}),
    );
    _decode(res);
  }

  // ---- Admin Analytics ----

  static Future<Map<String, dynamic>> fetchAdminAnalytics({
    int? categoryId,
    int? labBayId,
    String? status,
  }) async {
    final qp = <String, String>{
      if (categoryId != null) 'category_id': categoryId.toString(),
      if (labBayId != null) 'lab_bay_id': labBayId.toString(),
      if (status != null && status.isNotEmpty) 'status': status,
    };
    final uri = Uri.parse('${ApiConfig.baseUrl}/admin_analytics.php').replace(queryParameters: qp);
    final res = await http.get(uri, headers: await _headers());
    return _decode(res);
  }
}
