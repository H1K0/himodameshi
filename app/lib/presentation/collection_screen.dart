import 'package:flutter/material.dart';

import '/data/ble_data_manager.dart';
import 'cable_passport_screen.dart';

/// Статус фильтрации по цвету (Health Score)
enum ColorFilter { all, green, yellow, red }

/// Статус фильтрации по типу кабеля
enum TypeFilter { all, xlr, jackTrs, jackTs }

/// Направление сортировки
enum SortDirection { ascending, descending }

/// Поле сортировки
enum SortField { date, healthScore, name }

/// Палитра цветовых меток кабеля (прототип «screen-collection»).
const List<String> kLabelPalette = [
  '639922',
  'EF9F27',
  'E24B4A',
  '378ADD',
  '9B59B6',
  '1ABC9C',
];

/// Экран коллекции: поиск, фильтры (статус / тип / цветовая метка),
/// сортировка и список кабелей.
class CollectionScreen extends StatefulWidget {
  const CollectionScreen({super.key});

  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  /// Менеджер источников (singleton).
  final BleDataManager _dataManager = BleDataManager();

  /// Полный список кабелей из БД.
  List<Map<String, dynamic>> _allCables = [];

  /// Список после фильтров и сортировки (то, что показано).
  List<Map<String, dynamic>> _filteredCables = [];

  /// Идёт загрузка кабелей.
  bool _isLoading = true;

  /// Текст ошибки загрузки (пусто — всё хорошо).
  String _error = '';

  // Фильтры и сортировка
  /// Фильтр по категории Health Score.
  ColorFilter _colorFilter = ColorFilter.all;

  /// Фильтр по типу кабеля.
  TypeFilter _typeFilter = TypeFilter.all;
  String? _labelFilter; // hex без решётки, null — не фильтруем
  /// Поле сортировки списка.
  SortField _sortField = SortField.date;

  /// Направление сортировки.
  SortDirection _sortDirection = SortDirection.descending;

  /// Открыто ли выпадающее меню сортировки.
  bool _sortMenuOpen = false;

  /// Строка поиска по имени.
  String _searchQuery = '';

  /// Контроллер поля поиска.
  final TextEditingController _searchController = TextEditingController();

  /// Грузит кабели и подписывается на смену источника данных.
  @override
  void initState() {
    super.initState();
    _loadCables();

    _dataManager.typeStream.listen((_) {
      _loadCables(); // перезагружаем при переключении
    });
  }

  /// Освобождает контроллер поиска.
  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Загружает все кабели и применяет фильтры к ним.
  Future<void> _loadCables() async {
    setState(() {
      _isLoading = true;
      _error = '';
    });

    try {
      final cables = await _dataManager.getAllCables();

      setState(() {
        _allCables = cables;
        _applyFilters();
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Ошибка загрузки: $e';
        _isLoading = false;
      });
    }
  }

  /// Каскад: поиск по имени → категория статуса → тип → цветовая метка,
  /// затем сортировка по выбранному полю и направлению.
  void _applyFilters() {
    List<Map<String, dynamic>> filtered = List.from(_allCables);

    // Поиск по имени
    if (_searchQuery.isNotEmpty) {
      filtered = filtered.where((cable) {
        return cable['name'].toString().toLowerCase().contains(
          _searchQuery.toLowerCase(),
        );
      }).toList();
    }

    // Фильтр по цвету (Health Score)
    if (_colorFilter != ColorFilter.all) {
      filtered = filtered.where((cable) {
        final int? score = cable['healthScore'];

        String category = 'green';
        if (cable['hasCatastrophic'] == true) {
          category = 'red';
        } else if (score != null) {
          if (score >= 80) {
            category = 'green';
          } else if (score >= 50) {
            category = 'yellow';
          } else {
            category = 'red';
          }
        }

        switch (_colorFilter) {
          case ColorFilter.green:
            return category == 'green';
          case ColorFilter.yellow:
            return category == 'yellow';
          case ColorFilter.red:
            return category == 'red';
          default:
            return true;
        }
      }).toList();
    }

    // Фильтр по типу кабеля
    if (_typeFilter != TypeFilter.all) {
      filtered = filtered.where((cable) {
        switch (_typeFilter) {
          case TypeFilter.xlr:
            return cable['cable_type'] == 'xlr';
          case TypeFilter.jackTrs:
            return cable['cable_type'] == 'jack_trs';
          case TypeFilter.jackTs:
            return cable['cable_type'] == 'jack_ts';
          default:
            return true;
        }
      }).toList();
    }

    // Фильтр по цветовой метке (палитра прототипа)
    if (_labelFilter != null) {
      filtered = filtered.where((cable) {
        final color = (cable['color'] ?? '').toString().replaceFirst('#', '');
        return color.toUpperCase() == _labelFilter!.toUpperCase();
      }).toList();
    }

    // Сортировка
    filtered.sort((a, b) {
      int comparison = 0;
      switch (_sortField) {
        case SortField.date:
          final dateA = a['lastCheck'] ?? 0;
          final dateB = b['lastCheck'] ?? 0;
          comparison = dateA.compareTo(dateB);
          break;
        case SortField.healthScore:
          final scoreA = a['healthScore'] ?? -1.0;
          final scoreB = b['healthScore'] ?? -1.0;
          comparison = scoreA.compareTo(scoreB);
          break;
        case SortField.name:
          comparison = a['name'].compareTo(b['name']);
          break;
      }
      return _sortDirection == SortDirection.ascending
          ? comparison
          : -comparison;
    });

    setState(() {
      _filteredCables = filtered;
    });
  }

