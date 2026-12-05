import 'test_models.dart';

/// Входные данные для LLM-генератора комментария.
/// Группирует параметры по тестам — если тест не запускался,
/// соответствующее поле равно null.
class InsightInput {
  final CableType cableType;

  /// Итоговый Health Score 0–100; null — не рассчитан.
  final int? healthScore;

  /// Данные теста целостности; null — тест не запускался.
  final ContinuityInsight? continuity;

  /// Данные теста CMRR; null — тест не запускался.
  final CmrrInsight? cmrr;

  /// Данные теста АЧХ; null — тест не запускался.
  final FreqInsight? freq;

  const InsightInput({
    required this.cableType,
    this.healthScore,
    this.continuity,
    this.cmrr,
    this.freq,
  });
}

/// Данные теста целостности.
class ContinuityInsight {
  /// Минимальное сопротивление проводников, Ом.
  final double min;

  /// Максимальное сопротивление проводников, Ом.
  final double max;

  const ContinuityInsight({required this.min, required this.max});
}

/// Данные теста CMRR.
class CmrrInsight {
  /// Измеренный CMRR, дБ.
  final double valueDb;

  const CmrrInsight({required this.valueDb});
}

/// Данные теста АЧХ.
class FreqInsight {
  /// Пик |отклонения| в аудиодиапазоне, дБ.
  final double? peak;

  /// Среднеквадратичное отклонение (σ) в аудиодиапазоне, дБ.
  final double? sigma;

  /// true — сигнал пропадал (в данных сентинел −99 дБ).
  final bool noSignal;

  const FreqInsight({this.peak, this.sigma, this.noSignal = false});
}
