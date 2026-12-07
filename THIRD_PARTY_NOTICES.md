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
- **Jellyfin Media3 FFmpeg decoder 1.5.0+1** объявлен под GPL-3.0 в POM Maven
  Central. Сборка включает AAR и нативный декодер. Распространение APK/AAB с
  ним требует проверки условий для всей поставляемой комбинации, включая
  полный соответствующий исходный код и уведомления. [POM](https://central.sonatype.com/artifact/org.jellyfin.media3/media3-ffmpeg-decoder/1.5.0%2B1) · [Исходники релиза](https://github.com/jellyfin/jellyfin-androidx-media/releases/tag/v1.5.0%2B1)
- **JAudiotagger 3.0.1** объявлен под LGPL-2.1-or-later. При распространении
  Android-сборки учитывайте условия замены библиотеки и исходный код
  соответствующей версии. [POM и ссылки на исходники](https://central.sonatype.com/artifact/net.jthink/jaudiotagger/3.0.1)
- **media_kit** и его Dart-обёртки используют MIT. Android-плагин отдельно
  загружает нативную сборку v1.1.8 с libmpv 0.35.1 в режиме LGPL и
  FFmpeg 6.0 с `--disable-gpl --disable-nonfree --enable-version3`.
  FFmpeg статически включён в `libmpv.so`; при распространении нужны
  уведомления и соответствующие исходники нативных компонентов.
  [Версии зависимостей](https://github.com/media-kit/libmpv-android-audio-build/blob/v1.1.8/buildscripts/include/depinfo.sh) · [Сборка libmpv](https://github.com/media-kit/libmpv-android-audio-build/blob/v1.1.8/buildscripts/scripts/mpv.sh) · [Сборка FFmpeg](https://github.com/media-kit/libmpv-android-audio-build/blob/v1.1.8/buildscripts/scripts/ffmpeg.sh)
- Остальные версии Dart-пакетов закреплены в `pubspec.lock`. Их собственные
  лицензионные тексты доступны на экране «Лицензии» через Flutter. Лицензии
  AAR, JAR, .so и моделей проверяются отдельно при выпуске бинарных файлов.