  /// Обновляет строку поиска и перефильтровывает список.
  void _updateSearch(String query) {
    _searchQuery = query;
    _applyFilters();
  }

  /// Фильтр по статусу (сбрасывает фильтр типа — они взаимоисключающие).
  void _setColorFilter(ColorFilter filter) {
    setState(() {
      _colorFilter = filter;
      _typeFilter = TypeFilter.all;
    });
    _applyFilters();
  }

  /// Фильтр по типу (сбрасывает фильтр статуса).
  void _setTypeFilter(TypeFilter filter) {
    setState(() {
      _typeFilter = filter;
      _colorFilter = ColorFilter.all;
    });
    _applyFilters();
  }

  /// Фильтр по цветовой метке; повторный клик по той же — снятие.
  void _setLabelFilter(String? hex) {
    setState(() {
      _labelFilter = _labelFilter == hex ? null : hex;
    });
    _applyFilters();
  }

  /// Сброс всех фильтров.
  void _clearFilters() {
    setState(() {
      _colorFilter = ColorFilter.all;
      _typeFilter = TypeFilter.all;
      _labelFilter = null;
    });
    _applyFilters();
  }

  /// Смена поля сортировки; повторный клик по тому же полю меняет
  /// направление.
  void _setSortField(SortField field) {
    if (_sortField == field) {
      setState(() {
        _sortDirection = _sortDirection == SortDirection.ascending
            ? SortDirection.descending
            : SortDirection.ascending;
      });
    } else {
      setState(() {
        _sortField = field;
        _sortDirection = SortDirection.descending;
      });
    }
    _applyFilters();
  }

  /// Переключение направления сортировки.
  void _toggleSortDirection() {
    setState(() {
      _sortDirection = _sortDirection == SortDirection.ascending
          ? SortDirection.descending
          : SortDirection.ascending;
    });
    _applyFilters();
  }

  /// Цвет числа Health Score (пороги 80/50).
  Color _getScoreColor(int? score) {
    if (score == null) return const Color(0xFF666666);
    if (score >= 80) return const Color(0xFF97C459);
    if (score >= 50) return const Color(0xFFEF9F27);
    return const Color(0xFFE24B4A);
  }

  /// Текст балла или прочерк, если тестов не было.
  String _getScoreText(int? score) {
    if (score == null) return '—';
    return '${score.toInt()}';
  }

