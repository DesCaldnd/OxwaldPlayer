# Сторонние компоненты OxwaldPlayer

Apache-2.0 в корневом файле `LICENSE` применяется к собственному коду
OxwaldPlayer. Ниже указаны отдельные условия для компонентов, используемых
в сборке или доступных в истории исходников.

## Модели и шрифты

- **Модели Essentia** созданы Music Technology Group, Universitat Pompeu
  Fabra. Веса распространяются по CC BY-NC-SA 4.0, включая преобразованные
  копии в Git-истории и в сборках. OxwaldPlayer переводит веса в FP16 и
  добавляет приведение к FP32 для вычислений. Источники и закреплённые хеши
  указаны в [каталоге моделей](docs/ml/MODELS.md) и `tool/fetch_models.sh`.
  Манифест, сопровождавший исторические ONNX, содержит авторство, условия,
  оригинальные URL и SHA-256 исходных и преобразованных файлов.
  [Исходные модели](https://essentia.upf.edu/models.html) · [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/)
- **Onest, Unbounded и JetBrains Mono** используют SIL Open Font License 1.1.
  Полные тексты лицензий поставляются с проектами, содержащими шрифты.
  [Onest](app/assets/fonts/OFL-Onest.txt) · [Unbounded](app/assets/fonts/OFL-Unbounded.txt) · [Шрифты OxwaldDesign](https://github.com/DesCaldnd/OxwaldDesign/tree/d7f787b7ac55889a5b7c959cb7e1b1cb976a31fc/assets/fonts)
- **Тестовые аудиофайлы платформенного пакета** сгенерированы через FFmpeg.
  В пакет Android-приложения тестовые ресурсы не входят.
  [Описание тестов](packages/platform/README.md#tests)

## Исходный код и зависимости сборки

- **Вендорный just_audio 0.10.6** сохраняет лицензию MIT и авторские
  уведомления. Изменения для поддержки FFmpeg описаны рядом с исходниками.
  [Лицензия](third_party/just_audio/LICENSE) · [Патч](third_party/just_audio/PATCH.md)
- **OxwaldDesign и OxwaldApi** подключаются по закреплённым коммитам. В этих
  версиях нет лицензии на общий код. Право на распространение кода этих
  зависимостей должно быть оформлено в самих проектах или предоставлено
  отдельно правообладателями. [OxwaldDesign](https://github.com/DesCaldnd/OxwaldDesign) · [OxwaldApi](https://github.com/DesCaldnd/OxwaldApi)
- **AndroidX Media3 FFmpeg audio renderer** использует Apache-2.0. Gradle
  собирает оригинальный рендерер и JNI из закреплённого коммита AndroidX и
  связывает их с отдельными `libavcodec.so`, `libavutil.so` и
  `libswresample.so`. Эти библиотеки FFmpeg собраны под LGPL-2.1-or-later
  без GPL, nonfree и version3. Тексты лицензий и ссылки на точные исходники
  включены в `assets/licenses/media3-ffmpeg/`. Флаги и способ пересборки
  зафиксированы в [скрипте](third_party/just_audio/android/build_ffmpeg.sh).
  Релизный workflow публикует соответствующие исходники и скрипт сборки
  в `ffmpeg-media3-sources.tar.gz` рядом с бинарными файлами. [Исходники Media3](https://github.com/androidx/media/tree/df887a942222914836081f868067960eb0149547/libraries/decoder_ffmpeg) · [Исходники FFmpeg](https://github.com/FFmpeg/FFmpeg/tree/b98349b2055a93b2a22381bc1a4c09c229f2b3cb) · [Условия FFmpeg](https://ffmpeg.org/legal.html)
- **JAudiotagger 3.0.1** объявлен под LGPL-2.1-or-later. При распространении
  APK/AAB релизный workflow прикладывает проверенные исходники, POM,
  лицензию и инструкцию по замене JAR. [Пересборка](docs/JAUDIOTAGGER-REBUILD.md) · [POM и ссылки на исходники](https://central.sonatype.com/artifact/net.jthink/jaudiotagger/3.0.1)
- **media_kit** и его Dart-обёртки используют MIT. Android-плагин отдельно
  загружает нативную сборку v1.1.8 с libmpv 0.35.1 в режиме LGPL и
  FFmpeg 6.0 с `--disable-gpl --disable-nonfree --enable-version3`.
  FFmpeg статически включён в `libmpv.so`; при распространении нужны
  уведомления и соответствующие исходники нативных компонентов.
  [Версии зависимостей](https://github.com/media-kit/libmpv-android-audio-build/blob/v1.1.8/buildscripts/include/depinfo.sh) · [Сборка libmpv](https://github.com/media-kit/libmpv-android-audio-build/blob/v1.1.8/buildscripts/scripts/mpv.sh) · [Сборка FFmpeg](https://github.com/media-kit/libmpv-android-audio-build/blob/v1.1.8/buildscripts/scripts/ffmpeg.sh)
- Остальные версии Dart-пакетов закреплены в `pubspec.lock`. Их собственные
  лицензионные тексты доступны на экране «Лицензии» через Flutter. Лицензии
  AAR, JAR, .so и моделей проверяются отдельно при выпуске бинарных файлов.
