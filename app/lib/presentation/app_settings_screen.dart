import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '/data/auth_store.dart';
import '/data/ble_data_manager.dart';
import '/data/ble_provider.dart';
import '/data/ble_real_data_source.dart';
import '/data/database_helper.dart';
import '/data/sync/himo_client.dart';
import '/data/sync/sync_engine.dart';
import 'device_settings_screen.dart';
import 'login_sheet.dart';

/// Экран настроек (прототип «screen-settings»): учётная запись Himo Hub,
/// устройство, о приложении. Синхронизация и загрузка кабелей команды —
/// на экране Hub; состояния-заглушки из секции прототипа не переносятся.
class AppSettingsScreen extends StatefulWidget {
  const AppSettingsScreen({super.key});

  @override
  State<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends State<AppSettingsScreen> {
  final AuthStore _auth = AuthStore();
  final HimoClient _client = HimoClient();
  final HimoSync _sync = HimoSync();
  final BleDataManager _dataManager = BleDataManager();

  /// Залогинен ли в Himo Hub.
  bool _loggedIn = false;

  /// Сколько объектов ждёт выгрузки (новые кабели + тесты).
  int _pendingUpload = 0;

  /// Статус BLE для строки «Устройство».
  ConnectionStatus _bleStatus = ConnectionStatus.disconnected;

  static const String _websiteUrl = 'https://dev.himo.hakoniwa.ru';

  /// Грузит сеанс, считает ожидающие выгрузки и подписывается на события
  /// менеджера и синхронизации.
  @override
  void initState() {
    super.initState();
    _auth.load().then((_) {
      if (mounted) setState(() => _loggedIn = _auth.isLoggedIn);
    });
    _dataManager.typeStream.listen((_) => _onDataChanged());
    _dataManager.currentDataSource?.dataStream.listen((_) => _onDataChanged());
    _sync.lastSyncAt.addListener(_onDataChanged);
    _loadPendingUpload();
  }

  /// Снимает подписку на lastSyncAt.
  @override
  void dispose() {
    _sync.lastSyncAt.removeListener(_onDataChanged);
    super.dispose();
  }

  /// Перестройка экрана при событиях источника/синхронизации.
  void _onDataChanged() {
    if (mounted) setState(() {});
  }

  /// Обновляет _bleStatus: реальный источник — из BleProvider,
  /// mock — «подключено».
  void _updateBleStatus() {
    final dataSource = _dataManager.currentDataSource;
    if (dataSource is BleRealDataSource) {
      _bleStatus = dataSource.bleProvider.connectionStatus;
    } else if (dataSource != null) {
      _bleStatus = ConnectionStatus.connected; // mock-режим
    }
  }

  /// Считает новые кабели + несинхронизированные тесты для строки
  /// «Ждут выгрузки».
  Future<void> _loadPendingUpload() async {
    final db = DatabaseHelper();
    final cables = await db.getNewCablesForPush();
    final tests = await db.getUnsyncedTestsForPush();
    if (mounted) {
      setState(() => _pendingUpload = cables.length + tests.length);
    }
  }

  /// Относительное время последней синхронизации («только что»,
  /// «N мин назад», «N ч назад», дата).
  String _lastSyncText() {
    final t = _sync.lastSyncAt.value;
    if (t == null) return 'ещё не было';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'только что';
    if (d.inMinutes < 60) return '${d.inMinutes} мин назад';
    if (d.inHours < 24) return '${d.inHours} ч назад';
    return '${t.day}.${t.month.toString().padLeft(2, '0')}';
  }

  /// Версия из PackageInfo в виде «1.0.0 (1)».
  String get _appVersion {
    final v = _client.appVersion; // PackageInfo: "1.0.0+1"
    if (v.contains('+')) {
      final parts = v.split('+');
      return '${parts[0]} (${parts[1]})';
    }
    return v;
  }

  /// Открывает сайт Himo Hub во внешнем браузере.
  Future<void> _launchSite() async {
    final Uri uri = Uri.parse(_websiteUrl);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      _snack('Не удалось открыть: $_websiteUrl');
    }
  }

  /// Выход: серверный logout (best-effort) + локальная очистка сеанса;
  /// данные кабелей на телефоне остаются.
  Future<void> _logout() async {
    await _auth.logout();
    if (!mounted) return;
    setState(() => _loggedIn = false);
    _snack('Вы вышли. Данные на телефоне остались');
  }

