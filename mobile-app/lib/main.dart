import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'features/auth/auth_service.dart';
import 'features/telemetry/telemetry_service.dart';
import 'features/telemetry/live_viewer_screen.dart';

void main() => runApp(const MyApp());

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool isDarkMode = false;
  final String serverIp = "192.168.0.100:8000";

  late final AuthService _authService;
  late final TelemetryService _telemetryService;

  @override
  void initState() {
    super.initState();
    _authService = AuthService();
    _telemetryService = TelemetryService();
  }

  void toggleTheme() {
    setState(() {
      isDarkMode = !isDarkMode;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Live Screen Stream',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: LiveViewerScreen(
        serverIp: serverIp,
        isDarkMode: isDarkMode,
        toggleTheme: toggleTheme,
        authService: _authService,
        telemetryService: _telemetryService,
      ),
    );
  }
}
