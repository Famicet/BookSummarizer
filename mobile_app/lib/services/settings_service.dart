import 'package:shared_preferences/shared_preferences.dart';

class SettingsService {
  static const String _backendUrlKey = 'backend_url';
  static const String _ollamaModelKey = 'ollama_model';
  static const String _temperatureKey = 'temperature';
  static const String _numCtxKey = 'num_ctx';

  static const String defaultBackendUrl = 'http://192.168.1.50:8000';
  static const String defaultOllamaModel = 'llama3.1:8b';
  static const double defaultTemperature = 0.7;
  static const int defaultNumCtx = 4096;

  String _backendUrl = defaultBackendUrl;
  String _ollamaModel = defaultOllamaModel;
  double _temperature = defaultTemperature;
  int _numCtx = defaultNumCtx;

  String get backendUrl => _backendUrl;
  String get ollamaModel => _ollamaModel;
  double get temperature => _temperature;
  int get numCtx => _numCtx;

  static final SettingsService _instance = SettingsService._internal();
  factory SettingsService() => _instance;
  SettingsService._internal();

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _backendUrl = prefs.getString(_backendUrlKey) ?? defaultBackendUrl;
    _ollamaModel = prefs.getString(_ollamaModelKey) ?? defaultOllamaModel;
    _temperature = prefs.getDouble(_temperatureKey) ?? defaultTemperature;
    _numCtx = prefs.getInt(_numCtxKey) ?? defaultNumCtx;
  }

  Future<void> save({
    required String backendUrl,
    required String ollamaModel,
    required double temperature,
    required int numCtx,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    _backendUrl = backendUrl;
    _ollamaModel = ollamaModel;
    _temperature = temperature;
    _numCtx = numCtx;
    await prefs.setString(_backendUrlKey, backendUrl);
    await prefs.setString(_ollamaModelKey, ollamaModel);
    await prefs.setDouble(_temperatureKey, temperature);
    await prefs.setInt(_numCtxKey, numCtx);
  }
}
