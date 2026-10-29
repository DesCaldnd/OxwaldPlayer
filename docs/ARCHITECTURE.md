# Архитектура OxwaldPlayer

Монорепо на Dart pub workspace (корневой `pubspec.yaml`). Flutter 3.47, Dart 3.13.
Всё платформенное — за интерфейсами из `core`, чтобы логику можно было тестировать
на хосте без Android.

```
app/                    Flutter-приложение (UI, DI через Riverpod, go_router)
packages/
  core/                 чистый Dart: модели, интерфейсы, утилиты (без Flutter)
  data/                 drift (SQLite): схема из ТЗ §12, DAO, миграции
  library/              скан, ключ файла, классификатор книг, теги, M3U8, плейлисты
  player/               очередь, рандом, режимы, таймер, скорость, движок воспроизведения
  ml/                   FFI к C++ (native/), ONNX-эмбеддер, kNN, ранжирование, FM-модель
  context/              время/тип дня/сезон/погода/место/вывод звука
  stats/                засчитанные прослушивания, агрегаты статистики, перенос данных
  platform/             Flutter-плагин (Kotlin): аудиофокус, MediaStore, эквалайзер,
                        createWriteRequest, устройство вывода, декодирование PCM для ML
native/                 C++ (CMake): мел-спектрограмма, kNN, факторизационная машина
tool/                   скрипты сборки/подписи/загрузки моделей
docs/                   ТЗ-план, дизайн (docs/design), отчёты
```

Зависимости (стрелка = «зависит от»):
`app → {player, library, ml, context, stats, data, platform} → core`;
`library, stats, player → data → core`. `core` не зависит ни от чего.

## Правила кода
- Чистая логика — чистый Dart в пакетах, без `dart:io` где возможно (файловая
  система — через интерфейс `FileSystemPort`).
- Время — через `Clock` из `core` (в тестах фиксированное).
- Случайность — через передаваемый `Random(seed)` (детерминированные тесты).
- Тесты обязательны для всего кода: unit для логики, widget/golden-free тесты для UI,
  JUnit для Kotlin, C++ — через dart:ffi на хосте + собственный C++ тест-раннер.
  Цель покрытия: ≥ 90% строк в пакетах, ≥ 80% в `app`.
- `flutter analyze` без предупреждений; `very_good_analysis`-подобные правила в
  `analysis_options.yaml`.
- Строки UI — только через l10n (ARB, ru + en).

## Сборка
Без GitHub Actions. `tool/build_release.sh` собирает `flutter build apk --release --split-per-abi`
и универсальный APK локально, подписывает release-ключом из `android/key.properties`
(вне git), проверяет `apksigner verify --print-certs`. `.github/workflows/release.yml` —
только `workflow_dispatch`.
