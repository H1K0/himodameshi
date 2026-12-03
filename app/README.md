# Himo для Android и iOS

Мобильное приложение ведёт каталог аудиокабелей, показывает историю измерений и Health Score и синхронизируется с Hub. Для разработки приложение по умолчанию использует mock-данные прибора.

## Запуск

Установите Flutter SDK 3.41.6 (версия CI) и настройте эмулятор или подключите устройство. Выполните команды из корня репозитория.

```bash
cd app
flutter pub get
flutter run
```

Для проверки входа и синхронизации скопируйте [шаблон](config/dev.example.json) в `app/config/dev.json` и укажите `HIMO_API_BASE_URL` (например, `https://dev.himo.hakoniwa.ru`). Запустите приложение с этим файлом из `app/`.

```bash
flutter run --dart-define-from-file=config/dev.json
```

Для отладки ИИ-комментариев приложение читает из того же файла `ZAI_API_KEY`. Локальный `dev.json` исключён из Git.

## Тесты

Запустите `flutter test` из `app/`. Dart-клиент Hub генерируется из [контракта OpenAPI](../contracts/openapi.yaml) и подключён как локальный пакет [himo_api/](../himo_api/).

Требования к приложению и архитектура описаны в [docs/spec/app/requirements.md](../docs/spec/app/requirements.md) и [docs/spec/architecture.md](../docs/spec/architecture.md).
