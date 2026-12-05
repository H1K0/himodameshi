import 'package:flutter/material.dart';
import '../data/ble_data_manager.dart';
import '../data/ble_real_data_source.dart';

/// Отладочный экран: переключение mock/real источника, отправка команд
/// и просмотр сырых пакетов BLE.
class BleDataTestScreen extends StatefulWidget {
  const BleDataTestScreen({super.key});

  @override
  State<BleDataTestScreen> createState() => _BleDataTestScreenState();
}

class _BleDataTestScreenState extends State<BleDataTestScreen> {
  /// Менеджер источников (singleton).
  final BleDataManager _manager = BleDataManager();

  /// Последние пакеты: новые сверху, максимум 50.
  final List<Map<String, dynamic>> _receivedPackets = [];

  /// Текущий тип источника — для подсветки кнопок.
  DataSourceType _currentType = DataSourceType.mock;

  /// Идёт переключение источника.
  bool _isSwitching = false;

  /// Флаг «жив ли state» — слушатели стримов не отменяются,
  /// поэтому вместо mounted используется он.
  bool _isMounted = false;

  /// Синхронизирует текущий тип и подписывается на его смену.
  @override
  void initState() {
    super.initState();
    _isMounted = true;

    _currentType = _manager.currentType;

    _manager.typeStream.listen((type) {
      if (_isMounted) {
        setState(() {
          _currentType = type;
        });
      }
    });
  }

  /// Снимает флаг и вызывает dispose менеджера — вместе с его стримами
  /// (менеджер singleton: экран предназначен для отладки).
  @override
  void dispose() {
    _isMounted = false;
    _manager.dispose();
    super.dispose();
  }

  /// Переключается на mock-источник и переподписывается на пакеты.
  void _switchToMock() async {
    if (_isSwitching || !_isMounted) return;
    setState(() {
      _isSwitching = true;
      _currentType = DataSourceType.mock; // мгновенное визуальное обновление
    });
    await _manager.switchTo(DataSourceType.mock);
    if (_isMounted) {
      setState(() {
        _isSwitching = false;
      });
      _subscribeToData();
    }
  }

  /// Переключается на реальный BLE и переподписывается на пакеты.
  void _switchToReal() async {
    if (_isSwitching || !_isMounted) return;
    setState(() {
      _isSwitching = true;
      _currentType = DataSourceType.real; // мгновенное визуальное обновление
    });
    await _manager.switchTo(DataSourceType.real);
    if (_isMounted) {
      setState(() {
        _isSwitching = false;
      });
      _subscribeToData();
    }
  }

  /// Слушает dataStream текущего источника, наполняя список (лимит 50).
  void _subscribeToData() {
    if (!_isMounted) return;
    setState(() {
      _receivedPackets.clear();
    });
    _manager.currentDataSource?.dataStream.listen(
      (packet) {
        if (!_isMounted) return;
        setState(() {
          _receivedPackets.insert(0, packet);
          if (_receivedPackets.length > 50) {
            _receivedPackets.removeLast();
          }
        });
      },
      onError: (error) {
        if (!_isMounted) return;
        setState(() {
          _receivedPackets.insert(0, {
            'type': 'error',
            'message': error.toString(),
          });
        });
      },
    );
  }

  /// Шлёт start_test (full, xlr): реальному источнику — через startTest,
  /// остальным — через sendCommand.
  Future<void> _sendStartTest() async {
    if (_manager.currentDataSource is BleRealDataSource) {
      final realSource = _manager.currentDataSource as BleRealDataSource;
      await realSource.startTest(test: 'full', cable: 'xlr');
    } else {
      await _manager.currentDataSource?.sendCommand({
        'type': 'cmd',
        'cmd': 'start_test',
        'test': 'full',
        'cable': 'xlr',
      });
    }
  }

  /// Шлёт команду cancel.
  Future<void> _sendCancel() async {
    await _manager.currentDataSource?.sendCommand({
      'type': 'cmd',
      'cmd': 'cancel',
    });
  }

  /// Разметка: переключатель MOCK/REAL, кнопки команд, список пакетов.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        title: const Text(
          'BLE Data Test',
          style: TextStyle(color: Color(0xFFFAFAFA)),
        ),
        backgroundColor: const Color(0xFF0A0A0A),
        elevation: 0,
        centerTitle: true,
      ),
      body: Column(
        children: [
          // Переключатель источника
          Container(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _isSwitching ? null : _switchToMock,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _currentType == DataSourceType.mock
                              ? const Color(0xFFEF9F27)
                              : const Color(0xFF2A2A2A),
                          foregroundColor: _currentType == DataSourceType.mock
                              ? const Color(0xFF2A1A00)
                              : const Color(0xFF888888),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text('MOCK'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _isSwitching ? null : _switchToReal,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _currentType == DataSourceType.real
                              ? const Color(0xFFEF9F27)
                              : const Color(0xFF2A2A2A),
                          foregroundColor: _currentType == DataSourceType.real
                              ? const Color(0xFF2A1A00)
                              : const Color(0xFF888888),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text('REAL'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Кнопки команд
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _sendStartTest,
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFF2A2A2A)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    child: const Text(
                      'start_test',
                      style: TextStyle(color: Color(0xFFEF9F27)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _sendCancel,
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFF2A2A2A)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    child: const Text(
                      'cancel',
                      style: TextStyle(color: Color(0xFFE24B4A)),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),
          const Divider(color: Color(0xFF2A2A2A)),

          // Заголовок списка
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                const Text(
                  'ПОЛУЧЕННЫЕ ПАКЕТЫ',
                  style: TextStyle(
                    fontSize: 10,
                    color: Color(0xFF666666),
                    letterSpacing: 1.5,
                  ),
                ),
                const Spacer(),
                Text(
                  '${_receivedPackets.length}',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF888888),
                  ),
                ),
              ],
            ),
          ),

          // Список пакетов
          Expanded(
            child: _receivedPackets.isEmpty
                ? const Center(
                    child: Text(
                      'Нет данных\nПереключитесь на MOCK или REAL',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF888888)),
                    ),
                  )
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _receivedPackets.length,
                    itemBuilder: (context, index) {
                      final packet = _receivedPackets[index];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF111111),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF1F1F1F)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              packet['type'] ?? 'unknown',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: _getTypeColor(packet['type']),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              packet.toString(),
                              style: const TextStyle(
                                fontSize: 9,
                                color: Color(0xFF888888),
                              ),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// Цвет типа пакета: статусы — оранжевый, результаты — зелёный,
  /// ошибки — красный.
  Color _getTypeColor(String? type) {
    switch (type) {
      case 'status':
        return const Color(0xFFEF9F27);
      case 'result:continuity':
        return const Color(0xFF97C459);
      case 'result:cmrr':
        return const Color(0xFF97C459);
      case 'result:freq_response':
        return const Color(0xFF97C459);
      case 'error':
        return const Color(0xFFE24B4A);
      default:
        return const Color(0xFF888888);
    }
  }
}