  /// Открывает экран устройства.
  void _openDevice() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            DeviceSettingsScreen(onBack: () => Navigator.pop(context)),
      ),
    );
  }

  /// Плавающий SnackBar в стиле приложения.
  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1F1F1F),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Разметка: заголовок + секции учётной записи, устройства и «о приложении».
  @override
  Widget build(BuildContext context) {
    _updateBleStatus();
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 80),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Заголовок (прототип: по центру, без AppBar)
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 14, 20, 6),
                child: Center(
                  child: Text(
                    'Настройки',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFFFAFAFA),
                    ),
                  ),
                ),
              ),
              _buildAccountSection(),
              _buildDeviceSection(),
              _buildAboutSection(),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- учётная запись Himo Hub ----------

  /// Секция учётной записи: карточка гостя или участника.
  Widget _buildAccountSection() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'УЧЁТНАЯ ЗАПИСЬ HIMO HUB',
            style: TextStyle(
              fontSize: 10,
              color: Color(0xFF666666),
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          _loggedIn ? _buildAccountCard() : _buildGuestCard(),
        ],
      ),
    );
  }

  /// Гость: вход нужен только для работы с командой.
  Widget _buildGuestCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1F1F1F)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Вход нужен только для работы с командой. '
            'Без учётной записи приложение работает полностью.',
            style: TextStyle(
              fontSize: 11,
              color: Color(0xFF888888),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                showHimoLoginSheet(
                  context,
                  onSuccess: () {
                    if (mounted) {
                      setState(() => _loggedIn = _auth.isLoggedIn);
                      _loadPendingUpload();
                    }
                  },
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF9F27),
                foregroundColor: const Color(0xFF2A1A00),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'Войти в Hub',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: GestureDetector(
              onTap: _launchSite,
              child: const Text(
                'Регистрация — на сайте dev.himo.hakoniwa.ru ↗',
                style: TextStyle(fontSize: 10, color: Color(0xFF666666)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Участник: аватар, ник, последняя синхронизация, ждут выгрузки, выход.
  Widget _buildAccountCard() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1F1F1F)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF9F27).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFEF9F27).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      _initials(_auth.nickname ?? '?'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFFEF9F27),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '@${_auth.nickname ?? ''}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFFAFAFA),
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'dev.himo.hakoniwa.ru',
                        style: TextStyle(
                          fontSize: 10,
                          color: Color(0xFF888888),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _sep(),
          _infoRow('Последняя синхронизация', _lastSyncText()),
          _sep(),
          _infoRow(
            'Ждут выгрузки',
            _pendingUpload > 0 ? '$_pendingUpload' : 'ничего',
          ),
          _sep(),
          _linkRow(
            label: 'Профиль, пароль, Telegram',
            trailing: 'в вебе ↗',
            onTap: _launchSite,
          ),
          _sep(),
          _linkRow(label: 'Выйти', trailing: '', onTap: _logout),
        ],
      ),
    );
  }

  // ---------- устройство ----------

  /// Секция устройства: строка прибора со статусом подключения.
  Widget _buildDeviceSection() {
    _updateBleStatus();
    final connected = _bleStatus == ConnectionStatus.connected;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'УСТРОЙСТВО',
            style: TextStyle(
              fontSize: 10,
              color: Color(0xFF666666),
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF1F1F1F)),
            ),
            child: _linkRow(
              label: 'Himo · HM-2A4F',
              trailing: connected ? 'Подключено' : 'Не подключено',
              trailingColor: connected
                  ? const Color(0xFF97C459)
                  : const Color(0xFF888888),
              trailingSmall: true,
              chevron: true,
              onTap: _openDevice,
            ),
          ),
        ],
      ),
    );
  }

  // ---------- о приложении ----------

  /// Секция «О приложении»: версия и ссылка на сайт.
  Widget _buildAboutSection() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'О ПРИЛОЖЕНИИ',
            style: TextStyle(
              fontSize: 10,
              color: Color(0xFF666666),
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF1F1F1F)),
            ),
            child: Column(
              children: [
                _infoRow('Версия', _appVersion),
                _sep(),
                _linkRow(
                  label: 'Сайт Himo Hub',
                  trailing: 'dev.himo.hakoniwa.ru ↗',
                  onTap: _launchSite,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- элементы ----------

  /// Тонкий разделитель между строками карточек.
  Widget _sep() => Container(
    height: 0.5,
    margin: const EdgeInsets.symmetric(horizontal: 14),
    color: const Color(0xFF1A1A1A),
  );

  /// Строка «метка — значение».
  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: Color(0xFF888888)),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: Color(0xFFE8E8E8),
            ),
          ),
        ],
      ),
    );
  }

  /// Кликабельная строка: подпись, trailing-текст (справа или снизу при
  /// trailingSmall), опциональный chevron.
  Widget _linkRow({
    required String label,
    required String trailing,
    required VoidCallback onTap,
    Color? trailingColor,
    bool trailingSmall = false,
    bool chevron = false,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFFE8E8E8),
                    ),
                  ),
                  if (trailingSmall && trailing.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      trailing,
                      style: TextStyle(
                        fontSize: 10,
                        color: trailingColor ?? const Color(0xFF97C459),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (!trailingSmall && trailing.isNotEmpty)
              Text(
                trailing,
                style: TextStyle(
                  fontSize: 10,
                  color: trailingColor ?? const Color(0xFF666666),
                ),
              ),
            if (chevron) ...[
              const SizedBox(width: 6),
              const Icon(
                Icons.chevron_right,
                size: 12,
                color: Color(0xFF444444),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// До двух первых символов ника в верхнем регистре — для аватара.
  String _initials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.substring(0, trimmed.length.clamp(0, 2)).toUpperCase();
  }
}
