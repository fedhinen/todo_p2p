import 'package:shared_preferences/shared_preferences.dart';

class Preferences {
  static final Preferences _instance = Preferences._internal();
  static SharedPreferences? _prefs;

  factory Preferences() {
    return _instance;
  }

  Preferences._internal();

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  bool get onboardingCompleted =>
      _prefs?.getBool('onboarding_completed') ?? false;
  Future<void> setOnboardingCompleted(bool value) async {
    await _prefs?.setBool('onboarding_completed', value);
  }

  String? get deviceId => _prefs?.getString('device_id');
  Future<void> setDeviceId(String value) async {
    await _prefs?.setString('device_id', value);
  }

  Future<void> clear() async {
    await _prefs?.clear();
  }
}
