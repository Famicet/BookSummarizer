import 'package:flutter/material.dart';
import 'screens/library_screen.dart';
import 'screens/series_detail_screen.dart';
import 'screens/recap_screen.dart';
import 'screens/settings_screen.dart';
import 'services/settings_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SettingsService().load();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Book Summarizer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4A6FA5),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4A6FA5),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      themeMode: ThemeMode.system,
      home: const LibraryScreen(),
      routes: {
        '/library': (context) => const LibraryScreen(),
        '/settings': (context) => const SettingsScreen(),
      },
      onGenerateRoute: (settings) {
        if (settings.name == '/series-detail') {
          final args = settings.arguments as Map<String, dynamic>? ?? {};
          return MaterialPageRoute(
            builder: (_) => SeriesDetailScreen(
              seriesId: args['series_id'] as int? ?? 0,
              seriesName: args['series_name'] as String? ?? 'Series',
            ),
          );
        }
        if (settings.name == '/recap') {
          final args = settings.arguments as Map<String, dynamic>? ?? {};
          return MaterialPageRoute(
            builder: (_) => RecapScreen(
              seriesId: args['series_id'] as int? ?? 0,
              seriesName: args['series_name'] as String? ?? 'Series',
            ),
          );
        }
        return null;
      },
    );
  }
}
