import 'package:flutter/material.dart';
import 'dart:convert';
import 'dart:ui';
import '/data/test_models.dart';
import '/data/database_helper.dart';
import '/data/auth_store.dart';
import '/data/sync/himo_client.dart';
import 'package:himo_api/himo_api.dart' hide Color, CableType;
import '/data/sync/sync_engine.dart';
import '/domain/freq_response_stats.dart';
import 'login_sheet.dart';
import 'testing_screen.dart';
import 'testing_results_screen.dart';

/// Паспорт кабеля: шапка с Health Score, динамика, показатели, история
/// проверок и карточка Hub.
class CablePassportScreen extends StatefulWidget {
  /// id кабеля в локальной БД.
  final String cableId;

  /// Возврат на предыдущий экран.
  final VoidCallback onBack;

  const CablePassportScreen({
    super.key,
    required this.cableId,
    required this.onBack,
  });

  @override
  State<CablePassportScreen> createState() => _CablePassportScreenState();
}

class _CablePassportScreenState extends State<CablePassportScreen> {
  /// Кабель с историей сессий из БД (getCableWithHistory).
  Map<String, dynamic>? _cableData;

  /// Идёт загрузка паспорта.
  bool _isLoading = true;

  /// Текст ошибки загрузки.
  String _error = '';
  String? _teamName; // имя команды, если кабель выгружен в Hub

  /// Имя кабеля (или «Загрузка...»).
  String get _cableName => _cableData?['name'] ?? 'Загрузка...';

  /// Тип кабеля строкой («xlr» и т.п.).
  String get _cableType => _cableData?['cable_type'] ?? 'unknown';

  /// Заметка кабеля.
  String get _cableNote => _cableData?['note'] ?? '';

  /// Health Score последней (новейшей) сессии.
  int get _healthScore {
    final history = _cableData?['history'] as List?;
    if (history != null && history.isNotEmpty) {
      return history.first['health_score'] ?? 0;
    }
    return 0;
  }

  /// Загружает паспорт при открытии.
  @override
  void initState() {
    super.initState();
    _loadCableData();
  }

