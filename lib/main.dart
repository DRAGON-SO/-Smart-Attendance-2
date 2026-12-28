import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/app_strings.dart';
import 'core/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/records_screen.dart';
import 'screens/scan_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/students_screen.dart';
import 'services/update_service.dart';
import 'state/app_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final provider = AppProvider();
  try {
    await provider.init();
  } catch (_) {
    // Never block app launch on a data/init failure; screens show
    // empty states and the user can retry from inside.
  }

  runApp(
    ChangeNotifierProvider.value(
      value: provider,
      child: const SmartAttendanceApp(),
    ),
  );
}

class SmartAttendanceApp extends StatelessWidget {
  const SmartAttendanceApp({super.key});

  static final _lightTheme = AppTheme.light();
  static final _darkTheme = AppTheme.dark();

  @override
  Widget build(BuildContext context) {
    // Rebuild MaterialApp only when language/theme actually change,
    // not on every attendance notifyListeners().
    final (languageCode, themeMode) =
        context.select<AppProvider, (String, ThemeMode)>(
      (p) => (p.languageCode, p.themeMode),
    );
    final locale = Locale(languageCode);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: languageCode == 'ar' ? 'حضور ذكي' : 'Smart Attendance',
      theme: _lightTheme,
      darkTheme: _darkTheme,
      themeMode: themeMode,
      locale: locale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const MainNavigationShell(),
    );
  }
}

class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) UpdateService.checkAndPrompt(context);
    });
  }
  int _scanTabInitialMode = 0; // 0 = live camera, 1 = video scan

  void _openScan({int mode = 0}) {
    setState(() {
      _scanTabInitialMode = mode;
      _selectedIndex = 1;
    });
  }

  void _openTab(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    final pages = [
      HomeScreen(
        onStartCamera: () => _openScan(mode: 0),
        onStartVideo: () => _openScan(mode: 1),
        onOpenStudents: () => _openTab(2),
        onOpenRecords: () => _openTab(3),
        onOpenSettings: _openSettings,
      ),
      ScanScreen(
        key: ValueKey('scan_$_scanTabInitialMode'),
        initialMode: _scanTabInitialMode,
        isVisible: _selectedIndex == 1,
      ),
      StudentsScreen(onOpenSettings: _openSettings),
      RecordsScreen(onOpenSettings: _openSettings),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: pages,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outline,
              width: 0.8,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home_rounded),
              label: s.navHome,
            ),
            NavigationDestination(
              icon: const Icon(Icons.face_retouching_natural_outlined),
              selectedIcon: const Icon(Icons.face_retouching_natural),
              label: s.navScan,
            ),
            NavigationDestination(
              icon: const Icon(Icons.groups_outlined),
              selectedIcon: const Icon(Icons.groups_rounded),
              label: s.navStudents,
            ),
            NavigationDestination(
              icon: const Icon(Icons.assignment_outlined),
              selectedIcon: const Icon(Icons.assignment_rounded),
              label: s.navRecords,
            ),
          ],
        ),
      ),
    );
  }
}
