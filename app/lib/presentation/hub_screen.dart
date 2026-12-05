import 'package:flutter/material.dart';
import 'package:himo_api/himo_api.dart' hide Color;

import '/data/auth_store.dart';
import '/data/database_helper.dart';
import '/data/sync/himo_client.dart';
import '/data/sync/sync_engine.dart';
import 'login_sheet.dart';

/// Экран Hub (прототип «screen-hub»): общая история кабелей команды.
///
/// Гость: карточка-приглашение + вход. Участник: выбор команды, каталог
/// кабелей команды с поиском и фильтрами, первая загрузка кабеля на телефон
/// (`HimoSync.loadCableFromCatalog`, sync.md §6) и синхронизация —
/// pull-to-refresh или кнопка в шапке. Выгрузка кабеля в Hub — из его
/// паспорта (кнопка «Выгрузить» в карточке Hub).
class HubScreen extends StatefulWidget {
  const HubScreen({super.key});

  @override
  State<HubScreen> createState() => _HubScreenState();
}

class _HubScreenState extends State<HubScreen> {
  /// Хранилище сеанса (singleton).
  final AuthStore _auth = AuthStore();

  /// API-клиент Hub (singleton).
  final HimoClient _client = HimoClient();

  /// Движок синхронизации (singleton).
  final HimoSync _sync = HimoSync();

  /// Контроллер поиска по каталогу.
  final TextEditingController _searchController = TextEditingController();

  bool _loggedIn = false;

  /// Мои команды с сервера.
  List<Team> _teams = [];

  /// Выбранная команда (сохраняется в AuthStore).
  Team? _selectedTeam;

  /// Каталог кабелей выбранной команды с сервера.
  List<Cable> _catalog = const [];

  /// id кабелей команды, которые уже есть в локальной БД
  /// (метка «на телефоне»).
  Set<String> _localTeamCableIds = {};

  /// Идёт загрузка команд.
  bool _loadingTeams = false;

  /// Идёт загрузка каталога.
  bool _loadingCatalog = false;

  /// Идёт сеанс синхронизации.
  bool _syncing = false;

  /// Фильтр каталога: all | xlr | jack_ts | jack_trs | mine | archive.
  String _filter = 'all';

  /// Текст поиска по каталогу.
  String _searchQuery = '';

  /// Грузит сеанс; если залогинен — команды; подписывается на события
  /// движка синхронизации.
  @override
  void initState() {
    super.initState();
    _auth.load().then((_) {
      if (!mounted) return;
      setState(() => _loggedIn = _auth.isLoggedIn);
      if (_loggedIn) _loadTeams();
    });
    _sync.status.addListener(_onSyncChanged);
    _sync.lastSyncAt.addListener(_onSyncChanged);
    _sync.lastError.addListener(_onSyncChanged);
    _sync.conflicts.addListener(_onSyncChanged);
    _syncing = _sync.isRunning;
  }

  /// Снимает подписки синхронизации и освобождает контроллер.
  @override
  void dispose() {
    _sync.status.removeListener(_onSyncChanged);
    _sync.lastSyncAt.removeListener(_onSyncChanged);
    _sync.lastError.removeListener(_onSyncChanged);
    _sync.conflicts.removeListener(_onSyncChanged);
    _searchController.dispose();
    super.dispose();
  }

  /// Обновляет индикатор идущей синхронизации.
  void _onSyncChanged() {
    if (mounted) setState(() => _syncing = _sync.isRunning);
  }

  // ---------- данные ----------

  /// Мои команды; выбор сохранённой (последней) или первой; затем загрузка
  /// каталога.
  Future<void> _loadTeams() async {
    setState(() => _loadingTeams = true);
    try {
      final teams = await _client.listTeams();
      if (!mounted) return;
      setState(() => _teams = teams);
      if (teams.isEmpty) {
        setState(() => _loadingTeams = false);
        return;
      }
      final saved = _auth.teamId;
      _selectedTeam = teams.any((t) => t.id == saved)
          ? teams.firstWhere((t) => t.id == saved)
          : teams.first;
      await _auth.setTeamId(_selectedTeam!.id);
      await _loadCatalog();
    } finally {
      if (mounted) setState(() => _loadingTeams = false);
    }
  }

