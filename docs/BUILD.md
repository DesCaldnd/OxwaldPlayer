# Сборка OxwaldPlayer

## Локальная сборка

1. Окружение: Flutter stable, JDK 17, Android SDK + NDK 28.2.13676358, CMake 3.22.1, Python 3
   (для моделей). В dev-контейнере всё подключается через `. /opt/sdk/env.sh`.
2. Модели Essentia (скачиваются, проверяются по sha256, сжимаются в `app/assets/models/`):
   `tool/fetch_models.sh` (кэш: `MODELS_CACHE`, venv: `ML_VENV`).
3. Нативное ядро (C++): `tool/build_native.sh` — host + Android ABI; `--host` или `--android arm64-v8a`.
   Gradle также собирает `native/` через CMake при сборке APK.
4. Релизная сборка: `tool/build_release.sh`. Переменные: `BUILD_NAME` (versionName),
   `BUILD_NUMBER` (versionCode, по умолчанию число коммитов). Скрипт собирает универсальный и
   split-per-abi APK, проверяет `apksigner verify` и копирует результат в `dist/`
   (`app-release.apk`, `app-arm64-v8a-release.apk`, `app-armeabi-v7a-release.apk`, ...).
   Исходные файлы также лежат в `app/build/app/outputs/flutter-apk/`.
5. AAB: `cd app && flutter build appbundle --release` -> `app/build/app/outputs/bundle/release/`.

## Вендорный just_audio (FFmpeg)

`third_party/just_audio` — копия just_audio 0.10.6 с патчем: ExoPlayer получает extension-рендерер
(`org.jellyfin.media3:media3-ffmpeg-decoder`, +~1.4 МБ на ABI) и Media3 1.5.0. Подключён через
`dependency_overrides` в корневом `pubspec.yaml`; детали, обновление и ограничения (нет демультиплексоров
APE/WV/WMA/TTA/AIFF/DSD) — в `third_party/just_audio/PATCH.md`.

## Подпись

Создайте ключ один раз и храните его **вне репозитория**:

```
keytool -genkeypair -v -keystore ~/keys/oxwald-release.jks -alias oxwald \
  -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=OxwaldPlayer"
```

`app/android/key.properties` (в `.gitignore`, не коммитить):

```
storeFile=/home/me/keys/oxwald-release.jks
storePassword=...
keyAlias=oxwald
keyPassword=...
```

Без `key.properties` Gradle подпишет debug-ключом, а `build_release.sh` откажется собирать.
Проверка подписи вручную: `apksigner verify --print-certs dist/app-release.apk` (должно быть `CN=OxwaldPlayer`).
Потеря ключа = невозможность обновить установленное приложение: делайте резервную копию.

## Тесты и покрытие

- Все пакеты и приложение: `tool/coverage.sh`; один пакет: `tool/coverage.sh packages/core`, `tool/coverage.sh app`.
- Статический анализ: `flutter analyze` (из корня workspace).
- Цель: >= 90% строк в пакетах, >= 80% в `app`.

## Ручной релиз через GitHub Actions

Workflow `.github/workflows/release.yml` запускается **только вручную** (экономия минут Actions):
GitHub -> Actions -> Release -> Run workflow, поле `tag` вида `v1.3.0` (это versionName;
versionCode = номер запуска `github.run_number`). Workflow скачивает модели, собирает подписанные
APK (universal + split) и AAB, проверяет подпись и публикует GitHub Release.

Секреты репозитория (Settings -> Secrets and variables -> Actions):

| Секрет | Содержимое |
| --- | --- |
| `KEYSTORE_BASE64` | `base64 -w0 oxwald-release.jks` |
| `KEYSTORE_PASSWORD` | пароль хранилища |
| `KEY_ALIAS` | алиас ключа (`oxwald`) |
| `KEY_PASSWORD` | пароль ключа |

## Проверка обновлений

Приложение раз в 24 ч обращается к `https://api.github.com/repos/DesCaldnd/OxwaldPlayer/releases/latest`
(единственное сетевое обращение; отключается в настройках). Пока репозиторий приватный, запрос без токена
вернёт 404 — это трактуется как «нет информации». Для публичного зеркала JSON релиза задайте
`--dart-define=UPDATE_FEED_URL=https://.../latest.json` (формат как у GitHub Releases API).
