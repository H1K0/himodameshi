import 'package:flutter/material.dart';
import '/data/ble_data_manager.dart';
import '/data/ble_provider.dart';
import '/data/ble_real_data_source.dart';

/// Экран «Устройство»: карточка прибора с индикатором подключения,
/// информация о приборе и кнопки переподключения/«забыть».
class DeviceSettingsScreen extends StatefulWidget {
  /// Возврат на предыдущий экран.
  final VoidCallback onBack;

  const DeviceSettingsScreen({super.key, required this.onBack});

  @override
  State<DeviceSettingsScreen> createState() => _DeviceSettingsScreenState();
}

/// Состояние экрана: статус BLE и режим источника.
class _DeviceSettingsScreenState extends State<DeviceSettingsScreen> {
  /// Менеджер источников (singleton).
  final BleDataManager _dataManager = BleDataManager();

  /// Последний известный статус BLE.
  ConnectionStatus _connectionStatus = ConnectionStatus.disconnected;

  /// Работает ли источник в mock-режиме.
  bool _isMockMode = true;

  /// Идёт переподключение.
  bool _isReconnecting = false;

  /// Обновляет статус и подписывается на смену источника данных.
  @override
  void initState() {
    super.initState();
    _updateConnectionStatus();

    _dataManager.typeStream.listen((_) {
      if (mounted) {
        _updateConnectionStatus();
      }
    });
  }

  /// Считывает статус подключения и режим из менеджера: реальный источник
  /// — статус BleProvider, mock — «подключено».
  void _updateConnectionStatus() {
    final dataSource = _dataManager.currentDataSource;
    if (dataSource != null) {
      setState(() {
        _isMockMode = _dataManager.isMockMode;
        if (dataSource is BleRealDataSource) {
          _connectionStatus = dataSource.bleProvider.connectionStatus;
        } else {
          _connectionStatus = ConnectionStatus.connected;
        }
      });
    } else {
      setState(() {
        _connectionStatus = ConnectionStatus.disconnected;
      });
    }
  }

  /// Заголовок бейджа статуса (верхним регистром).
  String _getConnectionText() {
    switch (_connectionStatus) {
      case ConnectionStatus.connected:
        return 'ПОДКЛЮЧЕНО';
      case ConnectionStatus.disconnected:
        return 'НЕ ПОДКЛЮЧЕНО';
      case ConnectionStatus.connecting:
        return 'ПОДКЛЮЧЕНИЕ...';
      case ConnectionStatus.error:
        return 'ОШИБКА ПОДКЛЮЧЕНИЯ';
    }
  }

  /// Цвет бейджа статуса.
  Color _getConnectionColor() {
    switch (_connectionStatus) {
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

  /// Подпись под названием прибора: mock-режим или состояние BLE.
  String _getConnectionStatusText() {
    if (_isMockMode) return 'MOCK-режим · данные из локальной БД';
    switch (_connectionStatus) {
      case ConnectionStatus.connected:
        return 'подключено';
      case ConnectionStatus.disconnected:
        return 'нет соединения';
      case ConnectionStatus.connecting:
        return 'подключение…';
      case ConnectionStatus.error:
        return 'ошибка подключения';
    }
  }

  /// Переподключение к прибору (disconnect + connect у BleProvider).
  Future<void> _handleReconnect() async {
    if (!mounted) return;

    setState(() {
      _isReconnecting = true;
    });

    try {
      final dataSource = _dataManager.currentDataSource;
      if (dataSource is BleRealDataSource) {
        await dataSource.bleProvider.disconnect();
        await dataSource.bleProvider.connect();
      }
    } finally {
      if (mounted) {
        setState(() {
          _isReconnecting = false;
          _updateConnectionStatus();
        });
      }
    }
  }

  /// «Забыть»: отключается от прибора и показывает подтверждение.
  Future<void> _handleForget() async {
    await _dataManager.currentDataSource?.disconnect();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Устройство забыто'),
          backgroundColor: Color(0xFFE24B4A),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  /// Разметка: карточка прибора, «О приборе», кнопки.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF888888)),
          onPressed: widget.onBack,
        ),
        title: const Text(
          'Устройство',
          style: TextStyle(color: Color(0xFFFAFAFA)),
        ),
        backgroundColor: const Color(0xFF0A0A0A),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 80),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Карточка устройства с индикатором подключения
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 6),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFFEF9F27).withValues(alpha: 0.08),
                      const Color(0xFFEF9F27).withValues(alpha: 0.02),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFEF9F27).withValues(alpha: 0.35),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1205),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(
                              0xFFEF9F27,
                            ).withValues(alpha: 0.4),
                          ),
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.devices,
                            size: 22,
                            color: Color(0xFFEF9F27),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: _getConnectionColor().withValues(
                                  alpha: 0.15,
                                ),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: _getConnectionColor().withValues(
                                    alpha: 0.4,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 4,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: _getConnectionColor(),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    _getConnectionText(),
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w500,
                                      color: _getConnectionColor(),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Himo · HM-2A4F',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFFFAFAFA),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _getConnectionStatusText(),
                              style: const TextStyle(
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
              ),
            ),

            // Остальной код без изменений...
            // О приборе
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'О ПРИБОРЕ',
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
                        _buildInfoRow('ID устройства', 'A4:CF:12:2A:4F:01'),
                        const Divider(
                          height: 0.5,
                          thickness: 0.5,
                          color: Color(0xFF1A1A1A),
                        ),
                        _buildInfoRow('Версия протокола', 'pv 1'),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Кнопки Переподключить и Забыть
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 80),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isReconnecting ? null : _handleReconnect,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        side: const BorderSide(color: Color(0xFF2A2A2A)),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: _isReconnecting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFFEF9F27),
                              ),
                            )
                          : const Text(
                              'Переподключить',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFFAAAAAA),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _handleForget,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        side: BorderSide(
                          color: Color(0xFFE24B4A).withValues(alpha: 0.35),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Забыть',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFE24B4A),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Строка «метка — значение» в карточке «О приборе».
  Widget _buildInfoRow(String label, String value) {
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
}
