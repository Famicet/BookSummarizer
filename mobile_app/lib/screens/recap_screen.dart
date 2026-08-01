import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import '../services/api_service.dart';
import '../services/settings_service.dart';

class RecapScreen extends StatefulWidget {
  final int seriesId;
  final String seriesName;

  const RecapScreen({
    super.key,
    required this.seriesId,
    required this.seriesName,
  });

  @override
  State<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends State<RecapScreen> {
  int _upToBookNumber = 2;
  bool _isLoading = false;
  String? _recapText;
  String? _error;

  String get _backendUrl => SettingsService().backendUrl;

  Future<void> _generateRecap() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _recapText = null;
    });

    try {
      final url = ApiService.normalizeUrl(_backendUrl);
      final response = await ApiService.getRecap(url, widget.seriesId, _upToBookNumber);
      if (!mounted) return;
      if (response != null) {
        setState(() {
          _recapText = response;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = 'Failed to generate recap. Make sure books 1–${_upToBookNumber - 1} are processed.';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _copyToClipboard() async {
    if (_recapText == null) return;
    await Clipboard.setData(ClipboardData(text: _recapText!));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('Recap copied to clipboard'),
          backgroundColor: Colors.green),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Series Catch-Up'),
        actions: [
          if (_recapText != null)
            IconButton(
              icon: const Icon(Icons.copy),
              tooltip: 'Copy to Clipboard',
              onPressed: _copyToClipboard,
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.seriesName,
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              'Get caught up before your next book',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),

            // ── Book picker ───────────────────────────────────────────────────
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("I'm about to read Book:",
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: _upToBookNumber > 2
                              ? () =>
                                  setState(() => _upToBookNumber--)
                              : null,
                        ),
                        Expanded(
                          child: Text(
                            '$_upToBookNumber',
                            textAlign: TextAlign.center,
                            style: Theme.of(context)
                                .textTheme
                                .displaySmall
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_circle_outline),
                          onPressed: () =>
                              setState(() => _upToBookNumber++),
                        ),
                      ],
                    ),
                    Text(
                      'Recap covers Books 1–${_upToBookNumber - 1}',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _isLoading ? null : _generateRecap,
                        icon: _isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white))
                            : const Icon(Icons.auto_awesome),
                        label: Text(_isLoading
                            ? 'Generating…'
                            : 'Generate Catch-Up Summary'),
                      ),
                    ),
                    if (_isLoading)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Generating your recap… this may take a minute.',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: Colors.grey),
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // ── Result ────────────────────────────────────────────────────────
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 16),
                          Text('Thinking…',
                              style: TextStyle(color: Colors.grey)),
                        ],
                      ),
                    )
                  : _error != null
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.error_outline,
                                size: 48, color: Colors.red),
                            const SizedBox(height: 12),
                            Text(_error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.red)),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: _generateRecap,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Retry'),
                            ),
                          ],
                        )
                      : _recapText != null
                          ? Card(
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 8),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.auto_awesome,
                                            size: 16),
                                        const SizedBox(width: 8),
                                        Text('Your Catch-Up',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall),
                                        const Spacer(),
                                        IconButton(
                                          icon: const Icon(Icons.copy,
                                              size: 18),
                                          onPressed: _copyToClipboard,
                                          tooltip: 'Copy',
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Divider(height: 1),
                                  Expanded(
                                    child: Markdown(
                                      data: _recapText!,
                                      padding: const EdgeInsets.all(16),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.auto_stories_outlined,
                                      size: 96,
                                      color: Colors.grey.shade400),
                                  const SizedBox(height: 16),
                                  Text(
                                    'Select a book number above\nand tap Generate',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        color: Colors.grey.shade500),
                                  ),
                                ],
                              ),
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
