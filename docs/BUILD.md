# Сборка OxwaldPlayer

## Локальная сборка

1. Окружение: Flutter stable, JDK 17, Android SDK + NDK 28.2.13676358, CMake 3.22.1, Python 3
   (для моделей). В dev-контейнере всё подключается через `. /opt/sdk/env.sh`.
2. Модели Essentia (скачиваются, проверяются по sha256, сжимаются в `app/assets/models/`):
   `tool/fetch_models.sh` (кэш: `MODELS_CACHE`, venv: `ML_VENV`). Для воспроизводимой
   релизной сборки `python3 -B tool/ml/restore_release_models.py` восстанавливает
   проверенные преобразованные модели из закреплённого публичного коммита.
   Скрипт сверяет манифест, происхождение, размеры и SHA-256 всех моделей.
3. Нативное ядро (C++): `tool/build_native.sh` — host + Android ABI; `--host` или `--android arm64-v8a`.
   Gradle также собирает `native/` через CMake при сборке APK.
4. Релизная сборка: `tool/build_release.sh`. Переменные: `BUILD_NAME` (versionName),
   `BUILD_NUMBER` (versionCode, по умолчанию число коммитов). Скрипт собирает универсальный и
   split-per-abi APK, проверяет `apksigner verify` и копирует результат в `dist/`
   (`app-release.apk`, `app-arm64-v8a-release.apk`, `app-armeabi-v7a-release.apk`, ...).
   Исходные файлы также лежат в `app/build/app/outputs/flutter-apk/`.
5. AAB: `cd app && flutter build appbundle --release` -> `app/build/app/outputs/bundle/release/`.

## Вендорный just_audio и FFmpeg

`third_party/just_audio` — копия just_audio 0.10.6 с Media3 1.5.0 и
FFmpeg-рендерером. Gradle загружает закреплённые исходники из GitHub и
собирает динамические библиотеки FFmpeg через NDK. Для первой сборки нужны
доступ к GitHub, Git, Bash и GNU Make. По умолчанию
FFmpeg собирается в четыре потока. Параметр `OXWALD_FFMPEG_JOBS` меняет
число потоков сборки. Точный набор декодеров и исходники описаны в
[патче](../third_party/just_audio/PATCH.md) и
[уведомлениях](../THIRD_PARTY_NOTICES.md).

## Подпись

Создайте ключ один раз и храните его **вне репозитория**:

```
keytool -genkeypair -v -keystore ~/keys/oxwald-release.jks -alias oxwald \
  -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=OxwaldPlayer"
```

`app/android/key.properties` (в `.gitignore`, не коммитить):