  /// Каталог кабелей команды + метки «на телефоне»: кабель этой команды
  /// уже есть в локальной БД (загружен из Hub или выгружен с этого
  /// телефона).
  Future<void> _loadCatalog() async {
    final team = _selectedTeam;
    if (team == null) return;
    setState(() => _loadingCatalog = true);
    try {
      final cables = await _client.listTeamCables(team.id);
      final localIds = await DatabaseHelper().getLocalTeamCableIds(team.id);
      if (!mounted) return;
      setState(() {
        _catalog = cables;
        _localTeamCableIds = localIds;
      });
    } finally {
      if (mounted) setState(() => _loadingCatalog = false);
    }
  }

  /// Полный сеанс синхронизации (push накопленного + pull по командам),
  /// затем обновление каталога — «Синхронизировать» живёт здесь.
  Future<void> _doSync() async {
    if (!_client.configured) {
      _snack('Himo Hub не настроен (HIMO_API_BASE_URL)');
      return;
    }
    if (!_auth.isLoggedIn) {
      _openLogin();
      return;
    }
    setState(() => _syncing = true);
    final out = await _sync.run();
    if (!mounted) return;
    setState(() => _syncing = _sync.isRunning);
    if (out.authRequired) {
      _snack('Сеанс истёк — войдите в Hub заново');
      setState(() => _loggedIn = false);
      return;
    }
    if (out.appOutdated) {
      _snack('Приложение устарело — обновите, чтобы синхронизироваться');
      return;
    }
    if (out.conflicts.isNotEmpty) {
      _snack('Конфликтов атрибутов: ${out.conflicts.length} — разрешите ниже');
    } else if (out.errors.isNotEmpty) {
      _snack('Синхронизация завершена с ошибками: ${out.errors.length}');
    } else {
      final pushed = out.cablesPushed + out.updatesPushed + out.testsPushed;
      final pulled = out.cablesPulled + out.testsPulled;
      _snack(
        (pushed == 0 && pulled == 0 && out.deletedCables == 0)
            ? 'Уже всё синхронизировано'
            : 'Синхронизировано: ↑$pushed · ↓$pulled',
      );
    }
    await _loadCatalog();
  }

  /// Шит входа; после успеха — загрузка команд.
  void _openLogin() {
    showHimoLoginSheet(
      context,
      onSuccess: () {
        if (!mounted) return;
        setState(() => _loggedIn = _auth.isLoggedIn);
        if (_loggedIn) _loadTeams();
      },
    );
  }

  // ---------- конфликты атрибутов (sync.md §4) ----------

