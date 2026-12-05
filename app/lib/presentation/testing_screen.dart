import 'package:flutter/material.dart';
import '/data/test_models.dart';
import 'testing_progress_screen.dart';

/// Экран «Новый тест»: выбор типа кабеля и набора тестов.
class TestingScreen extends StatefulWidget {
  /// Возврат на предыдущий экран.
  final VoidCallback onBack;

  /// Предустановленный тип кабеля (при перепроверке из паспорта).
  final CableType? preselectedCableType;

  /// Тип заблокирован (прототип type-locked): у кабеля уже есть тесты,
  /// тип менять нельзя — экран открыт по «Перепроверить» из паспорта.
  final bool typeLocked;

  const TestingScreen({
    super.key,
    required this.onBack,
    this.preselectedCableType,
    this.typeLocked = false,
  });

  @override
  State<TestingScreen> createState() => _TestingScreenState();
}

/// Состояние экрана: выбранный тип кабеля и набор тестов.
class _TestingScreenState extends State<TestingScreen> {
  /// Выбранный тип кабеля.
  CableType _selectedCable = CableType.jackTs;

  /// Выбранные тесты (по умолчанию целостность + АЧХ).
  final Set<TestType> _selectedTests = {
    TestType.continuity,
    TestType.freqResponse,
  };

  /// Применяет предустановленный тип и убирает CMRR, если он неприменим.
  @override
  void initState() {
    super.initState();
    _selectedCable = widget.preselectedCableType ?? CableType.jackTs;

    if (!_selectedCable.supportsCmrr &&
        _selectedTests.contains(TestType.cmrr)) {
      _selectedTests.remove(TestType.cmrr);
    }
  }

  /// true, если CMRR не применяется к выбранному типу (Jack TS —
  /// небалансный).
  bool get _isCmrrBlocked => !_selectedCable.supportsCmrr;

  /// Сумма длительностей выбранных тестов, сек.
  int get _totalDuration {
    int total = 0;
    for (final test in _selectedTests) {
      total += test.durationSeconds;
    }
    return total;
  }

  /// Текст кнопки старта с оценкой времени («Старт · ~N сек»).
  String get _startButtonText {
    final minutes = _totalDuration ~/ 60;
    final seconds = _totalDuration % 60;
    if (minutes > 0) {
      return 'Старт · ~$minutes мин $seconds сек';
    } else {
      return 'Старт · ~$seconds сек';
    }
  }

  /// Выбор типа кабеля (игнорируется при typeLocked); для небалансных
  /// снимает CMRR из набора.
  void _selectCable(CableType cable) {
    if (widget.typeLocked) return; // у кабеля уже есть тесты — тип не меняем
    setState(() {
      _selectedCable = cable;
      if (!cable.supportsCmrr && _selectedTests.contains(TestType.cmrr)) {
        _selectedTests.remove(TestType.cmrr);
      }
    });
  }

  /// Включает/выключает тест в наборе.
  void _toggleTest(TestType test, bool isSelected) {
    if (!isSelected && test == TestType.cmrr && _isCmrrBlocked) {
      return;
    }
    setState(() {
      if (isSelected) {
        _selectedTests.add(test);
      } else {
        _selectedTests.remove(test);
      }
    });
  }

