/// Тип кабеля. Определяет набор применимых тестов (CMRR — только для
/// балансных) и веса Health Score.
enum CableType { jackTs, jackTrs, xlr }

extension CableTypeExtension on CableType {
  /// Человекочитаемое имя типа: «Jack TS» / «Jack TRS» / «XLR».
  String get displayName {
    switch (this) {
      case CableType.jackTs:
        return 'Jack TS';
      case CableType.jackTrs:
        return 'Jack TRS';
      case CableType.xlr:
        return 'XLR';
    }
  }

  /// Ключ иконки для выбора painter-разъёма на экране тестирования.
  String get iconPath {
    // Пока возвращаем строку, позже заменим на иконки
    switch (this) {
      case CableType.jackTs:
        return 'ts';
      case CableType.jackTrs:
        return 'trs';
      case CableType.xlr:
        return 'xlr';
    }
  }

  /// true для балансных (XLR, Jack TRS): только у них есть CMRR.
  bool get supportsCmrr {
    switch (this) {
      case CableType.jackTs:
        return false;
      case CableType.jackTrs:
        return true;
      case CableType.xlr:
        return true;
    }
  }
}

/// Вид теста: целостность проводников, CMRR (помехозащищённость),
/// АЧХ (частотная характеристика).
enum TestType { continuity, cmrr, freqResponse }

extension TestTypeExtension on TestType {
  /// Русское название теста для UI.
  String get displayName {
    switch (this) {
      case TestType.continuity:
        return 'Целостность';
      case TestType.cmrr:
        return 'CMRR';
      case TestType.freqResponse:
        return 'АЧХ';
    }
  }

  /// Эталонная длительность теста, сек — для прогресса и оценки «~N сек».
  int get durationSeconds {
    switch (this) {
      case TestType.continuity:
        return 3;
      case TestType.cmrr:
        return 5;
      case TestType.freqResponse:
        return 12;
    }
  }
}
