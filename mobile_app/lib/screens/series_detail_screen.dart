import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/settings_service.dart';

class SeriesDetailScreen extends StatefulWidget {
  final int seriesId;
  final String seriesName;

  const SeriesDetailScreen({
    super.key,
    required this.seriesId,
    required this.seriesName,
  });

  @override
  State<SeriesDetailScreen> createState() => _SeriesDetailScreenState();
}

class _SeriesDetailScreenState extends State<SeriesDetailScreen> {
  List<dynamic> _books = [];
  bool _loading = true;
  String? _error;
  Timer? _pollTimer;

  String get _backendUrl => SettingsService().backendUrl;

  @override
  void initState() {
    super.initState();
    _loadBooks();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadBooks() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final books = await ApiService.getSeriesBooks(_backendUrl, widget.seriesId);
    if (!mounted) return;
    setState(() {
      _books = books..sort((a, b) =>
          (a['book_number'] as int).compareTo(b['book_number'] as int));
      _loading = false;
    });
    _schedulePollingIfNeeded();
  }

  void _schedulePollingIfNeeded() {
    _pollTimer?.cancel();
    final hasProcessing = _books.any((b) => b['status'] == 'processing');
    if (hasProcessing) {
      _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
        await _refreshProcessingBooks();
      });
    }
  }

  Future<void> _refreshProcessingBooks() async {
    final processingIds = _books
        .where((b) => b['status'] == 'processing')
        .map((b) => b['id'] as int)
        .toList();
    if (processingIds.isEmpty) {
      _pollTimer?.cancel();
      return;
    }

    bool changed = false;
    final updated = [..._books];

    for (final id in processingIds) {
      final fresh = await ApiService.getBookDetails(_backendUrl, id);
      if (fresh == null) continue;
      final idx = updated.indexWhere((b) => b['id'] == id);
      if (idx != -1 && fresh['status'] != 'processing') {
        updated[idx] = fresh;
        changed = true;
      }
    }

    if (changed && mounted) {
      setState(() {
        _books = updated
          ..sort((a, b) =>
              (a['book_number'] as int).compareTo(b['book_number'] as int));
      });
      _schedulePollingIfNeeded();
    }
  }

  Future<void> _processBook(dynamic book) async {
    final id = book['id'] as int;
    final ok = await ApiService.processBook(_backendUrl, id);
    if (!mounted) return;
    if (ok) {
      setState(() {
        final idx = _books.indexWhere((b) => b['id'] == id);
        if (idx != -1) _books[idx] = {..._books[idx], 'status': 'processing'};
      });
      _schedulePollingIfNeeded();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Failed to start processing'),
            backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _showUploadDialog() async {
    final numController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final bookNumber = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Upload Book'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: numController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
                labelText: 'Book Number', border: OutlineInputBorder()),
            autofocus: true,
            validator: (v) {
              final n = int.tryParse(v ?? '');
              return (n == null || n < 1) ? 'Enter a positive integer' : null;
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, int.parse(numController.text));
              }
            },
            child: const Text('Pick File'),
          ),
        ],
      ),
    );
    if (bookNumber == null || !mounted) return;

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
        _backendUrl, widget.seriesId, bookNumber, file.bytes!);
    if (!mounted) return;
    if (uploaded != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Book uploaded! Tap ▶ to start processing.'),
            backgroundColor: Colors.green),
      );
      _loadBooks();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Upload failed — check backend connection'),
            backgroundColor: Colors.red),
      );
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'pending':
        return Colors.grey;
      case 'processing':
        return Colors.orange;
      case 'ready':
        return Colors.green;
      case 'error':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.seriesName),
        actions: [
          if (_books.isNotEmpty)
            TextButton.icon(
              onPressed: () => Navigator.pushNamed(
                context,
                '/recap',
                arguments: {
                  'series_id': widget.seriesId,
                  'series_name': widget.seriesName,
                },
              ),
              icon: const Icon(Icons.summarize),
              label: const Text('Recap'),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showUploadDialog,
        icon: const Icon(Icons.upload_file),
        label: const Text('Upload Book'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline,
                          size: 64, color: Colors.red),
                      const SizedBox(height: 16),
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _loadBooks,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : _books.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.book_outlined,
                              size: 96, color: Colors.grey.shade400),
                          const SizedBox(height: 16),
                          Text('No books yet',
                              style: TextStyle(color: Colors.grey.shade500)),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _showUploadDialog,
                            icon: const Icon(Icons.upload_file),
                            label: const Text('Upload EPUB'),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadBooks,
                      child: ListView.builder(
                        padding: const EdgeInsets.only(bottom: 80),
                        itemCount: _books.length,
                        itemBuilder: (context, index) {
                          final book = _books[index];
                          final status = book['status'] as String? ?? 'pending';
                          final color = _statusColor(status);
                          return _BookTile(
                            book: book,
                            statusColor: color,
                            onProcess: () => _processBook(book),
                            onLoadDetails: () async {
                              final details = await ApiService.getBookDetails(
                                  _backendUrl, book['id'] as int);
                              if (details != null && mounted) {
                                setState(() {
                                  final idx = _books
                                      .indexWhere((b) => b['id'] == book['id']);
                                  if (idx != -1) _books[idx] = details;
                                });
                              }
                            },
                          );
                        },
                      ),
                    ),
    );
  }
}

