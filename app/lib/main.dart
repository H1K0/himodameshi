import 'package:flutter/material.dart';
import 'data/ble_data_manager.dart';
import 'presentation/startup_screen.dart';
import 'presentation/collection_screen.dart';
import 'presentation/hub_screen.dart';
import 'presentation/app_settings_screen.dart';
import 'presentation/bottom_nav_bar.dart';
import 'data/database_helper.dart';
import 'data/auth_store.dart';
import 'data/sync/himo_client.dart';
import 'data/sync/sync_engine.dart';
import 'dart:io';

/// HTTP-оверрайд для разработки: доверяет самоподписанному сертификату
/// dev-сервера api.z.ai (только этому хосту).
class _DevHttpOverrides extends HttpOverrides {
  /// Создаёт HttpClient с оверрайдом проверки сертификата.
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (cert, host, port) {
        return host == 'api.z.ai'; // доверяем только Zhipu
      };
  }
}

/// Точка входа: до runApp инициализирует БД (мок-данные при первом
/// запуске), источник данных, Hub-клиент (PackageInfo → X-App-Version,
/// API-клиенты himo_api — ADR-025), сеанс из secure storage и фоновую
/// синхронизацию, если уже залогинен (sync.md §7; fire-and-forget —
/// runApp не ждёт сети, ошибки ловятся внутри SyncEngine).
void main() async {
  WidgetsFlutterBinding.ensureInitialized(); // ← обеспечиваем работу асинхронных операций
  HttpOverrides.global = _DevHttpOverrides();
  final dbHelper = DatabaseHelper();
  await dbHelper.importMockDataIfEmpty();
  await BleDataManager().switchTo(DataSourceType.mock);

  await HimoClient().init();
  await AuthStore().load();
  HimoSync().run();

  runApp(const MyApp());
}

/// Корневой виджет: тёмная тема приложения — оранжевый акцент EF9F27
/// на почти чёрном фоне 0xFF0A0A0A.
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  /// Собирает MaterialApp с тёмной M3-темой; домашний экран — [MainScreen].
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Himo',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0A0A0A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFEF9F27),
          surface: Color(0xFF0A0A0A),
        ),
        useMaterial3: true,
      ),
      home: const MainScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

/// Каркас приложения с нижней навигацией из четырёх вкладок.
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  /// Создаёт состояние экрана.
  @override
  State<MainScreen> createState() => _MainScreenState();
}

/// Состояние [MainScreen]: список экранов вкладок и выбранный индекс.
class _MainScreenState extends State<MainScreen> {
  /// Индекс активной вкладки нижней навигации (0 — Главная).
  int _selectedIndex = 0;

  /// Экраны вкладок; создаются один раз в initState.
  late final List<Widget> _mainScreens;

  /// Создаёт экраны вкладок; «Главная» получает колбэк перехода в коллекцию.
  @override
  void initState() {
    super.initState();
    _mainScreens = [
      StartupScreen(
        onNavigateToCollection: () {
          setState(() {
            _selectedIndex = 1;
          });
        },
      ),
      const CollectionScreen(),
      const HubScreen(),
      const AppSettingsScreen(),
    ];
  }

  /// Тело — экран активной вкладки, снизу — [BottomNavBar].
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _mainScreens[_selectedIndex],
      bottomNavigationBar: BottomNavBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
      ),
    );
  }
}