```
storeFile=/absolute/path/to/oxwald-release.jks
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

## CI и релиз через GitHub Actions

`CI` и `Release` запускаются вручную владельцем из защищённой `main`.
Оба workflow используют выделенный ARC runner scale set `oxwaldplayer-public-k3s`.
Ему нужны Android SDK с Build Tools, CMake и NDK из раздела сборки, GitHub CLI,
`jq`, OpenSSL и Python 3.11+. Workflow закрепляет Flutter 3.50.1.

Для первого выпуска через OxwaldPass используйте `tag=v0.3.0` и `build=4111`
либо более позднюю версию и больший код. Прежние APK имеют версию `0.2.0`,
их максимальный `versionCode` равен 4110 у x86_64. Player требует более
новый SemVer, а Android — более высокий код. В следующих выпусках
повышайте и версию, и `build`. Универсальный
и все split APK теперь используют один `versionCode`, который OxwaldPass
сравнивает с установленной версией. Проверьте условия распространения
[сторонних компонентов](../THIRD_PARTY_NOTICES.md) для выпускаемых файлов.
Релиз собирает подписанные универсальный и split APK, AAB и проверяет
сертификат установленного приложения. Параметр `prerelease` оставляет
выпуск только на GitHub. Стабильный выпуск регистрируется в OxwaldPass.
После сбоя регистрации повторный запуск с тем же тегом, build number и
коммитом использует уже опубликованный неизменённый APK.

Создайте окружение GitHub Actions `pass-release` с разрешённой веткой
`main`. В нём задайте:

| Секрет или переменная | Содержимое |
| --- | --- |
| `KEYSTORE_BASE64` | `base64 -w0 oxwald-release.jks` |
| `KEYSTORE_PASSWORD` | пароль хранилища |
| `KEY_ALIAS` | алиас ключа |
| `KEY_PASSWORD` | пароль ключа |
| `PLAYER_ANDROID_CERT_SHA256` | переменная с SHA-256 сертификата Android, 64 строчных hex-символа |
| `PLAYER_RELEASE_ED25519_PUBLIC_KEY` | переменная с публичной частью ключа релизов, 32 байта в standard base64 |
| `PLAYER_RELEASE_ED25519_PEM` | приватный ключ Ed25519 для подписи SHA-256 APK |

`PLAYER_ANDROID_CERT_SHA256` относится к сертификату APK, а ключ Ed25519
регистрируется в OxwaldPass отдельно. Перед сборкой стабильного выпуска
workflow проверяет, что `PLAYER_RELEASE_ED25519_PEM` соответствует публичному
ключу, который встраивается в APK. Смена Android-сертификата без
поддерживаемой ротации подписи требует переустановки приложения.

### Настройка публикации в OxwaldPass

В `GITHUB_RELEASE_PUBLISHERS_JSON` добавьте запись для Player:

```json
{
  "oxwald.player": {
    "repository": "DesCaldnd/OxwaldPlayer",
    "repository_id": "1437825825",
    "owner_id": "77827817",
    "branch": "main",
    "environment": "pass-release",
    "workflow": ".github/workflows/release.yml",
    "runner": "self-hosted",
    "assets": {
      "ANDROID": "OxwaldPlayer-android.apk"
    }
  }
}
```

В `APP_RELEASE_TRUST_JSON` добавьте запись `oxwald.player` → `ANDROID`
с `ed25519_public_key` (32 байта в standard base64) и точным шаблоном
`https://github.com/DesCaldnd/OxwaldPlayer/releases/download/v{version}/OxwaldPlayer-android.apk`.
OIDC-аудитория workflow — `https://oxwald.ru/pass/releases/oxwald.player`.
GitHub сообщает SHA коммита и digest APK, после чего OxwaldPass проверяет
подпись Ed25519 над 32 сырыми байтами SHA-256 и сохраняет запись выпуска.
[Протокол публикации OxwaldPass](https://github.com/DesCaldnd/OxwaldPass/blob/main/docs/APP-RELEASES.md)

### Вход и перенос данных через OxwaldPass

Зарегистрируйте публичный OAuth-клиент `oxwald.player` уровня `ECOSYSTEM` по
[манифесту](../ecosystem/app-manifest.json). Для Android укажите
`com.oxwald.player` и адрес возврата `oxwald-sso://android`. Области доступа
клиента включают `openid`, `profile`, `email`, `devices:read`,
`devices:write`, `vault:read`, `vault:write` и `pulse:write`. В
`NATIVE_DEVICE_LOGIN_APPS_JSON` настройте этот клиент и зарегистрируйте пару
имени пакета и сертификата релизного APK в Digital Asset Links для входа
с ключом доступа. Приложение использует `https://oxwald.ru/pass` по умолчанию
и принимает другой HTTPS-адрес через `OXWALD_PASS_ISSUER` при сборке.

Вход восстанавливает сеанс и запускает синхронизацию зашифрованных данных
прослушивания. Повторные попытки выполняются при восстановлении сетевого
сеанса, после сканирования медиатеки, при возврате в приложение, каждые
15 минут в активном приложении и при уходе в фон после записи прогресса.
События прослушивания объединяются по UUID, а конфликтующие оценки и
позиции книг — по времени изменения с фиксированным правилом для равных
меток. После сканирования файлы сопоставляются по отпечатку и метаданным,
поэтому абсолютные пути могут отличаться. Данные для отсутствующих файлов
остаются в Vault до следующей синхронизации.

Учетные данные OxwaldPass открывают доступ к зашифрованному хранилищу,
а для расшифровки используется отдельный случайный ключ. При первом
заполнении Vault Player сохраняет его в защищённом хранилище устройства.
Ключ можно открыть во вкладке «Я» → «Аккаунт OxwaldPass» и сохранить для
переустановки или нового устройства. Введите его один раз после входа на
новом устройстве. После этого синхронизация запускается автоматически.
SDK умеет шифровать ключ для другого устройства через X25519. Для такой
передачи нужно авторизованное устройство, у которого уже есть ключ и которое
может подтвердить передачу. Если старое приложение удалено и других
устройств с ключом нет, для расшифровки остаётся сохранённый ключ
восстановления. Вход в плеер и локальное воспроизведение доступны, пока
облачные данные ожидают ключ.