class _BookTile extends StatelessWidget {
  final dynamic book;
  final Color statusColor;
  final VoidCallback onProcess;
  final VoidCallback onLoadDetails;

  const _BookTile({
    required this.book,
    required this.statusColor,
    required this.onProcess,
    required this.onLoadDetails,
  });

  @override
  Widget build(BuildContext context) {
    final status = book['status'] as String? ?? 'pending';
    final chapters = book['chapters'] as List<dynamic>?;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ExpansionTile(
        onExpansionChanged: (expanded) {
          if (expanded && chapters == null) onLoadDetails();
        },
        leading: CircleAvatar(
          backgroundColor: statusColor.withValues(alpha: 0.2),
          child: Text(
            '${book['book_number']}',
            style: TextStyle(color: statusColor, fontWeight: FontWeight.bold),
          ),
        ),
        title: Text(book['title'] as String? ?? 'Book ${book['book_number']}'),
        subtitle: Chip(
          label: Text(status.toUpperCase()),
          backgroundColor: statusColor.withValues(alpha: 0.15),
          labelStyle: TextStyle(color: statusColor, fontSize: 11),
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
        ),
        trailing: (status == 'pending' || status == 'error')
            ? IconButton(
                icon: const Icon(Icons.play_arrow),
                tooltip: 'Process Book',
                onPressed: onProcess,
              )
            : status == 'processing'
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (status == 'error' && book['error_message'] != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error, color: Colors.red, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(book['error_message'] as String,
                                style:
                                    const TextStyle(color: Colors.red))),
                      ],
                    ),
                  ),
                ],
                if (book['synopsis'] != null) ...[
                  const SizedBox(height: 8),
                  Text('Synopsis',
                      style: Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  _ExpandableText(text: book['synopsis'] as String),
                ],
                if (chapters != null && chapters.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Chapters (${chapters.length})',
                      style: Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  ...chapters.map(
                    (ch) => Card(
                      elevation: 0,
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      margin: const EdgeInsets.only(top: 6),
                      child: ExpansionTile(
                        title: Text(ch['title'] as String? ??
                            'Chapter ${ch['chapter_number']}'),
                        children: [
                          if (ch['summary'] != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                              child: Text(ch['summary'] as String),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (chapters == null && status == 'ready') ...[
                  const SizedBox(height: 8),
                  const Center(child: CircularProgressIndicator()),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpandableText extends StatefulWidget {
  final String text;

  const _ExpandableText({required this.text});

  @override
  State<_ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<_ExpandableText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.text,
          maxLines: _expanded ? null : 4,
          overflow:
              _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
        ),
        TextButton(
          style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 32)),
          onPressed: () => setState(() => _expanded = !_expanded),
          child: Text(_expanded ? 'Show less' : 'Show more'),
        ),
      ],
    );
  }
}