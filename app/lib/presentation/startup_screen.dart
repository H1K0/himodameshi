import 'package:flutter/material.dart';
import 'testing_screen.dart';
import 'device_settings_screen.dart';
import 'cable_passport_screen.dart';
import '/data/ble_data_manager.dart';
import '/data/ble_provider.dart';
import '/data/ble_real_data_source.dart';
import 'ble_menu.dart';

/// Главный экран: статистика коллекции, запуск теста, быстрые карточки,
/// последние проверки и меню BLE.
class StartupScreen extends StatefulWidget {
  /// Переход на вкладку «Коллекция» (через MainScreen).
  final VoidCallback? onNavigateToCollection;

  const StartupScreen({super.key, this.onNavigateToCollection});

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

/// Состояние главного экрана + внутренняя навигация (main / testing /
/// device / cable_passport) без смены вкладки.
class _StartupScreenState extends State<StartupScreen> {
  /// Текущий внутренний вид экрана.
  String _currentView = 'main';

  /// id кабеля, открытого в паспорте.
  String? _selectedCableId;

  /// Последние проверки для списка.
  List<Map<String, dynamic>> _recentCables = [];

  /// Идёт загрузка данных.
  bool _isLoading = true;

  /// Показано ли всплывающее меню BLE.
  bool _isBleMenuVisible = false;

  /// Менеджер источников (singleton).
  final BleDataManager _dataManager = BleDataManager();

  /// Статус BLE для бейджа в шапке.
  ConnectionStatus _bleStatus = ConnectionStatus.disconnected;

  /// Счётчики коллекции: всего и по категориям Health Score.
  int _totalCables = 0;
  int _excellentCount = 0;
  int _okCount = 0;
  int _failCount = 0;

  /// Подпись времени последней проверки.
  String? _lastTestTime;

  /// Работает ли источник в mock-режиме.
  bool _isMockMode = true;

  /// Подписывается на смену источника, грузит данные и стартует фоновое
  /// автоподключение BLE.
  @override
  void initState() {
    super.initState();
    _updateConnectionStatus();

    _dataManager.typeStream.listen((_) {
      if (mounted) {
        _updateConnectionStatus();
        _loadData(); // перезагружаем при смене источника
      }
    });

    _loadData();
    _autoConnect();
  }

  /// Загружает статистику коллекции и последние 6 проверок
  /// (через менеджер, т.е. из БД).
  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final stats = await _dataManager.getCollectionStatistics();
      final recentTests = await _dataManager.getRecentTests(limit: 6);