  /// Баннер конфликтов поверх каталога: сервер изменил кабель после
  /// локальной правки — пользователь выбирает версию целиком.
  Widget? _buildConflictsBanner() {
    final conflicts = _sync.conflicts.value;
    if (conflicts.isEmpty) return null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
      child: GestureDetector(
        onTap: _showConflictsSheet,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0xFFEF9F27).withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: const Color(0xFFEF9F27).withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.error_outline,
                size: 13,
                color: Color(0xFFEF9F27),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Конфликтов атрибутов: ${conflicts.length}. '
                  'Кабель изменили в Hub — выберите версию.',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFFAAAAAA),
                    height: 1.4,
                  ),
                ),
              ),
              const Icon(
                Icons.chevron_right,
                size: 14,
                color: Color(0xFF444444),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Шит конфликтов (sync.md §4): по каждому конфликту — diff атрибутов
  /// версии Hub и выбор «оставить мою» / «взять из Hub».
  void _showConflictsSheet() {
    final conflicts = _sync.conflicts.value;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F0F0F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        Widget conflictTile(CableConflict c) {
          final s = c.serverCable;
          Widget diffRow(String label, String hubValue) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 70,
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF666666),
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    'в Hub: $hubValue',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFFE8E8E8),
                    ),
                  ),
                ),
              ],
            ),
          );
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF161616),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF2A2A2A)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Кабель ${c.cableId.substring(0, 8)}…',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFFFAFAFA),
                  ),
                ),
                const SizedBox(height: 6),
                diffRow('Имя', s.name),
                diffRow('Тип', s.cableType.toJson()),
                diffRow('Цвет', s.color),
                diffRow('Заметка', s.note ?? '—'),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          await _sync.resolveConflictWithLocal(c.cableId);
                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                          if (mounted) setState(() {});
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFEF9F27),
                          side: const BorderSide(color: Color(0xFF3A2A00)),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text(
                          'Оставить мою',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () async {
                          await _sync.resolveConflictWithServer(c.cableId);
                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                          if (mounted) {
                            setState(() {});
                            _loadCatalog();
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFEF9F27),
                          foregroundColor: const Color(0xFF2A1A00),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text(
                          'Взять из Hub',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Кабель изменён в Hub',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFFFAFAFA),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Выберите версию кабеля целиком. Тесты при этом не затрагиваются.',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFF888888),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                ...conflicts.map(conflictTile),
              ],
            ),
          ),
        );
      },
    );
  }

  // ---------- каталог: фильтрация ----------

  /// Каталог после поиска и фильтра (all / тип / mine / archive).
  List<Cable> get _visibleCatalog {
    final q = _searchQuery.trim().toLowerCase();
    return _catalog.where((c) {
      if (q.isNotEmpty && !c.name.toLowerCase().contains(q)) return false;
      final archived = c.archivedAt != null;
      if (_filter == 'archive') return archived;
      if (archived) return false;
      if (_filter == 'mine') return c.assignee?.userRef.id == _auth.userId;
      if (_filter == 'all') return true;
      return c.cableType.toJson() == _filter;
    }).toList();
  }

  // ---------- первая загрузка кабеля (sync.md §6) ----------

  /// Шит первой загрузки кабеля (sync.md §6): описание, чекбокс
  /// «назначить меня ответственным», кнопка загрузки.
  void _openDownloadSheet(Cable cable) {
    final archived = cable.archivedAt != null;
    bool assignMe = false;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F0F0F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              10,
              20,
              18 + MediaQuery.of(sheetCtx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2A2A2A),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '«${cable.name}»',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFFFAFAFA),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  archived
                      ? 'Кабель в архиве: история загрузится только для чтения.'
                      : 'На телефон загрузится кабель с полной историей: '
                            '${cable.testCount} тестов. Дальше приложение будет '
                            'получать его обновления.',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF888888),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                if (!archived)
                  GestureDetector(
                    onTap: () => setSheet(() => assignMe = !assignMe),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: Checkbox(
                            value: assignMe,
                            onChanged: (v) =>
                                setSheet(() => assignMe = v ?? false),
                            activeColor: const Color(0xFFEF9F27),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Назначить меня ответственным',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFFE8E8E8),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      _downloadCable(cable, assignMe: assignMe);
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
                      'Загрузить на телефон',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Pull кабеля из каталога; при успехе опционально отмечает меня
  /// ответственным (обычная локальная правка — уйдёт следующим push).
  Future<void> _downloadCable(Cable cable, {required bool assignMe}) async {
    final teamId = _selectedTeam!.id;
    final out = await _sync.loadCableFromCatalog(teamId, cable.id);
    if (!mounted) return;
    if (out.authRequired) {
      setState(() => _loggedIn = false);
      _snack('Сеанс истёк — войдите в Hub заново');
      return;
    }
    if (out.noAccessTeamIds.isNotEmpty) {
      _snack('Нет доступа к команде');
      await _loadTeams();
      return;
    }
    if (out.cablesPulled > 0) {
      if (assignMe && _auth.userId != null) {
        await DatabaseHelper().updateCable(cable.id, {
          'assignee_id': _auth.userId,
        });
      }
      _snack('Кабель загружен');
    } else if (out.errors.isNotEmpty) {
      _snack('Ошибка: ${out.errors.first}');
    } else {
      _snack('Кабель не найден в команде');
    }
    await _loadCatalog();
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

  // ---------- сборка ----------

  /// Шапка + тело гостя или участника.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            Expanded(child: _loggedIn ? _buildMemberBody() : _buildGuestBody()),
          ],
        ),
      ),
    );
  }

  /// Заголовок Hub с подписью аккаунта и кнопкой синхронизации.
  Widget _buildHeader() {
    final lastSync = _sync.lastSyncAt.value;
    final subtitle = !_loggedIn
        ? 'Учётная запись необязательна'
        : '@${_auth.nickname ?? ''} · синхронизация: ${_lastSyncText(lastSync)}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Hub',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFFFAFAFA),
                    height: 1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF666666),
                  ),
                ),
              ],
            ),
          ),
          if (_loggedIn) _buildSyncButton(),
        ],
      ),
    );
  }

  /// Кнопка синхронизации (спиннер во время сеанса).
  Widget _buildSyncButton() {
    return GestureDetector(
      onTap: _syncing ? null : _doSync,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF1F1F1F)),
        ),
        child: _syncing
            ? const Padding(
                padding: EdgeInsets.all(8),
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: Color(0xFFEF9F27),
                ),
              )
            : const Icon(Icons.sync, size: 15, color: Color(0xFFAAAAAA)),
      ),
    );
  }

  // ---------- гость ----------

  /// Тело для гостя: карточка-приглашение и кнопка входа.
  Widget _buildGuestBody() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 6, 24, 80),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF1F1F1F)),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.cloud_outlined,
              size: 30,
              color: Color(0xFFEF9F27),
            ),
            const SizedBox(height: 10),
            const Text(
              'Общая история кабелей команды',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFFFAFAFA),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Выгружайте кабели и тесты в Hub, загружайте кабели команды. '
              'Без учётной записи приложение работает полностью.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF888888),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _openLogin,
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
          ],
        ),
      ),
    );
  }

  // ---------- участник ----------

  /// Тело участника: баннеры «нет связи» и конфликтов, команды, поиск,
  /// фильтры, каталог, подвал.
  Widget _buildMemberBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Баннер «нет связи» — статус последнего сеанса не ok.
        if (_sync.lastError.value != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFEF9F27).withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFEF9F27).withValues(alpha: 0.25),
                ),
              ),
              child: const Text(
                'Нет связи. Тесты копятся на телефоне и выгрузятся, '
                'когда связь появится.',
                style: TextStyle(
                  fontSize: 10,
                  color: Color(0xFFAAAAAA),
                  height: 1.5,
                ),
              ),
            ),
          ),
        // Конфликты атрибутов — разрешаются здесь (sync.md §4).
        if (_sync.conflicts.value.isNotEmpty) _buildConflictsBanner()!,
        // Команды
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'КОМАНДА',
                style: TextStyle(
                  fontSize: 10,
                  color: Color(0xFF666666),
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 8),
              if (_loadingTeams)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: CircularProgressIndicator(color: Color(0xFFEF9F27)),
                  ),
                )
              else if (_teams.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    _client.configured
                        ? 'Нет команд. Создать команду можно в веб-интерфейсе Hub.'
                        : 'Himo Hub не настроен: задайте HIMO_API_BASE_URL '
                              '(--dart-define-from-file=config/dev.json).',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF888888),
                      height: 1.5,
                    ),
                  ),
                )
              else
                ..._teams.map(_buildTeamRow),
            ],
          ),
        ),
        // Поиск
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 10),
          child: TextField(
            controller: _searchController,
            style: const TextStyle(color: Color(0xFFFAFAFA), fontSize: 12),
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              hintText: 'Поиск в каталоге по имени',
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
        ),
        // Фильтры
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
          child: Row(
            children: [
              _buildFilterChip('all', 'Все'),
              _buildFilterChip('xlr', 'XLR'),
              _buildFilterChip('jack_ts', 'Jack TS'),
              _buildFilterChip('jack_trs', 'Jack TRS'),
              _buildFilterChip('mine', 'Мои'),
              _buildFilterChip('archive', 'Архив'),
            ],
          ),
        ),
        // Каталог
        Expanded(
          child: RefreshIndicator(
            color: const Color(0xFFEF9F27),
            onRefresh: _doSync,
            child: _buildCatalog(),
          ),
        ),
        // Подвал
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 10, 24, 10),
          child: Text(
            'Команды, участники и приглашения — в веб-интерфейсе Hub',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              color: Color(0xFF666666),
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }

  /// Строка команды с ролью; выбор сохраняется и грузит каталог.
  Widget _buildTeamRow(Team team) {
    final selected = _selectedTeam?.id == team.id;
    return GestureDetector(
      onTap: () async {
        setState(() => _selectedTeam = team);
        await _auth.setTeamId(team.id);
        await _loadCatalog();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFFEF9F27).withValues(alpha: 0.08)
              : const Color(0xFF111111),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? const Color(0xFFEF9F27) : const Color(0xFF1F1F1F),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                team.name,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFFFAFAFA),
                ),
              ),
            ),
            Text(
              _roleLabel(team),
              style: const TextStyle(fontSize: 10, color: Color(0xFF666666)),
            ),
          ],
        ),
      ),
    );
  }

  /// Роль: «личное» / «владелец» / «участник».
  String _roleLabel(Team team) {
    if (team.isPersonal) return 'личное';
    return team.role == TeamRole.owner ? 'владелец' : 'участник';
  }

  /// Чип фильтра каталога.
  Widget _buildFilterChip(String key, String label) {
    final selected = _filter == key;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: () => setState(() => _filter = key),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFFEF9F27).withValues(alpha: 0.1)
                : const Color(0xFF111111),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? const Color(0xFFEF9F27).withValues(alpha: 0.45)
                  : const Color(0xFF1F1F1F),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
              color: selected
                  ? const Color(0xFFEF9F27)
                  : const Color(0xFFAAAAAA),
            ),
          ),
        ),
      ),
    );
  }

  /// Каталог: выбор команды / загрузка / пусто / список строк.
  Widget _buildCatalog() {
    if (_selectedTeam == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 40),
          Center(
            child: Text(
              'Выберите команду',
              style: TextStyle(fontSize: 11, color: Color(0xFF666666)),
            ),
          ),
        ],
      );
    }
    if (_loadingCatalog) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFFEF9F27)),
      );
    }
    final items = _visibleCatalog;
    if (items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        children: const [
          SizedBox(height: 24),
          Center(
            child: Text(
              'Здесь пока нет кабелей.\nВыгрузите кабель из его паспорта.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF666666),
                height: 1.5,
              ),
            ),
          ),
        ],
      );
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final c = items[i];
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: _buildCatalogRow(c),
        );
      },
    );
  }

  /// Строка кабеля каталога: цветовая метка, имя, тип, число тестов,
  /// ответственный, Health Score и кнопка «Загрузить».
  Widget _buildCatalogRow(Cable c) {
    final archived = c.archivedAt != null;
    final onPhone = _localTeamCableIds.contains(c.id);
    final score = c.healthScore;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1F1F1F)),
      ),
      child: Opacity(
        opacity: archived ? 0.6 : 1,
        child: Row(
          children: [
            Container(
              width: 3,
              height: 44,
              decoration: BoxDecoration(
                color: _parseColor(c.color),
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
                          c.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFFFAFAFA),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _typeTag(_typeLabel(c.cableType.toJson())),
                      if (archived) ...[
                        const SizedBox(width: 4),
                        _typeTag('архив'),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${c.testCount} ${_testsWord(c.testCount)} · '
                    '${_relativeDate(c.lastTestAt)}',
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF888888),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    'отв.: ${c.assignee?.userRef.nickname != null ? '@${c.assignee!.userRef.nickname}' : 'не назначен'}',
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
                  score == null ? '—' : '$score',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: _scoreColor(score),
                  ),
                ),
                const SizedBox(height: 5),
                if (onPhone)
                  const Text(
                    'на телефоне',
                    style: TextStyle(fontSize: 9, color: Color(0xFF97C459)),
                  )
                else
                  GestureDetector(
                    onTap: () => _openDownloadSheet(c),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF9F27).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: const Color(
                            0xFFEF9F27,
                          ).withValues(alpha: 0.45),
                        ),
                      ),
                      child: const Text(
                        'Загрузить',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFEF9F27),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Маленькая плашка-тег (тип кабеля, «архив»).
  Widget _typeTag(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 8, color: Color(0xFF666666)),
      ),
    );
  }

  /// Метка типа кабеля из строки API.
  String _typeLabel(String apiType) {
    switch (apiType) {
      case 'xlr':
        return 'XLR';
      case 'jack_trs':
        return 'TRS';
      case 'jack_ts':
        return 'TS';
      default:
        return apiType;
    }
  }

  /// Цвет Health Score (пороги 80/40).
  Color _scoreColor(int? score) {
    if (score == null) return const Color(0xFF666666);
    if (score >= 80) return const Color(0xFF97C459);
    if (score >= 40) return const Color(0xFFEF9F27);
    return const Color(0xFFE24B4A);
  }

  /// Цвет метки кабеля: API хранит hex без решётки ("639922").
  Color _parseColor(String hex) {
    final v = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    if (v == null) return const Color(0xFF666666);
    return Color(0xFF000000 | v);
  }

  /// Склонение «тест / теста / тестов».
  String _testsWord(int count) {
    if (count % 10 == 1 && count % 100 != 11) return 'тест';
    if (count % 10 >= 2 && count % 10 <= 4 && count % 100 ~/ 10 != 1) {
      return 'теста';
    }
    return 'тестов';
  }

  /// Относительное время последней синхронизации.
  String _lastSyncText(DateTime? t) {
    if (t == null) return 'ещё не было';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'только что';
    if (d.inMinutes < 60) return '${d.inMinutes} мин назад';
    if (d.inHours < 24) return '${d.inHours} ч назад';
    return '${t.day}.${t.month.toString().padLeft(2, '0')}';
  }

  /// Относительное время последнего теста кабеля.
  String _relativeDate(DateTime? t) {
    if (t == null) return 'тестов нет';
    final d = DateTime.now().difference(t);
    if (d.inHours < 1) return 'только что';
    if (d.inHours < 24) return '${d.inHours} ч назад';
    if (d.inDays == 1) return 'вчера';
    if (d.inDays < 7) return '${d.inDays} дн назад';
    if (d.inDays < 30) return 'неделю назад';
    return '${t.day}.${t.month}.${t.year}';
  }
}
