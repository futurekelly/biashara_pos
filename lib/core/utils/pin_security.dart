import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// PIN + recovery-code hashing (SHA-256 with a per-value random salt).
/// Only hashes are stored — a lost phone never leaks the PIN.
String generateSalt() {
  final rand = Random.secure();
  final bytes = List<int>.generate(16, (_) => rand.nextInt(256));
  return base64Url.encode(bytes);
}

String hashSecret(String secret, String salt) {
  return sha256.convert(utf8.encode('$salt:$secret')).toString();
}

bool verifySecret(String secret, String salt, String hash) {
  return hashSecret(secret, salt) == hash;
}

/// An 8-digit numeric recovery code (shown once, write it down).
String generateRecoveryCode() {
  final rand = Random.secure();
  return (10000000 + rand.nextInt(90000000)).toString();
}
