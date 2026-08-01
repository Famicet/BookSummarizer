import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/settings_service.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  List<dynamic> _seriesList = [];
  bool _isLoading = false;
  String? _error;

  String get _backendUrl => SettingsService().backendUrl;

  @override
  void initState() {
    super.initState();
    _loadSeries();
  }

  Future<void> _loadSeries() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final result = await ApiService.getSeries(_backendUrl);
    if (!mounted) return;
    if (result.isEmpty && _seriesList.isEmpty) {
      // Could be empty list or an error — just show empty
    }
    setState(() {
      _seriesList = result;
      _isLoading = false;
    });
  }

  Future<void> _showNewSeriesDialog() async {
    final nameController = TextEditingController();
    final descController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Series'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Series Name',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Name is required' : null,
                autofocus: true,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: descController,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      final created = await ApiService.createSeries(
        _backendUrl,
        nameController.text.trim(),
      );
      if (!mounted) return;
      if (created != null) {
        _loadSeries();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Failed to create series — check backend connection'),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _showUploadFlow() async {
    if (_seriesList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Create a series first before uploading books')),
      );
      return;
    }

    // Step 1: pick series
    final selectedSeries = await showDialog<dynamic>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Select Series'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: _seriesList.length,
            itemBuilder: (_, i) => ListTile(
              title: Text(_seriesList[i]['name'] ?? ''),
              subtitle: Text('${_seriesList[i]['book_count'] ?? 0} book(s)'),
              onTap: () => Navigator.pop(ctx, _seriesList[i]),
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'))
        ],
      ),
    );
    if (selectedSeries == null || !mounted) return;

    // Step 2: pick book number
    final numController = TextEditingController();
    final numKey = GlobalKey<FormState>();
    final bookNumber = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Book # in "${selectedSeries['name']}"'),
        content: Form(
          key: numKey,
          child: TextFormField(
            controller: numController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
                labelText: 'Book Number', border: OutlineInputBorder()),
            autofocus: true,
            validator: (v) {
              final n = int.tryParse(v ?? '');
              if (n == null || n < 1) return 'Enter a positive integer';
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (numKey.currentState!.validate()) {
                Navigator.pop(ctx, int.parse(numController.text));
              }
            },
            child: const Text('Next'),
          ),
        ],
      ),
    );
    if (bookNumber == null || !mounted) return;

    // Step 3: pick EPUB file
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['epub'],
      withData: true,
    );
    if (result == null || result.files.isEmpty || !mounted) return;

    final file = result.files.first;
    if (file.bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Could not read file bytes'),
            backgroundColor: Colors.red),
      );
      return;
    }

    final uploaded = await ApiService.uploadBook(
        _backendUrl, selectedSeries['id'] as int, bookNumber, file.bytes!);
    if (!mounted) return;
    if (uploaded != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Book uploaded! Open the series to process it.'),
            backgroundColor: Colors.green),
      );
      _loadSeries();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Upload failed — check backend connection'),
            backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = MediaQuery.of(context).size.width >= 600;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Book Library'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Settings',
            onPressed: () async {
              await Navigator.pushNamed(context, '/settings');
              _loadSeries(); // refresh after settings may have changed URL
            },
          ),
        ],
      ),
      body: _isLoading && _seriesList.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _seriesList.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline,
                          size: 64, color: Colors.red),
                      const SizedBox(height: 16),
                      Text('Error: $_error', textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _loadSeries,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : _seriesList.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.library_books_outlined,
                              size: 96, color: Colors.grey.shade400),
                          const SizedBox(height: 16),
                          Text('No series yet',
                              style: Theme.of(context).textTheme.headlineSmall),
                          const SizedBox(height: 8),
                          Text(
                            'Tap + to add your first series',
                            style: TextStyle(color: Colors.grey.shade500),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadSeries,
                      child: GridView.builder(
                        padding: const EdgeInsets.all(12),
                        gridDelegate:
                            SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: isTablet ? 3 : 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 0.85,
                        ),
                        itemCount: _seriesList.length,
                        itemBuilder: (context, index) {
                          final s = _seriesList[index];
                          return _SeriesCard(
                            series: s,
                            onTap: () => Navigator.pushNamed(
                              context,
                              '/series-detail',
                              arguments: {
                                'series_id': s['id'],
                                'series_name': s['name'],
                              },
                            ).then((_) => _loadSeries()),
                          );
                        },
                      ),
                    ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showFabMenu,
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
    );
  }

  void _showFabMenu() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.library_add),
              title: const Text('New Series'),
              onTap: () {
                Navigator.pop(ctx);
                _showNewSeriesDialog();
              },
            ),
            ListTile(
              leading: const Icon(Icons.upload_file),
              title: const Text('Upload EPUB'),
              onTap: () {
                Navigator.pop(ctx);
                _showUploadFlow();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SeriesCard extends StatelessWidget {
  final dynamic series;
  final VoidCallback onTap;

  const _SeriesCard({required this.series, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final bookCount = series['book_count'] as int? ?? 0;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Center(
                  child: Icon(Icons.menu_book,
                      size: 56,
                      color: Theme.of(context).colorScheme.primary),
                ),
              ),
              Text(
                series['name'] as String? ?? '',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Chip(
                label: Text('$bookCount book${bookCount == 1 ? '' : 's'}'),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ),
    );
  }
}