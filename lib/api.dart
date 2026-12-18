import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Where the backend lives.
/// - Web: same origin as the page (the Worker serves both).
/// - Mobile: pass --dart-define=API_BASE=https://your-worker.workers.dev
String apiBase() {
  const fromEnv = String.fromEnvironment('API_BASE');
  if (fromEnv.isNotEmpty) return fromEnv;
  if (kIsWeb) return Uri.base.origin;
  return defaultTargetPlatform == TargetPlatform.android ? 'http://10.0.2.2:8787' : 'http://localhost:8787';
}

class ApiError implements Exception {
  final String message;
  final int status;
  ApiError(this.message, this.status);
  @override
  String toString() => message;
}

class Person {
  final String id;
  final String name;
  final String phone;
  Person(this.id, this.name, this.phone);
  static Person? from(dynamic j) => j == null ? null : Person(j['id'], j['name'], j['phone']);
}

class AppUser {
  final String id;
  final String name;
  final String phone;
  final String role; // buyer | vendor | rider
  AppUser(this.id, this.name, this.phone, this.role);
  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(j['id'], j['name'], j['phone'], j['role']);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'phone': phone, 'role': role};
  String get firstName => name.split(' ').first;
}

class Order {
  final String id;
  final String code;
  final String item;
  final String? note;
  final String? address;
  final int amountNgn;
  final int deliveryFeeNgn;
  final int totalNgn;
  final String status;
  final String? paymentHash;
  final bool riderPaid;
  final String? lastError;
  final Person? vendor;
  final Person? buyer;
  final Person? rider;
  final String shareUrl;
  final int createdAt;
  final int? expiresAt;

  Order.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        code = j['code'],
        item = j['item'],
        note = j['note'],
        address = j['address'],
        amountNgn = (j['amountNgn'] as num).toInt(),
        deliveryFeeNgn = (j['deliveryFeeNgn'] as num).toInt(),
        totalNgn = (j['totalNgn'] as num).toInt(),
        status = j['status'],
        paymentHash = j['paymentHash'],
        riderPaid = j['riderPaid'] == true,
        lastError = j['lastError'],
        vendor = Person.from(j['vendor']),
        buyer = Person.from(j['buyer']),
        rider = Person.from(j['rider']),
        shareUrl = j['shareUrl'],
        createdAt = (j['createdAt'] as num).toInt(),
        expiresAt = (j['expiresAt'] as num?)?.toInt();

  bool get isActive => status == 'awaiting_payment' || status == 'locked';
  String fullShareUrl() => shareUrl.startsWith('http') ? shareUrl : '${apiBase()}$shareUrl';
}

class VendorSummary {
  final int earnedNgn, lockedNgn, lockedCount, delivered, refunded;
  VendorSummary.fromJson(Map<String, dynamic> j)
      : earnedNgn = (j['earnedNgn'] as num).toInt(),
        lockedNgn = (j['lockedNgn'] as num).toInt(),
        lockedCount = (j['lockedCount'] as num).toInt(),
        delivered = (j['delivered'] as num).toInt(),
        refunded = (j['refunded'] as num).toInt();
}

/// Signed-in session plus every backend call.
class Api extends ChangeNotifier {
  Api._();
  static final Api i = Api._();

  String? token;
  AppUser? user;
  String? pendingOrderId; // an order link opened before signing in

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    token = p.getString('token');
    final u = p.getString('user');
    if (u != null) user = AppUser.fromJson(jsonDecode(u));
    notifyListeners();
    // Check the session in the background so the app opens instantly, even offline.
    if (token != null) _verify();
  }

  Future<void> _verify() async {
    final p = await SharedPreferences.getInstance();
    {
      try {
        final r = await _req('GET', '/api/me');
        user = AppUser.fromJson(r['user']);
        await p.setString('user', jsonEncode(user!.toJson()));
      } on ApiError catch (e) {
        if (e.status == 401) await signOut();
      } catch (_) {
        // offline: keep the cached user
      }
    }
    notifyListeners();
  }

  Future<void> signIn(String name, String phone, String role) async {
    final r = await _req('POST', '/api/auth', body: {'name': name, 'phone': phone, 'role': role}, auth: false);
    token = r['token'];
    user = AppUser.fromJson(r['user']);
    final p = await SharedPreferences.getInstance();
    await p.setString('token', token!);
    await p.setString('user', jsonEncode(user!.toJson()));
    notifyListeners();
  }

  Future<void> signOut() async {
    token = null;
    user = null;
    final p = await SharedPreferences.getInstance();
    await p.remove('token');
    await p.remove('user');
    notifyListeners();
  }

  Future<Map<String, dynamic>> _req(String method, String path, {Map<String, dynamic>? body, bool auth = true}) async {
    final uri = Uri.parse('${apiBase()}$path');
    final headers = {'content-type': 'application/json', if (auth && token != null) 'authorization': 'Bearer $token'};
    http.Response res;
    try {
      res = method == 'GET'
          ? await http.get(uri, headers: headers).timeout(const Duration(seconds: 40))
          : await http.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 40));
    } catch (_) {
      throw ApiError('Can’t reach DropCode. Check your connection.', 0);
    }
    Map<String, dynamic> j;
    try {
      j = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiError('Unexpected reply from the server (${res.statusCode})', res.statusCode);
    }
    if (res.statusCode >= 400) throw ApiError(j['error']?.toString() ?? 'Something went wrong', res.statusCode);
    return j;
  }

  Future<List<Order>> orders({String? scope}) async {
    final r = await _req('GET', '/api/orders${scope != null ? '?scope=$scope' : ''}');
    return (r['orders'] as List).map((o) => Order.fromJson(o)).toList();
  }

  Future<Order> order(String id, {bool sync = false}) async =>
      Order.fromJson((await _req('GET', '/api/orders/$id${sync ? '?sync=1' : ''}'))['order']);

  Future<VendorSummary> vendorSummary() async => VendorSummary.fromJson(await _req('GET', '/api/vendor/summary'));

  Future<Order> createOrder({required String item, required int amountNgn, required int deliveryFeeNgn, String? address, String? note}) async =>
      Order.fromJson((await _req('POST', '/api/orders', body: {
        'item': item,
        'amountNgn': amountNgn,
        'deliveryFeeNgn': deliveryFeeNgn,
        if (address != null && address.isNotEmpty) 'address': address,
        if (note != null && note.isNotEmpty) 'note': note,
      }))['order']);

  Future<Order> checkout(String id, String paymentHash, {String? address}) async => Order.fromJson((await _req('POST', '/api/orders/$id/checkout',
      body: {'paymentHash': paymentHash, if (address != null && address.isNotEmpty) 'address': address}))['order']);

  Future<Order> accept(String id) async => Order.fromJson((await _req('POST', '/api/orders/$id/accept'))['order']);
  Future<Order> deliver(String id, String preimage) async =>
      Order.fromJson((await _req('POST', '/api/orders/$id/deliver', body: {'preimage': preimage}))['order']);
  Future<Order> refuse(String id) async => Order.fromJson((await _req('POST', '/api/orders/$id/refuse'))['order']);
  Future<Order> payRider(String id) async => Order.fromJson((await _req('POST', '/api/orders/$id/pay-rider'))['order']);
}