  /// Валидирует выбор (хотя бы один тест) и открывает экран прогресса.
  void _startTesting() {
    if (_selectedTests.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Выберите хотя бы один тест'),
          backgroundColor: Color(0xFFE24B4A),
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TestingProgressScreen(
          cableType: _selectedCable,
          selectedTests: _selectedTests.toList(),
          totalDuration: _totalDuration,
        ),
      ),
    );
  }

  /// Разметка: шаг 1 — тип кабеля, шаг 2 — подключение, шаг 3 — тесты,
  /// кнопка «Старт».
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
          'Новый тест',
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
            // 1 · Тип кабеля
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '1 · ТИП КАБЕЛЯ',
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.grey[600],
                      letterSpacing: 1.5,
                    ),
                  ),
                  if (widget.typeLocked)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'Тип нельзя изменить: у кабеля уже есть тесты',
                        style: TextStyle(
                          fontSize: 10,
                          color: Color(0xFF888888),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  _buildCableTypeCard(CableType.jackTs, iconPath: 'ts'),
                  const SizedBox(width: 8),
                  _buildCableTypeCard(CableType.jackTrs, iconPath: 'trs'),
                  const SizedBox(width: 8),
                  _buildCableTypeCard(CableType.xlr, iconPath: 'xlr'),
                ],
              ),
            ),

            // 2 · Подключение
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 6),
              child: Text(
                '2 · ПОДКЛЮЧЕНИЕ',
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.grey[600],
                  letterSpacing: 1.5,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF111111),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF1F1F1F)),
                ),
                child: RichText(
                  textAlign: TextAlign.center,
                  text: TextSpan(
                    children: [
                      const TextSpan(
                        text: 'Подключите оба конца кабеля к разъёмам ',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFFAAAAAA),
                        ),
                      ),
                      TextSpan(
                        text: 'A',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFFEF9F27),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const TextSpan(
                        text: ' и ',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFFAAAAAA),
                        ),
                      ),
                      TextSpan(
                        text: 'B',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFFEF9F27),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const TextSpan(
                        text: ' на приборе',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFFAAAAAA),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 3 · Выберите тесты
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 6),
              child: Text(
                '3 · ВЫБЕРИТЕ ТЕСТЫ',
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.grey[600],
                  letterSpacing: 1.5,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [
                  _buildTestCard(
                    test: TestType.continuity,
                    isSelected: _selectedTests.contains(TestType.continuity),
                    isBlocked: false,
                  ),
                  const SizedBox(height: 6),
                  _buildTestCard(
                    test: TestType.cmrr,
                    isSelected: _selectedTests.contains(TestType.cmrr),
                    isBlocked: _isCmrrBlocked,
                  ),
                  const SizedBox(height: 6),
                  _buildTestCard(
                    test: TestType.freqResponse,
                    isSelected: _selectedTests.contains(TestType.freqResponse),
                    isBlocked: false,
                  ),
                ],
              ),
            ),

            // Кнопка Старт
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 80),
              child: ElevatedButton(
                onPressed: _selectedTests.isEmpty ? null : _startTesting,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF9F27),
                  foregroundColor: const Color(0xFF2A1A00),
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.play_arrow, size: 16),
                    const SizedBox(width: 10),
                    Text(
                      _startButtonText,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Карточка типа кабеля с кастомной иконкой разъёма.
  Widget _buildCableTypeCard(CableType type, {required String iconPath}) {
    final isSelected = _selectedCable == type;

    return Expanded(
      child: GestureDetector(
        onTap: () => _selectCable(type),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFFEF9F27).withValues(alpha: 0.08)
                : const Color(0xFF111111),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFFEF9F27)
                  : const Color(0xFF1F1F1F),
            ),
          ),
          child: Column(
            children: [
              _buildCableIcon(iconPath, isSelected),
              const SizedBox(height: 6),
              Text(
                type.displayName,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: isSelected
                      ? const Color(0xFFFAFAFA)
                      : const Color(0xFFAAAAAA),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Иконка разъёма (ts/trs/xlr) нужного цвета через CustomPaint.
  Widget _buildCableIcon(String type, bool isSelected) {
    final color = isSelected
        ? const Color(0xFFEF9F27)
        : const Color(0xFF666666);

    switch (type) {
      case 'ts':
        return SizedBox(
          width: 26,
          height: 26,
          child: CustomPaint(painter: _TsIconPainter(color: color)),
        );
      case 'trs':
        return SizedBox(
          width: 26,
          height: 26,
          child: CustomPaint(painter: _TrsIconPainter(color: color)),
        );
      case 'xlr':
        return SizedBox(
          width: 26,
          height: 26,
          child: CustomPaint(painter: _XlrIconPainter(color: color)),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  /// Карточка-переключатель теста: номер, название, длительность,
  /// галочка; заблокированный тест — полупрозрачный.
  Widget _buildTestCard({
    required TestType test,
    required bool isSelected,
    required bool isBlocked,
  }) {
    final active = isSelected && !isBlocked;
    return GestureDetector(
      onTap: () {
        if (!isBlocked) {
          _toggleTest(test, !isSelected);
        }
      },
      child: Opacity(
        opacity: isBlocked ? 0.55 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF111111) : const Color(0xFF0D0D0D),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active
                  ? const Color(0xFFEF9F27).withValues(alpha: 0.55)
                  : const Color(0xFF1F1F1F),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: active
                      ? const Color(0xFFEF9F27).withValues(alpha: 0.1)
                      : const Color(0xFF1A1A1A),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: active
                        ? const Color(0xFFEF9F27).withValues(alpha: 0.4)
                        : const Color(0xFF2A2A2A),
                  ),
                ),
                child: Center(
                  child: Text(
                    _getTestNumber(test),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: active
                          ? const Color(0xFFEF9F27)
                          : const Color(0xFF555555),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  test.displayName,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: active
                        ? const Color(0xFFFAFAFA)
                        : const Color(0xFF888888),
                  ),
                ),
              ),
              if (test == TestType.cmrr && isBlocked)
                const Text(
                  ' · только балансные',
                  style: TextStyle(fontSize: 10, color: Color(0xFF444444)),
                ),
              Text(
                '~${test.durationSeconds}с',
                style: TextStyle(
                  fontSize: 10,
                  color: active
                      ? const Color(0xFF555555)
                      : const Color(0xFF444444),
                ),
              ),
              const SizedBox(width: 10),
              // Галочка справа (прототип): выбран — зелёная.
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: active
                      ? const Color(0xFF639922).withValues(alpha: 0.15)
                      : const Color(0xFF1A1A1A),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: active
                        ? const Color(0xFF97C459).withValues(alpha: 0.6)
                        : const Color(0xFF2A2A2A),
                  ),
                ),
                child: active
                    ? const Icon(Icons.check, size: 9, color: Color(0xFF97C459))
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Порядковый номер теста в кружке (1/2/3).
  String _getTestNumber(TestType test) {
    switch (test) {
      case TestType.continuity:
        return '1';
      case TestType.cmrr:
        return '2';
      case TestType.freqResponse:
        return '3';
    }
  }
}

// Кастомные иконки для типов кабелей
/// Иконка Jack TS: корпус разъёма и один контакт.
class _TsIconPainter extends CustomPainter {
  final Color color;

  _TsIconPainter({required this.color});

  /// Рисует иконку TS: корпус, контакт, кружок на конце.
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    // Корпус разъёма
    canvas.drawRect(const Rect.fromLTWH(2, 9, 10, 12), paint);
    // Контакт
    canvas.drawRect(const Rect.fromLTWH(15, 11, 22, 6), paint);
    // Кружок на конце
    canvas.drawCircle(const Offset(37, 14), 2, paint);
  }

  /// Статичная иконка — перерисовка не нужна.
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Иконка Jack TRS: корпус и два контакта (tip и ring).
class _TrsIconPainter extends CustomPainter {
  final Color color;

  _TrsIconPainter({required this.color});

  /// Рисует иконку TRS.
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    // Корпус разъёма
    canvas.drawRect(const Rect.fromLTWH(2, 9, 10, 12), paint);
    // Контакты TRS (два кольца)
    canvas.drawRect(const Rect.fromLTWH(15, 11, 13, 6), paint);
    canvas.drawRect(const Rect.fromLTWH(28, 11, 4, 6), paint);
    canvas.drawRect(const Rect.fromLTWH(32, 11, 4, 6), paint);
    // Кружок на конце
    canvas.drawCircle(const Offset(37, 14), 2, paint);
  }

  /// Статичная иконка — перерисовка не нужна.
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Иконка XLR: скруглённый корпус, три пина и хвост.
class _XlrIconPainter extends CustomPainter {
  final Color color;

  _XlrIconPainter({required this.color});

  /// Рисует иконку XLR.
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    // Корпус XLR
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(2, 7, 12, 14),
        const Radius.circular(2),
      ),
      paint,
    );
    // Три пина
    canvas.drawCircle(const Offset(22, 11), 2, paint);
    canvas.drawCircle(const Offset(19, 16), 2, paint);
    canvas.drawCircle(const Offset(25, 16), 2, paint);
    // Хвост
    canvas.drawRect(const Rect.fromLTWH(29, 12, 9, 4), paint);
  }

  /// Статичная иконка — перерисовка не нужна.
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
