import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WifiCredentials {
  const WifiCredentials({required this.ssid, required this.password});

  final String ssid;
  final String password;

  bool get isComplete => ssid.trim().isNotEmpty && password.isNotEmpty;
}

class WifiCredentialsStore {
  WifiCredentialsStore({
    FlutterSecureStorage? secureStorage,
  }) : _secure = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
            );

  static const _ssidKey = 'wifi_ssid';
  static const _passwordKey = 'wifi_password';
  static const _configuredKey = 'wifi_configured';
  static const _gatewayKey = 'device_gateway_host';

  final FlutterSecureStorage _secure;

  Future<bool> get hasConfigured async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_configuredKey) ?? false;
  }

  Future<WifiCredentials?> load() async {
    final ssid = await _secure.read(key: _ssidKey);
    final password = await _secure.read(key: _passwordKey);
    if (ssid == null || password == null) return null;
    return WifiCredentials(ssid: ssid, password: password);
  }

  Future<void> save(WifiCredentials credentials) async {
    await _secure.write(key: _ssidKey, value: credentials.ssid.trim());
    await _secure.write(key: _passwordKey, value: credentials.password);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_configuredKey, true);
  }

  Future<String?> loadGatewayHost() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_gatewayKey);
  }

  Future<void> saveGatewayHost(String host) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_gatewayKey, host.trim());
  }

  Future<void> clear() async {
    await _secure.delete(key: _ssidKey);
    await _secure.delete(key: _passwordKey);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_configuredKey, false);
  }
}
