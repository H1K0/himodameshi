import 'package:flutter/material.dart';

import '/data/auth_store.dart';

/// Нижний шит входа в Himo Hub (прототип «screen-hub» → login-sheet).
///
/// Общий для экранов Hub и Настройки: и там, и там есть «Войти в Hub».
/// Вход/регистрация — POST /api/v1/auth/login|register с client:"app"
/// (ADR-022), ошибки RFC 9457 превращаются в человекочитаемый текст
/// внутри `AuthStore.login/register` (null — успех).
Future<void> showHimoLoginSheet(
  BuildContext context, {
  VoidCallback? onSuccess,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF0F0F0F),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) => _LoginSheet(onSuccess: onSuccess),
  );
}

/// Содержимое шита входа: поля «Ник»/«Пароль», кнопки входа и регистрации.
class _LoginSheet extends StatefulWidget {
  /// Вызывается после успешного входа/регистрации (обновить экран).
  final VoidCallback? onSuccess;

  const _LoginSheet({this.onSuccess});

  @override
  State<_LoginSheet> createState() => _LoginSheetState();
}

/// Состояние шита: контроллеры полей, индикатор запроса и текст ошибки.
class _LoginSheetState extends State<_LoginSheet> {
  /// Контроллер поля ника.
  final TextEditingController _nickController = TextEditingController();

  /// Контроллер поля пароля.
  final TextEditingController _passwordController = TextEditingController();

  /// Хранилище сеанса (singleton).
  final AuthStore _auth = AuthStore();

  /// true во время запроса — кнопки заблокированы.
  bool _busy = false;

  /// Текст последней ошибки входа/регистрации.
  String? _error;

  /// Освобождает контроллеры полей.
  @override
  void dispose() {
    _nickController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Валидирует поля и вызывает login/register в AuthStore; при ошибке
  /// показывает её в шите, при успехе закрывает шит и зовёт onSuccess.
  Future<void> _submit({required bool register}) async {
    final nick = _nickController.text.trim();
    final password = _passwordController.text;
    if (nick.isEmpty || password.isEmpty) {
      setState(() => _error = 'Введите ник и пароль');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = register
        ? await _auth.register(nick, password)
        : await _auth.login(nick, password);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    Navigator.of(context).pop();
    widget.onSuccess?.call();
  }

  /// Разметка шита: ручка, заголовок, поля, ошибка, кнопки, приписка.
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        18 + MediaQuery.of(context).viewInsets.bottom,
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
          const Text(
            'Вход в Himo Hub',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: Color(0xFFFAFAFA),
            ),
          ),
          const SizedBox(height: 12),
          _field(_nickController, 'Ник'),
          const SizedBox(height: 10),
          _field(_passwordController, 'Пароль', obscure: true),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(fontSize: 10, color: Color(0xFFE24B4A)),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _busy ? null : () => _submit(register: false),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF9F27),
                foregroundColor: const Color(0xFF2A1A00),
                disabledBackgroundColor: const Color(0xFF2A2A2A),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF2A1A00),
                      ),
                    )
                  : const Text(
                      'Войти',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _busy ? null : () => _submit(register: true),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                side: const BorderSide(color: Color(0xFF2A2A2A)),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'Регистрация',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFFAAAAAA),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Без учётной записи приложение работает полностью — '
            'синхронизация с командой выключена.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, color: Color(0xFF666666)),
          ),
        ],
      ),
    );
  }

  /// Тёмное поле ввода с подписью; obscure — для пароля.
  Widget _field(
    TextEditingController controller,
    String label, {
    bool obscure = false,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      autofocus: !obscure,
      style: const TextStyle(color: Color(0xFFFAFAFA), fontSize: 12),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Color(0xFF888888)),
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
    );
  }
}
