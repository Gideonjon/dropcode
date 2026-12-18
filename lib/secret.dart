import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The buyer's delivery code: 32 random bytes created on this phone.
/// Only its SHA-256 fingerprint goes to the server and the vendor's Fiber node.
/// The code itself stays here until the buyer shows it to the rider.
class DeliverySecret {
  final String preimage; // 0x + 64 hex
  final String hash; // 0x + 64 hex, sha256(preimage bytes)
  DeliverySecret(this.preimage, this.hash);

  static DeliverySecret generate() {
    final r = Random.secure();
    final bytes = List<int>.generate(32, (_) => r.nextInt(256));
    final pre = '0x${bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
    final h = '0x${sha256.convert(bytes).toString()}';
    return DeliverySecret(pre, h);
  }

  /// What the QR code holds: the order and the code, so the rider app knows where to send it.
  String qrPayload(String orderId) => 'dropcode:$orderId:$preimage';

  /// The same code split into short groups, for typing when a camera can't scan.
  String get grouped {
    final h = preimage.substring(2).toUpperCase();
    final parts = <String>[];
    for (var i = 0; i < h.length; i += 4) {
      parts.add(h.substring(i, i + 4));
    }
    return parts.join(' ');
  }

  static Future<void> save(String orderId, DeliverySecret s) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('secret:$orderId', jsonEncode({'p': s.preimage, 'h': s.hash}));
  }

  static Future<DeliverySecret?> load(String orderId) async {
    final p = await SharedPreferences.getInstance();
    final v = p.getString('secret:$orderId');
    if (v == null) return null;
    final j = jsonDecode(v);
    return DeliverySecret(j['p'], j['h']);
  }
}

/// What the rider scanned or typed.
class ScannedCode {
  final String? orderId;
  final String preimage;
  ScannedCode(this.orderId, this.preimage);
}

/// Parses what the rider scanned or typed. Returns null if it isn't a DropCode.
ScannedCode? parseScanned(String raw) {
  final v = raw.trim();
  final m = RegExp(r'^dropcode:([^:]+):(0x[0-9a-fA-F]{64})$').firstMatch(v);
  if (m != null) return ScannedCode(m.group(1), m.group(2)!.toLowerCase());
  final hex = v.replaceAll(RegExp(r'[\s-]'), '').replaceFirst(RegExp(r'^0x', caseSensitive: false), '');
  if (RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hex)) return ScannedCode(null, '0x${hex.toLowerCase()}');
  return null;
}
