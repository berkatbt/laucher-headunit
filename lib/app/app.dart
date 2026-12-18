import 'package:flutter/material.dart';

import '../features/dashboard/screens/dashboard_screen.dart';
import '../theme/app_theme.dart';
import 'app_config.dart';

class RetroHuApp extends StatelessWidget {
  const RetroHuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: buildRetroHuTheme(),
      home: const DashboardScreen(),
    );
  }
}
