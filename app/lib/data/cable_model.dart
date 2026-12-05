import 'dart:ui';

/// Простая модель кабеля для карточек UI (тип, статус, CMRR).
class CableModel {
  final String id;
  final String name;
  final String cableType;
  final String status;
  final double cmrrDb;

  CableModel({
    required this.id,
    required this.name,
    required this.cableType,
    required this.status,
    required this.cmrrDb,
  });

  /// Цвет по статусу: excellent — зелёный, ok — оранжевый, fail — красный.
  Color get statusColor {
    switch (status) {
      case 'excellent':
        return const Color(0xFF639922);
      case 'ok':
        return const Color(0xFFEF9F27);
      case 'fail':
        return const Color(0xFFE24B4A);
      default:
        return const Color(0xFF888888);
    }
  }

  /// Заголовок карточки: «Имя · ТИП».
  String get displayName => '$name · ${cableType.toUpperCase()}';

  /// Подпись карточки: «cmrr N дБ».
  String get displaySubtitle => 'cmrr $cmrrDb дБ';
}
