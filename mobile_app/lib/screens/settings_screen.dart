import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/settings_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _urlController;

  String? _selectedModel;
  double _temperature = SettingsService.defaultTemperature;
  double _numCtxSlider = SettingsService.defaultNumCtx.toDouble();

  bool _testingConnection = false;
  bool _saving = false;
  Future<List<dynamic>>? _modelsFuture;

  @override
  void initState() {
    super.initState();
    final settings = SettingsService();
    _urlController = TextEditingController(text: settings.backendUrl);
    _selectedModel = settings.ollamaModel;
    _temperature = settings.temperature;
    _numCtxSlider = settings.numCtx.toDouble();
    _loadModels();
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  void _loadModels() {
    setState(() {
      _modelsFuture = ApiService.getModels(_urlController.text.trim());
    });
  }

  Future<void> _testConnection() async {
    setState(() => _testingConnection = true);
    final result = await ApiService.testConnectionDetailed(_urlController.text.trim());
    if (!mounted) return;
    setState(() => _testingConnection = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.isConnected
            ? '✓ Connected to ${result.workingUrl}'
            : '✗ Failed: ${result.errorMessage}'),
        backgroundColor: result.isConnected ? Colors.green : Colors.red,
        duration: const Duration(seconds: 4),
      ),
    );
    if (result.isConnected) {
      setState(() {
        _modelsFuture = ApiService.getModels(result.workingUrl);
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    await SettingsService().save(
      backendUrl: _urlController.text.trim(),
      ollamaModel: _selectedModel ?? SettingsService.defaultOllamaModel,
      temperature: _temperature,
      numCtx: _numCtxSlider.round(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Settings saved'), backgroundColor: Colors.green),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        actions: [
          _saving
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                )
              : TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ── Backend URL ──────────────────────────────────────────────────
            Text('Backend', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            TextFormField(
              controller: _urlController,
              decoration: const InputDecoration(
                labelText: 'Backend Host URL',
                hintText: 'http://192.168.1.50:8000',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.dns),
              ),
              keyboardType: TextInputType.url,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'URL is required';
                final uri = Uri.tryParse(v.trim());
                if (uri == null || !uri.hasScheme) return 'Enter a valid URL';
                return null;
              },
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _testingConnection ? null : _testConnection,
                icon: _testingConnection
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.wifi_tethering),
                label: const Text('Test Connection'),
              ),
            ),
            const SizedBox(height: 24),

            // ── Ollama model ─────────────────────────────────────────────────
            Text('Ollama Model', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            FutureBuilder<List<dynamic>>(
              future: _modelsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const ListTile(
                    leading: CircularProgressIndicator(),
                    title: Text('Loading models…'),
                  );
                }
                if (snapshot.hasError ||
                    !snapshot.hasData ||
                    snapshot.data!.isEmpty) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Could not load models — check backend URL and that Ollama is running.',
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error),
                      ),
                      TextButton.icon(
                        onPressed: _loadModels,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  );
                }
                final models =
                    snapshot.data!.map((m) => m.toString()).toList();
                if (_selectedModel == null || !models.contains(_selectedModel)) {
                  _selectedModel = models.first;
                }
                return DropdownButtonFormField<String>(
                  initialValue: _selectedModel,
                  items: models
                      .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                      .toList(),
                  onChanged: (v) => setState(() => _selectedModel = v),
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.memory),
                  ),
                );
              },
            ),
            const SizedBox(height: 24),

            // ── Temperature ──────────────────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Temperature',
                    style: Theme.of(context).textTheme.titleMedium),
                Text(_temperature.toStringAsFixed(1)),
              ],
            ),
            Slider(
              value: _temperature,
              min: 0.0,
              max: 1.0,
              divisions: 10,
              label: _temperature.toStringAsFixed(1),
              onChanged: (v) => setState(() => _temperature = v),
            ),
            const SizedBox(height: 16),

            // ── Context length ───────────────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Context Length',
                    style: Theme.of(context).textTheme.titleMedium),
                Text(_numCtxSlider.round().toString()),
              ],
            ),
            Slider(
              value: _numCtxSlider,
              min: 512,
              max: 8192,
              divisions: 15,
              label: _numCtxSlider.round().toString(),
              onChanged: (v) => setState(() => _numCtxSlider = v),
            ),
            const SizedBox(height: 32),

            FilledButton(onPressed: _save, child: const Text('Save Settings')),
          ],
        ),
      ),
    );
  }
}
