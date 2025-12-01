import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStorage {
  static final SecureStorage _instance = SecureStorage._internal();
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  factory SecureStorage() {
    return _instance;
  }

  SecureStorage._internal();

  Future<String?> getGroupId() async {
    return await _storage.read(key: 'group_id');
  }

  Future<void> setGroupId(String value) async {
    await _storage.write(key: 'group_id', value: value);
  }

  Future<String?> getPublicKey() async {
    return await _storage.read(key: 'public_key');
  }

  Future<void> setPublicKey(String value) async {
    await _storage.write(key: 'public_key', value: value);
  }

  Future<String?> getPrivateKey() async {
    return await _storage.read(key: 'private_key');
  }

  Future<void> setPrivateKey(String value) async {
    await _storage.write(key: 'private_key', value: value);
  }

  Future<String?> getMnemonic() async {
    return await _storage.read(key: 'mnemonic');
  }

  Future<void> setMnemonic(String value) async {
    await _storage.write(key: 'mnemonic', value: value);
  }

  Future<void> clearAll() async {
    await _storage.deleteAll();
  }
}
