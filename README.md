# 紐試し · Himo

**ПАК «Химодамэси» (Himo)** — тестер аудиокабелей для музыкантов: прибор, мобильное приложение и веб-сервис.

Прибор спроектирован для измерения целостности проводников, CMRR и АЧХ и передачи результатов в приложение по Bluetooth. Пока приложение использует имитацию измерений. Оно выдаёт вердикт о состоянии кабеля, хранит историю проверок, паспорт кабеля и Health Score, объясняет результаты ИИ-комментариями. Веб-сервис **Himo Hub** позволяет команде вести общий парк кабелей и сохранять историю тестов при смене телефона или ответственного.

Целевая аудитория — музыканты, студии, концертные площадки и прокатные компании.

---

## Состав и статус

| Компонент            | Что делает                                                                  | Состояние                                                         |
| -------------------- | --------------------------------------------------------------------------- | ----------------------------------------------------------------- |
| Прибор               | Измеряет кабель, передаёт результаты в приложение по BLE                    | Реализация отложена ([ADR-013](docs/adr/013-device-postponed.md)) |
| Мобильное приложение | Тестирование, Health Score, паспорт, история, ИИ-комментарии, синхронизация | Работает на mock-данных прибора                                   |
| Himo Hub             | Команды, общая история кабелей, синхронизация, веб-интерфейс                | API и веб развёрнуты на [dev](https://dev.himo.hakoniwa.ru)        |

Схема компонентов и их связей — [docs/spec/architecture.md](docs/spec/architecture.md).

---

## Технический стек

| Часть                | Технологии                                                                                                              |
| -------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| Мобильное приложение | Flutter (Dart), Clean Architecture, Riverpod, SQLite (sqflite), flutter_blue_plus                                       |
| Himo Hub — сервер    | Go, gin, PostgreSQL (pgx, sqlc), миграции goose, контракт OpenAPI (oapi-codegen) — [ADR-015](docs/adr/015-hub-stack.md) |
| Himo Hub — веб       | SvelteKit (SPA), отдаётся тем же сервером                                                                               |
| ИИ-комментарии       | Приложение обращается к API Z.ai с моделью GLM-4.7-Flash. Прокси Hub запланирован в [ADR-018](docs/adr/018-insights-proxy.md) |
| Инфраструктура       | Docker Compose, nginx, Let's Encrypt, Gitea Actions — [ADR-017](docs/adr/017-deployment.md)                             |
| Прибор (заморожено)  | ESP32-S3, MCP3208, AD9833, INA128P; прошивка на Arduino framework, NimBLE-Arduino, ArduinoJson                          |

---

## Структура репозитория

```
himodameshi/
├── .gitea/                    # CI/CD, шаблон PR, CODEOWNERS
├── app/                       # Мобильное приложение (Flutter)
├── himo_api/                  # Сгенерированный Dart-клиент Hub
├── hub/                       # Go-сервер, Dockerfile, миграции и SQL
├── web/                       # Веб-интерфейс Hub (SvelteKit)
├── contracts/                 # Контракт REST API (OpenAPI)
├── deploy/                    # Серверный Compose и скрипт деплоя
├── firmware/                  # Прошивка ESP32-S3 — заморожено
├── hardware/                  # Схемы, BOM, даташиты компонентов — заморожено
├── docs/                      # Документация: спецификации, ADR
├── compose.yaml               # Локальный Hub с PostgreSQL
├── .pre-commit-config.yaml    # Проверки перед коммитом
├── CONTRIBUTING.md
├── README.md
└── STYLEGUIDE.md              # Стиль кода и документации
```

---

## Локальный запуск

### Мобильное приложение

Для запуска нужен Flutter SDK 3.41.6 (версия CI) и целевая среда Android или iOS.

```bash
cd app
flutter pub get
flutter run
```

Для запуска используются mock-данные прибора. Настройка подключения к Hub — в [app/README.md](app/README.md).

### Himo Hub

**Требования:** Docker с плагином Compose. Из корня репозитория запустите:

```bash
docker compose up --build
```

Compose соберёт Hub вместе с вебом и поднимет PostgreSQL. Hub дождётся готовности БД и применит миграции при старте. Отдельный `.env` для запуска не нужен: в `compose.yaml` заданы параметры локальной базы, доступной внутри сети Compose.

Откройте веб на [localhost:8080](http://localhost:8080), документацию API на [localhost:8080/docs](http://localhost:8080/docs), проверку приложения и БД на [localhost:8080/health](http://localhost:8080/health).

Для остановки используйте `docker compose down`. Данные PostgreSQL сохраняются в томе между запусками.

### Прошивка (заморожено)

Реализация прибора отложена ([ADR-013](docs/adr/013-device-postponed.md)). Для справки: прошивка собирается в VS Code с расширением PlatformIO, ESP32-S3 подключается по USB-C.

```bash
cd firmware
pio run --target upload
```

---

## Развёртывание

Himo Hub разворачивается на домашнем сервере: Docker Compose, nginx с сертификатами Let's Encrypt, автоматический деплой через Gitea Actions.

| Окружение | Адрес                                             | Обновляется                                              |
| --------- | ------------------------------------------------- | -------------------------------------------------------- |
| dev       | [dev.himo.hakoniwa.ru](https://dev.himo.hakoniwa.ru) | При изменениях Hub, веба, контракта или деплоя в ветке `dev` |
| prod      | [himo.hakoniwa.ru](https://himo.hakoniwa.ru)         | По тегу `hub/vX.Y.Z`. Первый релиз впереди                 |

Настройка сервера, ручной деплой, откат и просмотр логов описаны в [deploy/README.md](deploy/README.md). Обоснование инфраструктуры — в [ADR-017](docs/adr/017-deployment.md).

---

## API

Источник контракта — [contracts/openapi.yaml](contracts/openapi.yaml). Образ Hub раздаёт его по `/openapi.yaml` и показывает интерактивную справку Scalar на `/docs`. Маршруты ИИ-комментариев отмечены в справке как запланированные.

Запрос проверки Hub и базы возвращает `200 {"status":"ok"}`, если PostgreSQL доступен.

```bash
curl -i http://localhost:8080/health
```

Эта команда создаёт тестовую учётную запись в локальной базе.

```bash
curl -X POST http://localhost:8080/api/v1/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"nickname":"demo_user","password":"demo-password","client":"app"}'
```

Для запроса профиля подставьте `token` из ответа регистрации вместо `<токен>`.

```bash
curl http://localhost:8080/api/v1/me \
  -H 'Authorization: Bearer <токен>'
```

---

## Документация

| Документ                                                                 | Описание                                                                             |
| ------------------------------------------------------------------------ | ------------------------------------------------------------------------------------ |
| [CONTRIBUTING.md](./CONTRIBUTING.md)                                     | Правила работы с репозиторием: ветки, коммиты, PR, ревью, проверки, тесты            |
| [STYLEGUIDE.md](./STYLEGUIDE.md)                                         | Стайлгайд: язык, именование, комментарии, форматирование кода и документации         |
| [docs/spec/architecture.md](./docs/spec/architecture.md)                 | Техническая архитектура: компоненты, стек, развёртывание                             |
| [docs/spec/device/requirements.md](./docs/spec/device/requirements.md)   | Требования к прибору (DVC-N)                                                         |
| [docs/spec/device/ble-protocol.md](./docs/spec/device/ble-protocol.md)   | BLE-протокол v1.0 — контракт между прошивкой и приложением                           |
| [docs/spec/device/cmrr.md](./docs/spec/device/cmrr.md)                   | Требования к схеме CMRR: методика, калибровка, критерии готовности                   |
| [docs/spec/device/continuity.md](./docs/spec/device/continuity.md)       | Требования к тесту целостности: схема, алгоритм КЗ, калибровка, критерии             |
| [docs/spec/device/freq-response.md](./docs/spec/device/freq-response.md) | Требования к тесту АЧХ: пиковый детектор, алгоритм свипа, калибровка                 |
| [docs/spec/app/requirements.md](./docs/spec/app/requirements.md)         | Требования к мобильному приложению (APP-N)                                           |
| [docs/spec/app/health-score.md](./docs/spec/app/health-score.md)         | Алгоритм расчёта Health Score                                                        |
| [docs/spec/hub/requirements.md](./docs/spec/hub/requirements.md)         | Требования к веб-сервису Himo Hub (HUB-N)                                            |
| [docs/spec/glossary.md](./docs/spec/glossary.md)                         | Глоссарий терминов, сокращений и компонентов                                         |
| [docs/adr/](./docs/adr/README.md)                                        | Architecture Decision Records — почему принято то или иное решение; правила и индекс |

---

## Участники

Команда «Деловые колбаски». Работаем по Scrum: спринты и задачи ведутся в YouGile.

| Участник | Роль                                            |
| -------- | ----------------------------------------------- |
| Влад     | PM; бэкенд и БД Himo Hub; CI/CD; инфраструктура |
| Валера   | Мобильное приложение                            |
| Ваня     | UX/UI сайта Himo Hub                            |
| Даня     | Скрам-мастер                                    |

Как участвовать в разработке, логины в Gitea — в [CONTRIBUTING.md](./CONTRIBUTING.md).

---

_Название — игра слов: кимодамэси (肝試し, «испытание печени») — японская традиция проверки смелости в темноте. Слово кимо («печень») заменено на созвучное химо («шнурок»). Получается «испытание шнурка» — то есть кабеля._
