import 'package:flutter/material.dart';
import 'package:todo_p2p/database/app_database.dart';
import 'package:todo_p2p/pages/todo_list_page.dart';
import 'package:todo_p2p/pages/onboarding.dart';
import 'package:todo_p2p/services/device_discovery_service.dart';
import 'package:todo_p2p/services/sync_service.dart';
import 'package:todo_p2p/services/todo_service.dart';
import 'package:todo_p2p/services/background_sync_service.dart';
import 'package:todo_p2p/utils/preferences.dart';

late AppDatabase database;
late TodoService todoService;
late SyncService syncService;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Preferences.init();

  database = await $FloorAppDatabase.databaseBuilder('app_database.db').build();

  todoService = TodoService(database, Preferences());

  final discoveryService = DeviceDiscoveryService();
  syncService = SyncService(database, discoveryService, Preferences());

  discoveryService.onSyncRequest = syncService.handleSyncRequest;

  await BackgroundSyncService.initialize();

  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    final preferences = Preferences();
    final onboardingCompleted = preferences.onboardingCompleted;

    return MaterialApp(
      title: 'Todo P2P',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: onboardingCompleted
          ? TodoListPage(todoService: todoService)
          : const OnboardingPage(),
      routes: {
        '/todo-list': (context) => TodoListPage(todoService: todoService),
        '/onboarding': (context) => const OnboardingPage(),
      },
    );
  }
}