      setState(() {
        _totalCables = stats['total'] ?? 0;
        _excellentCount = stats['excellent'] ?? 0;
        _okCount = stats['ok'] ?? 0;
        _failCount = stats['fail'] ?? 0;
        _recentCables = recentTests;
        _lastTestTime = _getLastTestTimeFromList(recentTests);
      });
    } catch (e) {
      debugPrint('Error loading data: $e');
      setState(() {
        _recentCables = [];
        _totalCables = 0;
        _excellentCount = 0;
        _okCount = 0;
        _failCount = 0;
        _lastTestTime = 'нет данных';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  /// Подпись последнего теста: «N мин назад», «N ч назад», «N дн назад»
  /// или дата.
  String _getLastTestTimeFromList(List<Map<String, dynamic>> tests) {
    if (tests.isEmpty) return 'нет данных';

    int latestTs = 0;
    for (final test in tests) {
      final ts = test['ts'] ?? 0;
      if (ts > latestTs) latestTs = ts;
    }

    if (latestTs == 0) return 'нет данных';

    final dateTime = DateTime.fromMillisecondsSinceEpoch(latestTs * 1000);
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inMinutes < 60) {
      return '${difference.inMinutes} мин назад';
    } else if (difference.inHours < 24) {
      return '${difference.inHours} ч назад';
    } else if (difference.inDays < 7) {
      return '${difference.inDays} дн назад';
    } else {
      return '${dateTime.day}.${dateTime.month}.${dateTime.year}';
    }
  }

  /// Обновляет статус BLE и режим источника для UI: данные всегда идут
  /// через BleRealDataSource (моки лежат в БД), поэтому статус берём
  /// у его BleProvider, а mock-режим — по типу менеджера.
  void _updateConnectionStatus() {
    final dataSource = _dataManager.currentDataSource;
    if (dataSource != null) {
      setState(() {
        if (dataSource is BleRealDataSource) {
          _bleStatus = dataSource.bleProvider.connectionStatus;
        }

        _isMockMode = _dataManager.isMockMode;
      });
    }
  }

  /// Фоновое автоподключение к прибору при открытии экрана.
  void _autoConnect() async {
    final dataSource = _dataManager.currentDataSource;
    if (dataSource is BleRealDataSource) {
      await dataSource.bleProvider.connect();
      if (mounted) {
        _updateConnectionStatus();
      }
    }
  }

  /// Текст статуса BLE.
  String _getStatusText() {
    switch (_bleStatus) {
      case ConnectionStatus.connected:
        return 'Подключено';
      case ConnectionStatus.disconnected:
        return 'Не подключено';
      case ConnectionStatus.connecting:
        return 'Подключение...';
      case ConnectionStatus.error:
        return 'Ошибка подключения';
    }
  }

  /// Цвет точки статуса BLE.
  Color _getBleDotColor() {
    switch (_bleStatus) {
      case ConnectionStatus.connected:
        return const Color(0xFF97C459);
      case ConnectionStatus.disconnected:
        return const Color(0xFFE24B4A);
      case ConnectionStatus.connecting:
        return const Color(0xFFEF9F27);
      case ConnectionStatus.error:
        return const Color(0xFF860E0D);
    }
  }

  /// Открывает экран нового теста.
  void _showTesting() {
    setState(() {
      _currentView = 'testing';
    });
  }

  /// Открывает экран устройства.
  void _showDevice() {
    setState(() {
      _currentView = 'device';
    });
  }

  /// Открывает паспорт выбранного кабеля.
  void _showCablePassport(String cableId) {
    // <-- принимает int
    setState(() {
      _selectedCableId = cableId; // сохраняем id
      _currentView = 'cable_passport';
    });
  }

  /// Возврат на главный вид (после onBack дочерних экранов).
  void _showMain() {
    setState(() {
      _currentView = 'main';
      _selectedCableId = null;
    });
  }

  /// Показ/скрытие меню BLE.
  void _toggleBleMenu() {
    setState(() {
      _isBleMenuVisible = !_isBleMenuVisible;
    });
  }

  /// Закрытие меню BLE.
  void _closeBleMenu() {
    setState(() {
      _isBleMenuVisible = false;
    });
  }

  /// Маршрутизация внутренних экранов + оверлей меню BLE.
  @override
  Widget build(BuildContext context) {
    if (_currentView == 'testing') {
      return TestingScreen(onBack: _showMain, preselectedCableType: null);
    }
    if (_currentView == 'device') {
      return DeviceSettingsScreen(onBack: _showMain);
    }
    if (_currentView == 'cable_passport' && _selectedCableId != null) {
      return CablePassportScreen(
        cableId: _selectedCableId!, // <-- передаем id
        onBack: _showMain,
      );
    }
    return Stack(
      children: [
        _buildMainContent(),
        if (_isBleMenuVisible)
          Positioned.fill(
            child: GestureDetector(
              onTap: _closeBleMenu,
              child: Container(color: Colors.transparent),
            ),
          ),
        if (_isBleMenuVisible)
          Positioned(
            top: 70,
            right: 20,
            child: BleMenu(
              onClose: _closeBleMenu,
              onNavigateToDevice: _showDevice,
            ),
          ),
      ],
    );
  }

  /// Главный вид: шапка, карточка статистики, кнопка теста, быстрые
  /// карточки, последние проверки.
  Widget _buildMainContent() {
    return SingleChildScrollView(
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top,
        bottom: 20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
            child: Row(
              children: [
                const Text(
                  '紐',
                  style: TextStyle(
                    fontSize: 34,
                    color: Color(0xFFEF9F27),
                    fontWeight: FontWeight.w400,
                    height: 1,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Himo',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFFFAFAFA),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'проверка кабеля',
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.grey[600],
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                _buildBleButton(),
              ],
            ),
          ),

          // Статистика коллекции
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 12),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF111111),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF1F1F1F)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'КОЛЛЕКЦИЯ',
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.grey[600],
                                letterSpacing: 1.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            RichText(
                              text: TextSpan(
                                children: [
                                  TextSpan(
                                    text: '$_totalCables ',
                                    style: const TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xFFFAFAFA),
                                    ),
                                  ),
                                  TextSpan(
                                    text: _getCableWord(_totalCables),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'ПОСЛЕДНЯЯ',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.grey[600],
                              letterSpacing: 1.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _lastTestTime ?? 'нет данных',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[400],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: _excellentCount,
                        child: Container(
                          height: 4,
                          color: const Color(0xFF639922),
                        ),
                      ),
                      Expanded(
                        flex: _okCount,
                        child: Container(
                          height: 4,
                          color: const Color(0xFFEF9F27),
                        ),
                      ),
                      Expanded(
                        flex: _failCount,
                        child: Container(
                          height: 4,
                          color: const Color(0xFFE24B4A),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _buildStatusDot(
                        const Color(0xFF97C459),
                        '$_excellentCount в норме',
                      ),
                      const SizedBox(width: 16),
                      _buildStatusDot(
                        const Color(0xFFEF9F27),
                        '$_okCount ${_getStatusWord(_okCount, "отклонение", "отклонения", "отклонений")}',
                      ),
                      const SizedBox(width: 16),
                      _buildStatusDot(
                        const Color(0xFFE24B4A),
                        '$_failCount критично',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Кнопка "Запустить тестирование"
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
            child: ElevatedButton(
              onPressed: _showTesting,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF9F27),
                foregroundColor: const Color(0xFF2A1A00),
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.play_arrow, size: 18),
                  SizedBox(width: 10),
                  Text(
                    'Запустить тестирование',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                  SizedBox(width: 8),
                  Icon(Icons.arrow_forward, size: 16),
                ],
              ),
            ),
          ),

          // Карточки Коллекция и Устройство
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                Expanded(
                  child: _buildQuickCard(
                    icon: Icons.view_list_outlined,
                    title: 'Коллекция',
                    subtitle: 'Все кабели',
                    onTap: () {
                      widget.onNavigateToCollection?.call();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildQuickCard(
                    icon: Icons.devices_outlined,
                    title: 'Устройство',
                    subtitle: _isMockMode
                        ? 'HM-2A4F · MOCK-режим'
                        : 'HM-2A4F · ${_getStatusText().toLowerCase()}',
                    onTap: _showDevice,
                  ),
                ),
              ],
            ),
          ),

          // Последние проверки
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 80),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ПОСЛЕДНИЕ ПРОВЕРКИ',
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.grey[600],
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 10),
                if (_isLoading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: CircularProgressIndicator(
                        color: Color(0xFFEF9F27),
                      ),
                    ),
                  )
                else if (_recentCables.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.inbox_outlined,
                            size: 40,
                            color: Color(0xFF666666),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Нет проверенных кабелей',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ..._recentCables.map(
                    (cable) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _buildHistoryItem(cable),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Строка «последней проверки» (прототип dashboard: полоска цвета метки
  /// кабеля, имя + тег типа, подпись с метрикой и временем, Health Score справа).
  Widget _buildHistoryItem(Map<String, dynamic> cable) {
    final cableId = cable['cable_id'];
    final type = (cable['cable'] ?? 'unknown').toString();
    final cmrr = cable['cmrr_db']?.toString() ?? '';
    final score = _calculateHealthScore(cable);
    final scoreColor = _scoreColor(score);

    // Полоска в строке — цветовая метка кабеля (cables.color), как в
    // прототипе dashboard; Health Score красит только число справа.
    final stripColor = _hexColor((cable['color'] ?? '').toString());

    final subtitle = cmrr.isNotEmpty && cmrr != '--'
        ? 'CMRR $cmrr дБ · ${_relativeTime(cable['ts'])}'
        : 'HS $score/100 · ${_relativeTime(cable['ts'])}';

    return GestureDetector(
      onTap: () {
        if (cableId != null) {
          _showCablePassport(cableId);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF1F1F1F)),
        ),
        child: Row(
          children: [
            Container(
              width: 3,
              height: 36,
              decoration: BoxDecoration(
                color: stripColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          cable['name']?.toString() ?? '',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFFFAFAFA),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1A1A),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          _typeLabel(type),
                          style: const TextStyle(
                            fontSize: 8,
                            color: Color(0xFF666666),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF888888),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$score',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: scoreColor,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  '/100',
                  style: TextStyle(fontSize: 8, color: Color(0xFF666666)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Короткая метка типа кабеля (TS / TRS / XLR).
  String _typeLabel(String type) {
    switch (type) {
      case 'jack_ts':
        return 'TS';
      case 'jack_trs':
        return 'TRS';
      case 'xlr':
        return 'XLR';
      default:
        return type.toUpperCase();
    }
  }

  /// Цвет Health Score: ≥80 — зелёный, ≥50 — оранжевый, ниже — красный.
  Color _scoreColor(int score) {
    if (score >= 80) return const Color(0xFF97C459);
    if (score >= 50) return const Color(0xFFEF9F27);
    return const Color(0xFFE24B4A);
  }

  /// Цветовая метка кабеля из БД (hex без # или с #); нет метки — серый.
  Color _hexColor(String hex) {
    final v = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    if (v == null) return const Color(0xFF666666);
    return Color(0xFF000000 | v);
  }

  /// Относительное время проверки («только что», «вчера», дата).
  String _relativeTime(dynamic ts) {
    final int? seconds = ts is int ? ts : int.tryParse(ts.toString());
    if (seconds == null || seconds == 0) return 'нет данных';
    final date = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    final d = DateTime.now().difference(date);
    if (d.inMinutes < 1) return 'только что';
    if (d.inMinutes < 60) return '${d.inMinutes} мин назад';
    if (d.inHours < 24) return '${d.inHours} ч назад';
    if (d.inDays == 1) return 'вчера';
    if (d.inDays < 7) return '${d.inDays} дн назад';
    return '${date.day}.${date.month}.${date.year}';
  }

  /// Быстрая UI-оценка балла для строки «последние проверки» по статусу
  /// и CMRR. Это НЕ расчёт ADR-011: точный балл считается
  /// HealthScoreCalculator и хранится в БД.
  int _calculateHealthScore(Map<String, dynamic> cable) {
    final status = cable['status'] ?? '';
    final cmrrDb = double.tryParse(cable['cmrr_db']?.toString() ?? '0') ?? 0;

    switch (status) {
      case 'excellent':
        return (85.0 + (cmrrDb - 60) * 0.5)
            .toInt(); // 85-100 в зависимости от CMRR
      case 'ok':
      case 'warning':
        return (50.0 + (cmrrDb - 30) * 0.8).toInt(); // 50-75
      case 'fail':
        return (20.0 + cmrrDb * 0.5).toInt(); // 20-50
      default:
        return 0;
    }
  }

  /// Склонение «кабель / кабеля / кабелей».
  String _getCableWord(int count) {
    if (count == 1) return 'кабель';
    if (count >= 2 && count <= 4) return 'кабеля';
    return 'кабелей';
  }

  /// Русское склонение слова по количеству (1/2/5).
  String _getStatusWord(int count, String one, String two, String five) {
    if (count == 1) return one;
    if (count >= 2 && count <= 4) return two;
    return five;
  }

  /// Кнопка-бейдж BLE в шапке с точкой статуса.
  Widget _buildBleButton() {
    return GestureDetector(
      onTap: _toggleBleMenu,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFEF9F27).withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xFFEF9F27).withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: _getBleDotColor(),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            const Text(
              'BLE',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Color(0xFFEF9F27),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Точка с подписью в легенде статистики.
  Widget _buildStatusDot(Color color, String label) {
    return Row(
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: Color(0xFF888888)),
        ),
      ],
    );
  }

  /// Быстрая карточка (Коллекция / Устройство).
  Widget _buildQuickCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF1F1F1F)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: const Color(0xFFEF9F27)),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Color(0xFFFAFAFA),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(fontSize: 10, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }
}