  /// Кабель с историей из БД, затем имя команды для Hub-карточки.
  Future<void> _loadCableData() async {
    setState(() {
      _isLoading = true;
      _error = '';
    });
    try {
      final data = await DatabaseHelper().getCableWithHistory(widget.cableId);
      if (!mounted) return;
      setState(() {
        _cableData = data;
        _isLoading = false;
      });
      await _loadTeamName();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Ошибка загрузки: $e';
        _isLoading = false;
      });
    }
  }

  /// Имя команды для Hub-карточки (кабель выгружен — team_id задан).
  Future<void> _loadTeamName() async {
    final teamId = _cableData?['team_id'];
    if (teamId == null) {
      if (mounted) setState(() => _teamName = null);
      return;
    }
    final auth = AuthStore();
    await auth.load();
    if (!auth.isLoggedIn) {
      if (mounted) setState(() => _teamName = 'Команда в Hub');
      return;
    }
    final teams = await HimoClient().listTeams();
    final team = teams.any((t) => t.id == teamId)
        ? teams.firstWhere((t) => t.id == teamId)
        : null;
    if (mounted) setState(() => _teamName = team?.name ?? 'Команда в Hub');
  }

  /// Переименование (updateCable: для выгруженного кабеля станет dirty
  /// и уйдёт push-ом).
  Future<void> _saveName(String newName) async {
    if (newName.isEmpty || newName == _cableName) return;
    await DatabaseHelper().updateCable(widget.cableId, {'name': newName});
    _loadCableData();
  }

  /// Сохранение заметки и перезагрузка паспорта.
  Future<void> _saveNote(String newNote) async {
    await DatabaseHelper().updateCable(widget.cableId, {'note': newNote});
    _loadCableData();
  }

  /// Удаление кабеля из локальной БД и возврат назад.
  Future<void> _deleteCable() async {
    await DatabaseHelper().deleteCable(widget.cableId);
    if (!mounted) return;
    Navigator.pop(context);
  }

  /// Выгрузить кабель в Himo Hub (прототип cable-hub): выбрать команду
  /// (GET /api/v1/teams, TeamsApi из himo_api) и назначить team_id —
  /// кабель и его тесты уйдут на сервер при следующем push (sync.md §3.1).
  /// Без входа — сначала шит входа, после успеха шит выгрузки открывается
  /// снова.
  Future<void> _showUploadToTeamSheet() async {
    final auth = AuthStore();
    await auth.load();
    if (!auth.isLoggedIn) {
      if (!mounted) return;
      showHimoLoginSheet(
        context,
        onSuccess: () {
          if (mounted) _showUploadToTeamSheet();
        },
      );
      return;
    }
    final client = HimoClient();
    if (!client.configured) return;
    final teams = await client.listTeams();
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F0F0F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Выгрузить в Hub',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFFFAFAFA),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Выберите команду. Кабель будет принадлежать ей, '
                  'перенести его в другую команду нельзя.',
                  style: TextStyle(
                    fontSize: 10,
                    color: Color(0xFF888888),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                ...teams.map((t) => _teamTile(t, sheetCtx)),
                if (teams.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'Нет доступных команд',
                      style: TextStyle(fontSize: 12, color: Color(0xFF888888)),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Плитка команды в шите выгрузки: выбор → uploadCableToTeam и snack
  /// с итогом сеанса.
  Widget _teamTile(Team team, BuildContext sheetCtx) {
    final name = team.name;
    final isPersonal = team.isPersonal;
    return InkWell(
      onTap: () async {
        Navigator.pop(sheetCtx);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Выгружаем в Hub…'),
            backgroundColor: Color(0xFF1F1F1F),
          ),
        );
        final out = await HimoSync().uploadCableToTeam(widget.cableId, team.id);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              out.ok
                  ? 'Выгружено: ${out.cablesPushed} кабель, ${out.testsPushed} тестов'
                  : 'Выгрузка с ошибками: ${out.errors.length}',
            ),
            backgroundColor: const Color(0xFF1F1F1F),
          ),
        );
        _loadCableData();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF161616),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF2A2A2A)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFFFAFAFA),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isPersonal
                        ? 'личное пространство'
                        : (team.role == TeamRole.owner
                              ? 'владелец'
                              : 'участник'),
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF666666),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.cloud_upload_outlined,
              size: 18,
              color: Color(0xFFEF9F27),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Hub-карточка (прототип cable-hub) ----------

  /// Карточка статуса Hub: выгружен (имя команды, ответственный) или
  /// «только на телефоне» + кнопка «Выгрузить».
  Widget _buildHubCard() {
    final inHub = _cableData?['team_id'] != null;
    final assignee = _cableData?['assignee_id'];
    final iconColor = inHub ? const Color(0xFF97C459) : const Color(0xFF666666);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1F1F1F)),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_outlined, size: 16, color: iconColor),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  inHub ? (_teamName ?? 'Команда в Hub') : 'Только на телефоне',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: inHub
                        ? const Color(0xFFFAFAFA)
                        : const Color(0xFFAAAAAA),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  inHub
                      ? 'В Hub · ответственный: ${assignee != null ? 'назначен' : 'не назначен'}'
                      : 'В Hub не выгружен',
                  style: const TextStyle(fontSize: 9, color: Color(0xFF666666)),
                ),
              ],
            ),
          ),
          if (!inHub)
            GestureDetector(
              onTap: _showUploadToTeamSheet,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF9F27).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: const Color(0xFFEF9F27).withValues(alpha: 0.45),
                  ),
                ),
                child: const Text(
                  'Выгрузить',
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
    );
  }

  // ---------- «Поделиться» (прототип share-sheet) ----------

  /// Шит «Поделиться»: карточка-картинка и PDF-паспорт (пока заглушки).
  void _openShareSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F0F0F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        Widget option(
          IconData icon,
          String title,
          String subtitle,
          VoidCallback onTap,
        ) {
          return GestureDetector(
            onTap: () {
              Navigator.pop(sheetCtx);
              onTap();
            },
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
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1A1A),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF2A2A2A)),
                    ),
                    child: Icon(icon, size: 16, color: const Color(0xFFEF9F27)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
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
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF666666),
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

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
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
                const Text(
                  'Поделиться',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFFFAFAFA),
                  ),
                ),
                const SizedBox(height: 12),
                option(
                  Icons.image_outlined,
                  'Карточка кабеля',
                  'Картинка',
                  () => _shareStub('Карточка кабеля (в разработке)'),
                ),
                option(
                  Icons.picture_as_pdf_outlined,
                  'Паспорт кабеля',
                  '${_cableName.replaceAll(' ', '-')}_passport.pdf',
                  () => _shareStub('Паспорт кабеля (в разработке)'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Snack-заглушка для нереализованных пунктов шита.
  void _shareStub(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1F1F1F),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ---------- форматирование ----------

  /// «12 фев» из unix-секунд.
  String _shortDate(dynamic ts) {
    final int? seconds = ts is int ? ts : int.tryParse(ts?.toString() ?? '');
    if (seconds == null || seconds == 0) return '—';
    final d = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    const months = [
      'янв',
      'фев',
      'мар',
      'апр',
      'мая',
      'июн',
      'июл',
      'авг',
      'сен',
      'окт',
      'ноя',
      'дек',
    ];
    return '${d.day} ${months[d.month - 1]}';
  }

  /// «Сегодня · 14:32» / «Вчера · 09:10» / «2 апреля».
  String _sessionDate(dynamic ts) {
    final int? seconds = ts is int ? ts : int.tryParse(ts?.toString() ?? '');
    if (seconds == null || seconds == 0) return '—';
    final d = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    final now = DateTime.now();
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(d.year, d.month, d.day);
    if (date == today) return 'Сегодня · $hh:$mm';
    if (date == today.subtract(const Duration(days: 1))) {
      return 'Вчера · $hh:$mm';
    }
    const months = [
      'января',
      'февраля',
      'марта',
      'апреля',
      'мая',
      'июня',
      'июля',
      'августа',
      'сентября',
      'октября',
      'ноября',
      'декабря',
    ];
    return '${d.day} ${months[d.month - 1]}';
  }

  /// Последняя сессия (новейшая) или null.
  Map<String, dynamic>? get _lastSession {
    final history = _cableData?['history'] as List?;
    if (history == null || history.isEmpty) return null;
    return history.first as Map<String, dynamic>;
  }

  /// CMRR последней сессии, дБ (или null).
  double? get _lastCmrrDb {
    final cmrr = _lastSession?['cmrr'] as Map<String, dynamic>?;
    if (cmrr == null) return null;
    return (cmrr['value_db'] as num?)?.toDouble();
  }

  /// Спад АЧХ на 20 кГц последней сессии, дБ (или null).
  String? get _lastFreqAt20khz {
    final s = _lastSession;
    return s == null ? null : _freqAt20khz(s);
  }

  /// Спад АЧХ на 20 кГц для конкретной сессии из истории, дБ (или null).
  String? _freqAt20khz(Map<String, dynamic> session) {
    final freq = session['freq_response'] as Map<String, dynamic>?;
    if (freq == null) return null;
    final pointsRaw = freq['points'];
    if (pointsRaw == null) return null;
    try {
      final decoded = jsonDecode(pointsRaw.toString());
      if (decoded is! List || decoded.length < 30) return null;
      final values = decoded.map((e) => (e as num).toDouble()).toList();
      final v = FreqMetrics.fromValues(values).valueAt20khz;
      return v == '—' ? null : v.replaceAll('-', '−');
    } catch (_) {
      return null;
    }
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

  /// Шит переименования кабеля.
  void _openRenameSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F0F0F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final TextEditingController controller = TextEditingController(
          text: _cableName,
        );
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF2A2A2A),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Переименовать',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFFFAFAFA),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                style: const TextStyle(color: Color(0xFFFAFAFA)),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFF111111),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFF1F1F1F)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFF1F1F1F)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFFEF9F27)),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    _saveName(controller.text.trim());
                    Navigator.pop(context);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF9F27),
                    foregroundColor: const Color(0xFF2A1A00),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Сохранить',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Шит редактирования заметки.
  void _openNoteSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F0F0F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final TextEditingController controller = TextEditingController(
          text: _cableNote,
        );
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF2A2A2A),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Изменить заметку',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFFFAFAFA),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                style: const TextStyle(color: Color(0xFFFAFAFA)),
                maxLines: 3,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFF111111),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFF1F1F1F)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFF1F1F1F)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFFEF9F27)),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    _saveNote(controller.text.trim());
                    Navigator.pop(context);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF9F27),
                    foregroundColor: const Color(0xFF2A1A00),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Сохранить',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Диалог подтверждения удаления кабеля.
  void _showDeleteDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return Dialog(
          backgroundColor: const Color(0xFF141414),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFF2A2A2A)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE24B4A).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: const Color(0xFFE24B4A).withValues(alpha: 0.4),
                    ),
                  ),
                  child: const Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: Color(0xFFE24B4A),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Удалить «$_cableName»?',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFFFAFAFA),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Все проверки и история динамики будут удалены.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: Color(0xFF888888)),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          side: const BorderSide(color: Color(0xFF2A2A2A)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text(
                          'Отмена',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFFAAAAAA),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          _deleteCable();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE24B4A),
                          foregroundColor: const Color(0xFF2A0606),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text(
                          'Удалить',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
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
      },
    );
  }

  /// Карточка пинов разъёма: имена контактов и демо-статусы по типу
  /// кабеля (ок/тревога/ошибка).
  Widget _buildPinsCard() {
    List<Map<String, dynamic>> pins = [];
    final typeStr = _cableType.toLowerCase();

    if (typeStr == 'xlr') {
      pins = [
        {'name': '1', 'status': 'ok'},
        {'name': '2', 'status': 'warning'},
        {'name': '3', 'status': 'ok'},
      ];
    } else if (typeStr == 'jack_trs') {
      pins = [
        {'name': 'T', 'status': 'ok'},
        {'name': 'R', 'status': 'fail'},
        {'name': 'S', 'status': 'warning'},
      ];
    } else {
      pins = [
        {'name': 'T', 'status': 'ok'},
        {'name': 'S', 'status': 'ok'},
      ];
    }

    Color getPinColor(String status) {
      switch (status) {
        case 'ok':
          return const Color(0xFF97C459);
        case 'warning':
          return const Color(0xFFEF9F27);
        case 'fail':
          return const Color(0xFFE24B4A);
        default:
          return const Color(0xFF666666);
      }
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1F1F1F)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ПИНЫ',
            style: TextStyle(fontSize: 8, color: Color(0xFF666666)),
          ),
          const SizedBox(height: 7),
          Row(
            mainAxisAlignment: MainAxisAlignment.start,
            children: pins.map((pin) {
              return Padding(
                padding: const EdgeInsets.only(right: 5),
                child: Column(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: getPinColor(pin['status']),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      pin['name'],
                      style: const TextStyle(
                        fontSize: 7,
                        color: Color(0xFF555555),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  /// Строка БД → CableType (неизвестное — xlr).
  CableType _getCableTypeFromString(String type) {
    switch (type.toLowerCase()) {
      case 'xlr':
        return CableType.xlr;
      case 'jack_trs':
        return CableType.jackTrs;
      case 'jack_ts':
        return CableType.jackTs;
      default:
        return CableType.xlr;
    }
  }

  /// История Health Score от старых к новым — для графика динамики.
  List<int> get _healthScoreHistory {
    final history = _cableData?['history'] as List?;
    if (history == null || history.isEmpty) return [];

    final scores = history
        .where((s) => s['health_score'] != null)
        .map((s) => s['health_score'] as int)
        .toList()
        .reversed
        .toList();

    return scores;
  }

  /// Разметка: спиннер / ошибка / паспорт (шапка, кнопки, Hub-карточка,
  /// динамика, показатели, история).
  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: const Color(0xFF0A0A0A),
        appBar: AppBar(backgroundColor: const Color(0xFF0A0A0A), elevation: 0),
        body: const Center(
          child: CircularProgressIndicator(color: Color(0xFFEF9F27)),
        ),
      );
    }

    if (_error.isNotEmpty) {
      return Scaffold(
        backgroundColor: const Color(0xFF0A0A0A),
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Color(0xFF888888)),
            onPressed: widget.onBack,
          ),
          backgroundColor: const Color(0xFF0A0A0A),
          elevation: 0,
        ),
        body: Center(
          child: Text(_error, style: const TextStyle(color: Color(0xFFE24B4A))),
        ),
      );
    }

    Color getScoreColor() {
      if (_healthScore >= 80) return const Color(0xFF639922);
      if (_healthScore >= 50) return const Color(0xFFEF9F27);
      return const Color(0xFFE24B4A);
    }

    final history = _cableData?['history'] as List? ?? [];

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF888888)),
          onPressed: widget.onBack,
        ),
        title: const Text('Кабель', style: TextStyle(color: Color(0xFFFAFAFA))),
        backgroundColor: const Color(0xFF0A0A0A),
        elevation: 0,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz, color: Color(0xFF888888)),
            color: const Color(0xFF141414),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Color(0xFF2A2A2A)),
            ),
            offset: const Offset(0, 45),
            onSelected: (String result) {
              switch (result) {
                case 'rename':
                  _openRenameSheet();
                  break;
                case 'note':
                  _openNoteSheet();
                  break;
                case 'delete':
                  _showDeleteDialog();
                  break;
              }
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(
                value: 'rename',
                child: Row(
                  children: [
                    Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: Color(0xFFAAAAAA),
                    ),
                    SizedBox(width: 12),
                    Text(
                      'Переименовать',
                      style: TextStyle(fontSize: 14, color: Color(0xFFE8E8E8)),
                    ),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'note',
                child: Row(
                  children: [
                    Icon(
                      Icons.note_add_outlined,
                      size: 18,
                      color: Color(0xFFAAAAAA),
                    ),
                    SizedBox(width: 12),
                    Text(
                      'Изменить заметку',
                      style: TextStyle(fontSize: 14, color: Color(0xFFE8E8E8)),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(color: Color(0xFF2A2A2A)),
              const PopupMenuItem<String>(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(
                      Icons.delete_outline,
                      size: 18,
                      color: Color(0xFFE24B4A),
                    ),
                    SizedBox(width: 12),
                    Text(
                      'Удалить кабель',
                      style: TextStyle(fontSize: 14, color: Color(0xFFE24B4A)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 80),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 4,
                    height: 50,
                    decoration: BoxDecoration(
                      color: getScoreColor(),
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
                            Text(
                              _cableName,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFFFAFAFA),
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
                                _cableType.toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 8,
                                  color: Color(0xFF666666),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Добавлен ${_shortDate(_cableData?['created_at'])} · '
                          '${(_cableData?['history'] as List?)?.length ?? 0} '
                          '${_getChecksWord((_cableData?['history'] as List?)?.length ?? 0)}',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF888888),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _cableNote.isEmpty ? '' : '«$_cableNote»',
                          style: const TextStyle(
                            fontSize: 10,
                            fontStyle: FontStyle.italic,
                            color: Color(0xFF888888),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      Text(
                        '$_healthScore',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFFAFAFA),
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

            // Кнопки
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 6),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => TestingScreen(
                              preselectedCableType: _getCableTypeFromString(
                                _cableType,
                              ),
                              typeLocked:
                                  (_cableData?['history'] as List?)
                                      ?.isNotEmpty ??
                                  false,
                              onBack: () => Navigator.pop(context),
                            ),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFEF9F27),
                        foregroundColor: const Color(0xFF2A1A00),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Перепроверить',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _openShareSheet,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        side: const BorderSide(color: Color(0xFF2A2A2A)),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Поделиться',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFAAAAAA),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Карточка Hub (выгружен / только на телефоне)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 6),
              child: _buildHubCard(),
            ),

            // Динамика Health Score
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'ДИНАМИКА HEALTH SCORE',
                    style: TextStyle(
                      fontSize: 10,
                      color: Color(0xFF666666),
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111111),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF1F1F1F)),
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      height: 90,
                      child: CustomPaint(
                        painter: _HealthScoreGraphPainter(
                          history: _healthScoreHistory,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Показатели
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'ПОКАЗАТЕЛИ',
                    style: TextStyle(
                      fontSize: 10,
                      color: Color(0xFF666666),
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: _buildPinsCard()),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildMetricCard(
                          title: 'CMRR',
                          value: _lastCmrrDb == null
                              ? '—'
                              : _lastCmrrDb!.toStringAsFixed(0),
                          unit: 'дБ',
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildMetricCard(
                          title: 'АЧХ · 20 кГц',
                          value: _lastFreqAt20khz ?? '—',
                          unit: 'дБ',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // История проверок
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 80),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'ИСТОРИЯ ПРОВЕРОК',
                    style: TextStyle(
                      fontSize: 10,
                      color: Color(0xFF666666),
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (history.isEmpty)
                    const Text(
                      'Нет истории проверок',
                      style: TextStyle(fontSize: 12, color: Color(0xFF888888)),
                    )
                  else
                    ...history.map((item) {
                      final score = item['health_score'] as int? ?? 0;
                      final sessionId = item['session_id'];
                      final cmrr = item['cmrr'] != null
                          ? ((item['cmrr']['value_db'] as num?)?.toDouble())
                          : null;
                      final freqAt20 = _freqAt20khz(item);

                      final metrics = [
                        if (cmrr != null) 'CMRR ${cmrr.toStringAsFixed(0)} дБ',
                        if (freqAt20 != null) '$freqAt20 дБ',
                      ].join(' · ');

                      return GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => TestingResultsScreen(
                                sessionId: sessionId,
                                selectedTests: const [],
                              ),
                            ),
                          );
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 5),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF111111),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF1F1F1F)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: _getScoreColor(
                                    score,
                                  ).withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: _getScoreColor(
                                      score,
                                    ).withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    '$score',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w500,
                                      color: _getScoreColor(score),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _sessionDate(item['started_at']),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: Color(0xFFFAFAFA),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      metrics.isEmpty ? 'Проверка' : metrics,
                                      style: const TextStyle(
                                        fontSize: 9,
                                        color: Color(0xFF666666),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right,
                                size: 16,
                                color: Color(0xFF444444),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Карточка показателя: подпись, значение, единица.
  Widget _buildMetricCard({
    required String title,
    required String value,
    required String unit,
  }) {
    return Container(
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
            title,
            style: const TextStyle(fontSize: 8, color: Color(0xFF666666)),
          ),
          const SizedBox(height: 2),
          RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFFFAFAFA),
                  ),
                ),
                TextSpan(
                  text: ' $unit',
                  style: const TextStyle(fontSize: 9, color: Color(0xFF888888)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Цвет балла (пороги 80/50).
  Color _getScoreColor(int score) {
    if (score >= 80) return const Color(0xFF97C459);
    if (score >= 50) return const Color(0xFFEF9F27);
    return const Color(0xFFE24B4A);
  }
}

/// График динамики Health Score: сетка 100/80/60, линия и точки;
/// последняя точка — зелёная.
class _HealthScoreGraphPainter extends CustomPainter {
  final List<int> history;

  _HealthScoreGraphPainter({required this.history});

  /// Рисует сетку с подписями, линию истории и точки.
  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;

    // Сетка
    final gridPaint = Paint()
      ..color = const Color(0xFF1A1A1A)
      ..strokeWidth = 0.5
      ..style = PaintingStyle.stroke;

    // Горизонтальные линии (100, 80, 60)
    canvas.drawLine(Offset(0, 20), Offset(width, 20), gridPaint);
    canvas.drawLine(Offset(0, 50), Offset(width, 50), gridPaint);
    canvas.drawLine(Offset(0, 80), Offset(width, 80), gridPaint);

    // Тексты меток
    final paragraphBuilder100 = ParagraphBuilder(
      ParagraphStyle(textAlign: TextAlign.end),
    );
    paragraphBuilder100.addText('100');
    final paragraph100 = paragraphBuilder100.build()
      ..layout(const ParagraphConstraints(width: 30));
    canvas.drawParagraph(paragraph100, Offset(22 - 30, 20 - 6));

    final paragraphBuilder80 = ParagraphBuilder(
      ParagraphStyle(textAlign: TextAlign.end),
    );
    paragraphBuilder80.addText('80');
    final paragraph80 = paragraphBuilder80.build()
      ..layout(const ParagraphConstraints(width: 30));
    canvas.drawParagraph(paragraph80, Offset(22 - 30, 50 - 6));

    final paragraphBuilder60 = ParagraphBuilder(
      ParagraphStyle(textAlign: TextAlign.end),
    );
    paragraphBuilder60.addText('60');
    final paragraph60 = paragraphBuilder60.build()
      ..layout(const ParagraphConstraints(width: 30));
    canvas.drawParagraph(paragraph60, Offset(22 - 30, 80 - 6));

    // Рисуем график
    if (history.isEmpty) return;

    final graphPaint = Paint()
      ..color = const Color(0xFFEF9F27)
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final pointPaint = Paint()
      ..color = const Color(0xFF0A0A0A)
      ..style = PaintingStyle.fill;

    // Если точка всего одна, ставим ее по центру
    final int count = history.length;
    final double stepX = count > 1 ? (width - 50) / (count - 1) : 0;
    final List<Offset> points = [];

    for (int i = 0; i < count; i++) {
      final double x = count > 1 ? 50 + i * stepX : width / 2;
      // Значения от 100 до 0 (но на графике ограничиваем диапазоном 20-80px)
      final double y = 20 + (100 - history[i]) / 100 * 60;
      points.add(Offset(x, y.clamp(20, 80)));
    }

    // Рисуем линию (только если точек больше 1)
    if (points.length > 1) {
      final path = Path();
      path.moveTo(points[0].dx, points[0].dy);
      for (int i = 1; i < points.length; i++) {
        path.lineTo(points[i].dx, points[i].dy);
      }
      canvas.drawPath(path, graphPaint);
    }

    // Рисуем точки
    for (int i = 0; i < points.length; i++) {
      final isLast = i == points.length - 1;
      canvas.drawCircle(points[i], 4, pointPaint);
      canvas.drawCircle(
        points[i],
        4,
        Paint()
          ..color = isLast ? const Color(0xFF97C459) : const Color(0xFFEF9F27)
          ..strokeWidth = 1.6
          ..style = PaintingStyle.stroke,
      );
    }
  }

  /// Перерисовка при смене истории.
  @override
  bool shouldRepaint(covariant _HealthScoreGraphPainter oldDelegate) =>
      oldDelegate.history != history;
}
