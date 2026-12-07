# JAudiotagger в Android-сборке OxwaldPlayer

OxwaldPlayer использует `net.jthink:jaudiotagger:3.0.1` по LGPL-2.1-or-later.
Архив содержит оригинальный JAR с исходниками, соответствующий POM и текст
лицензии. Авторские уведомления расположены в исходных файлах. Точный Maven
артефакт проверяется при подготовке архива по SHA-256
`68aa0fe601b05df683a843acf6f8d4793ab476f47da1ac3dab57e0b1886b0aee`.

В свежем каталоге распакуйте архив и соберите библиотеку через JDK 17.

```bash
mkdir source classes
(cd source && jar -xf ../jaudiotagger-3.0.1-sources.jar)
find source/org -name '*.java' -print0 | xargs -0 javac --release 8 -encoding UTF-8 -d classes
jar --create --file jaudiotagger-local.jar -C classes .
```

В своём клоне тега OxwaldPlayer укажите абсолютный путь к этому JAR.
Gradle использует его и при компиляции платформенного пакета, и при
упаковке Android-приложения. Для APK с собственной сборкой можно взять
локальный отладочный ключ Android.

```bash
cd app
ORG_GRADLE_PROJECT_oxwaldJaudiotaggerJar=/absolute/path/jaudiotagger-local.jar \
  flutter build apk --debug
```

Для собственного релизного APK используйте свою конфигурацию подписи из
руководства OxwaldPlayer. Android требует совпадения сертификатов для
обновления ранее установленного приложения.