  /// Открывает паспорт кабеля; после возврата перезагружает список
  /// (имя/заметка/удаление могли измениться).
  Future<void> _navigateToCableDetail(Map<String, dynamic> cable) async {
    final String cableId = cable['id'];

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CablePassportScreen(
          cableId: cableId,
          onBack: () {
            Navigator.pop(context);
          },
        ),
      ),
    );
    _loadCables();
  }

  /// Склонение «проверка / проверки / проверок».
  String _getChecksWord(int count) {
    if (count % 10 == 1 && count % 100 != 11) return 'проверка';
    if (count % 10 >= 2 &&
        count % 10 <= 4 &&
        (count % 100 < 10 || count % 100 >= 20)) {
      return 'проверки';
    }
    return 'проверок';
  }

  /// Короткая метка типа кабеля.
  String _getTypeLabelFromString(String type) {
    switch (type) {
      case 'xlr':
        return 'XLR';
      case 'jack_trs':
        return 'TRS';
      case 'jack_ts':
        return 'TS';
      default:
        return type;
    }
  }

  /// Число кабелей в категории статуса (для чипов с количеством).
  int _getCountByColor(String color) {
    return _allCables.where((c) {
      final int? score = c['healthScore'];
      if (c['hasCatastrophic'] == true) return color == 'red';
      if (score == null) return false;
      if (score >= 80) return color == 'green';
      if (score >= 50) return color == 'yellow';
      return color == 'red';
    }).length;
  }

  /// Склонение «кабель / кабеля / кабелей».
  String _getCableWord(int count) {
    if (count % 10 == 1 && count % 100 != 11) return 'кабель';
    if (count % 10 >= 2 && count % 10 <= 4 && count % 100 ~/ 10 != 1) {
      return 'кабеля';
    }
    return 'кабелей';
  }

  /// Подпись текущей сортировки в подзаголовке шапки.
  String get _sortLabel {
    switch (_sortField) {
      case SortField.date:
        return _sortDirection == SortDirection.descending
            ? 'по дате проверки'
            : 'по дате (старые)';
      case SortField.healthScore:
        return _sortDirection == SortDirection.descending
            ? 'худшие сверху'
            : 'лучшие сверху';
      case SortField.name:
        return 'по имени';
    }
  }

  /// Разметка: спиннер / экран ошибки / контент списка.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFFEF9F27)),
              )
            : _error.isNotEmpty
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Color(0xFFE24B4A),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _error,
                      style: const TextStyle(color: Color(0xFF888888)),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _loadCables,
                      child: const Text('Повторить'),
                    ),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(),
                  _buildSearch(),
                  _buildStatusChips(),
                  _buildLabelChips(),
                  Expanded(
                    child: RefreshIndicator(
                      color: const Color(0xFFEF9F27),
                      onRefresh: _loadCables,
                      child: _buildCableList(),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  /// Шапка (прототип: слева заголовок с подзаголовком, справа — сортировка).
  Widget _buildHeader() {
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Коллекция',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFFFAFAFA),
                        height: 1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_allCables.length} ${_getCableWord(_allCables.length)} · $_sortLabel',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF666666),
                      ),
                    ),
                  ],
                ),
              ),
              // Направление сортировки
              _buildHeaderButton(
                icon: _sortDirection == SortDirection.ascending
                    ? Icons.arrow_upward
                    : Icons.arrow_downward,
                onTap: _toggleSortDirection,
              ),
              const SizedBox(width: 6),
              // Меню сортировки (по дате / по Health Score / по имени)
              _buildHeaderButton(
                icon: Icons.sort,
                onTap: () => setState(() => _sortMenuOpen = !_sortMenuOpen),
              ),
            ],
          ),
        ),
        if (_sortMenuOpen) _buildSortMenu(),
      ],
    );
  }

  /// Квадратная кнопка-иконка в шапке (сортировка, направление).
  Widget _buildHeaderButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF1F1F1F)),
        ),
        child: Icon(icon, size: 14, color: const Color(0xFFAAAAAA)),
      ),
    );
  }

  /// Выпадающее меню сортировки: дата / Health Score / имя.
  Widget _buildSortMenu() {
    Widget item(SortField field, String label) {
      final selected = _sortField == field;
      return GestureDetector(
        onTap: () {
          _setSortField(field);
          setState(() => _sortMenuOpen = false);
        },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFFEF9F27).withValues(alpha: 0.08)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: selected
                        ? const Color(0xFFFAFAFA)
                        : const Color(0xFFE8E8E8),
                  ),
                ),
              ),
              if (selected)
                const Icon(Icons.check, size: 12, color: Color(0xFFEF9F27)),
            ],
          ),
        ),
      );
    }

    return Positioned(
      top: 52,
      right: 24,
      child: Container(
        width: 220,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: const Color(0xFF141414),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF2A2A2A)),
          boxShadow: const [
            BoxShadow(color: Color(0x99000000), blurRadius: 24),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Text(
                'СОРТИРОВАТЬ',
                style: TextStyle(
                  fontSize: 9,
                  color: Color(0xFF666666),
                  letterSpacing: 1.2,
                ),
              ),
            ),
            item(SortField.date, 'По дате проверки'),
            item(SortField.healthScore, 'По Health Score'),
            item(SortField.name, 'По имени (А–Я)'),
          ],
        ),
      ),
    );
  }

  /// Поле поиска по имени.
  Widget _buildSearch() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
      child: TextField(
        controller: _searchController,
        style: const TextStyle(color: Color(0xFFFAFAFA), fontSize: 12),
        onChanged: _updateSearch,
        decoration: InputDecoration(
          hintText: 'Поиск по имени',
          hintStyle: const TextStyle(color: Color(0xFF666666)),
          prefixIcon: const Icon(
            Icons.search,
            color: Color(0xFF666666),
            size: 16,
          ),
          filled: true,
          fillColor: const Color(0xFF111111),
          isDense: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFF1F1F1F)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFF1F1F1F)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFFEF9F27)),
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
        ),
      ),
    );
  }

  /// Чипсы статусов и типов (прототип, первая полоса).
  Widget _buildStatusChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
      child: Row(
        children: [
          _buildFilterChip(
            'Все · ${_allCables.length}',
            _colorFilter == ColorFilter.all && _typeFilter == TypeFilter.all,
            onTap: _clearFilters,
          ),
          _buildDotChip(
            '${_getCountByColor('green')}',
            const Color(0xFF97C459),
            ColorFilter.green,
          ),
          _buildDotChip(
            '${_getCountByColor('yellow')}',
            const Color(0xFFEF9F27),
            ColorFilter.yellow,
          ),
          _buildDotChip(
            '${_getCountByColor('red')}',
            const Color(0xFFE24B4A),
            ColorFilter.red,
          ),
          _buildTypeChip('XLR', TypeFilter.xlr),
          _buildTypeChip('Jack TS', TypeFilter.jackTs),
          _buildTypeChip('Jack TRS', TypeFilter.jackTrs),
        ],
      ),
    );
  }

  /// Цветовые метки (прототип, вторая полоса: «Метка» + 6 цветов).
  Widget _buildLabelChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
      child: Row(
        children: [
          const Text(
            'МЕТКА',
            style: TextStyle(
              fontSize: 9,
              color: Color(0xFF666666),
              letterSpacing: 1,
            ),
          ),
          const SizedBox(width: 8),
          ...kLabelPalette.map((hex) {
            final selected = _labelFilter == hex;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => _setLabelFilter(hex),
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: _hexColor(hex),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected
                          ? const Color(0xFFFAFAFA)
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  /// Hex-строка → Color (некорректное значение — серый).
  Color _hexColor(String hex) {
    final v = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    if (v == null) return const Color(0xFF666666);
    return Color(0xFF000000 | v);
  }

  /// Чип-фильтр с текстом.
  Widget _buildFilterChip(
    String label,
    bool isSelected, {
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFFEF9F27).withValues(alpha: 0.1)
                : const Color(0xFF111111),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFFEF9F27).withValues(alpha: 0.45)
                  : const Color(0xFF1F1F1F),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: isSelected ? FontWeight.w500 : FontWeight.w400,
              color: isSelected
                  ? const Color(0xFFEF9F27)
                  : const Color(0xFFAAAAAA),
            ),
          ),
        ),
      ),
    );
  }

  /// Чип-фильтр статуса с цветной точкой и количеством.
  Widget _buildDotChip(String label, Color dotColor, ColorFilter filter) {
    final isSelected = _colorFilter == filter;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: () => _setColorFilter(filter),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFFEF9F27).withValues(alpha: 0.1)
                : const Color(0xFF111111),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFFEF9F27).withValues(alpha: 0.45)
                  : const Color(0xFF1F1F1F),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: isSelected ? FontWeight.w500 : FontWeight.w400,
                  color: isSelected
                      ? const Color(0xFFEF9F27)
                      : const Color(0xFFAAAAAA),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Чип фильтра по типу кабеля.
  Widget _buildTypeChip(String label, TypeFilter filter) {
    final isSelected = _typeFilter == filter;
    return _buildFilterChip(
      label,
      isSelected,
      onTap: () => _setTypeFilter(filter),
    );
  }

  /// Список кабелей (или заглушка «Нет кабелей»).
  Widget _buildCableList() {
    if (_filteredCables.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 80),
        children: const [
          Center(
            child: Text(
              'Нет кабелей',
              style: TextStyle(color: Color(0xFF888888)),
            ),
          ),
        ],
      );
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 80),
      itemCount: _filteredCables.length,
      itemBuilder: (context, index) {
        final cable = _filteredCables[index];
        final int? score = cable['healthScore'];

        // Полоска в строке — цветовая метка кабеля (cables.color),
        // как в прототипе; Health Score красит только число справа.
        final Color stripColor = _hexColor((cable['color'] ?? '').toString());

        return GestureDetector(
          onTap: () => _navigateToCableDetail(cable),
          child: Container(
            margin: const EdgeInsets.only(bottom: 6),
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
                              cable['name'],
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
                              _getTypeLabelFromString(cable['cable_type']),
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
                        '${cable['checksCount'] ?? 0} ${_getChecksWord(cable['checksCount'] ?? 0)} · ${_lastCheckText(cable['lastCheck'])}',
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
                      _getScoreText(score),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: _getScoreColor(score),
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      '/100',
                      style: TextStyle(fontSize: 8, color: Color(0xFF666666)),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right,
                  size: 16,
                  color: Color(0xFF444444),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Относительное время последней проверки строки.
  String _lastCheckText(dynamic ts) {
    if (ts == null) return 'нет данных';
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
}
