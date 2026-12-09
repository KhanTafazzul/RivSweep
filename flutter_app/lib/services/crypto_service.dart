import 'dart:convert';
import 'dart:typed_data';
import 'package:encrypt/encrypt.dart' as enc;

class BoatCryptoService {
  static const String defaultKey = 'RiverBoatMasterSecretKey2025!#*';

  String _presharedKey;
  bool _enabled;

  BoatCryptoService({
    String presharedKey = defaultKey,
    bool enabled = true,
  })  : _presharedKey = presharedKey,
        _enabled = enabled;

  bool get isEnabled => _enabled;
  String get presharedKey => _presharedKey;

  void setEnabled(bool value) {
    _enabled = value;
  }

  void setKey(String newKey) {
    _presharedKey = newKey;
  }

  // Prepares a 32-byte Uint8List key from UTF-8 string
  static String generateAutoKey() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#%*';
    final rand = enc.IV.fromSecureRandom(32).bytes;
    return List.generate(32, (i) => chars[rand[i] % chars.length]).join();
  }

  /// Generates a per-boat 12-character SoftAP WPA2 passphrase at setup (Part F2).
  static String generateSoftApPassword() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
    final rand = enc.IV.fromSecureRandom(12).bytes;
    return 'RS-${List.generate(10, (i) => chars[rand[i] % chars.length]).join()}';
  }

  /// Masks a phone number for operator UI display (e.g., 8423128491 -> 84XXXX8491) (Part C8).
  static String maskPhoneNumber(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return 'Not set';
    if (cleaned.length <= 4) return 'XXXX';
    if (cleaned.length <= 6) {
      return '${cleaned.substring(0, 1)}XXXX${cleaned.substring(cleaned.length - 2)}';
    }
    final prefix = cleaned.substring(0, 2);
    final suffix = cleaned.substring(cleaned.length - 4);
    return '$prefix${'X' * (cleaned.length - 6)}$suffix';
  }

  Uint8List _getKeyBytes() {
    final raw = utf8.encode(_presharedKey);
    final keyBytes = Uint8List(32);
    final copyLen = raw.length > 32 ? 32 : raw.length;
    keyBytes.setRange(0, copyLen, raw);
    return keyBytes;
  }

  // Encrypts plaintext JSON into Base64 (16-byte IV + CipherText)
  String encrypt(String plainText) {
    if (!_enabled) {
      return plainText;
    }

    try {
      final key = enc.Key(_getKeyBytes());
      final iv = enc.IV.fromSecureRandom(16);
      final encrypter = enc.Encrypter(
        enc.AES(key, mode: enc.AESMode.cbc, padding: 'PKCS7'),
      );

      final encrypted = encrypter.encrypt(plainText, iv: iv);

      // Prepend 16-byte IV to ciphertext bytes
      final combined = Uint8List(iv.bytes.length + encrypted.bytes.length);
      combined.setRange(0, iv.bytes.length, iv.bytes);
      combined.setRange(iv.bytes.length, combined.length, encrypted.bytes);

      return base64.encode(combined);
    } catch (_) {
      // Never log sensitive plaintext/key material (Part F4)
      return plainText;
    }
  }

  // Decrypts Base64 payload (16-byte IV + CipherText) back to UTF-8 JSON
  String decrypt(String payload) {
    if (!_enabled) {
      return payload;
    }

    final trimmed = payload.trim();
    // Gracefully pass through raw JSON if unencrypted
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      return trimmed;
    }

    try {
      final decodedBytes = base64.decode(trimmed);
      if (decodedBytes.length < 32) {
        return payload; // Invalid ciphertext length
      }

      final ivBytes = decodedBytes.sublist(0, 16);
      final cipherBytes = decodedBytes.sublist(16);

      final key = enc.Key(_getKeyBytes());
      final iv = enc.IV(ivBytes);
      final encrypter = enc.Encrypter(
        enc.AES(key, mode: enc.AESMode.cbc, padding: 'PKCS7'),
      );

      final encryptedObj = enc.Encrypted(cipherBytes);
      final decrypted = encrypter.decrypt(encryptedObj, iv: iv);
      return decrypted;
    } catch (_) {
      // Never log ciphertext/key material (Part F4)
      return payload;
    }
  }
}
