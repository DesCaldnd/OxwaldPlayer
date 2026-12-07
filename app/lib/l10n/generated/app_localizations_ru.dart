// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appName => 'OxwaldPlayer';

  @override
  String get accountTitle => 'Аккаунт OxwaldPass';

  @override
  String get accountActivityCard => 'Продолжить в OxwaldPass';

  @override
  String get accountActivityCardHint =>
      'Показывать название и прогресс текущей аудиокниги или трека в OxwaldPass.';

  @override
  String get accountRequired =>
      'Войдите, чтобы пользоваться OxwaldPlayer и синхронизировать данные прослушивания.';

  @override
  String get accountSignIn => 'Войти через OxwaldPass';

  @override
  String get accountLogin => 'Почта или имя пользователя';

  @override
  String get accountPassword => 'Пароль';

  @override
  String get accountTotp => 'Код двухфакторной защиты';

  @override
  String get accountSignInPassword => 'Войти с паролем';

  @override
  String get accountSignInPasskey => 'Войти с ключом доступа';

  @override
  String get accountOpenApproval => 'Открыть страницу входа';

  @override
  String get accountSignInFailed =>
      'Не удалось войти в OxwaldPass. Проверьте данные или попробуйте ещё раз.';

  @override
  String get accountSignOut => 'Выйти из аккаунта';

  @override
  String get accountOffline => 'Нет сети';

  @override
  String get accountSyncTitle => 'Синхронизация прослушивания';

  @override
  String get accountSyncNow => 'Синхронизировать';

  @override
  String get accountSyncReady =>
      'Статистика, оценки и прогресс аудиокниг синхронизированы.';

  @override
  String get accountSyncFailed =>
      'Синхронизация не удалась. Повторите при подключении к сети.';

  @override
  String get accountSyncKeyRequired =>
      'Введите ключ восстановления, чтобы перенести данные на это устройство.';

  @override
  String get accountSyncRecoveryKey => 'Ключ восстановления';

  @override
  String get accountSyncKeyHint =>
      'Сохраните этот ключ. Он открывает зашифрованные данные прослушивания на другом устройстве.';

  @override
  String get accountSyncEnable => 'Включить зашифрованную синхронизацию';

  @override
  String get accountSyncRestore => 'Восстановить по ключу';

  @override
  String get accountSyncWaitingForFiles =>
      'Часть данных появится после сканирования соответствующих аудиофайлов.';

  @override
  String get commonBack => 'Назад';

  @override
  String get commonClose => 'Закрыть';

  @override
  String get commonCancel => 'Отмена';

  @override
  String get commonMore => 'Ещё';

  @override
  String get commonSearch => 'Поиск';

  @override
  String get commonPlay => 'Играть';

  @override
  String get commonPause => 'Пауза';

  @override
  String get commonNext => 'Следующий';

  @override
  String commonNextWithTitle(String title) {
    return 'Следующий: $title';
  }

  @override
  String get commonPrevious => 'Предыдущий';

  @override
  String get commonShuffle => 'Перемешать';

  @override
  String get commonWave => 'Волна';

  @override
  String get commonCollapse => 'Свернуть';

  @override
  String get commonDelete => 'Удалить';

  @override
  String get commonSettings => 'Настройки';

  @override
  String get commonTrackActions => 'Действия с треком';

  @override
  String get commonNewForYou => 'Новое для вас';

  @override
  String commonMetaJoin(String first, String second) {
    return '$first · $second';
  }

  @override
  String commonCommaJoin(String first, String second) {
    return '$first, $second';
  }

  @override
  String commonProgressOf(int done, int total) {
    final intl.NumberFormat doneNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String doneString = doneNumberFormat.format(done);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$doneString / $totalString';
  }

  @override
  String commonPercent(int percent) {
    return '$percent%';
  }

  @override
  String commonSpeed(String value) {
    return '$value×';
  }

  @override
  String commonRemainingTime(String time) {
    return '−$time';
  }

  @override
  String commonTracks(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString трека',
      many: '$countString треков',
      few: '$countString трека',
      one: '$countString трек',
      zero: '$countString треков',
    );
    return '$_temp0';
  }

  @override
  String commonAlbums(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString альбома',
      many: '$countString альбомов',
      few: '$countString альбома',
      one: '$countString альбом',
      zero: '$countString альбомов',
    );
    return '$_temp0';
  }

  @override
  String commonFolders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString папки',
      many: '$countString папок',
      few: '$countString папки',
      one: '$countString папка',
      zero: '$countString папок',
    );
    return '$_temp0';
  }

  @override
  String commonFiles(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString файла',
      many: '$countString файлов',
      few: '$countString файла',
      one: '$countString файл',
      zero: '$countString файлов',
    );
    return '$_temp0';
  }

  @override
  String commonBooks(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString книги',
      many: '$countString книг',
      few: '$countString книги',
      one: '$countString книга',
      zero: '$countString книг',
    );
    return '$_temp0';
  }

  @override
  String commonAudiobooks(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString аудиокниги',
      many: '$countString аудиокниг',
      few: '$countString аудиокниги',
      one: '$countString аудиокнига',
      zero: '$countString аудиокниг',
    );
    return '$_temp0';
  }

  @override
  String commonEvents(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString события',
      many: '$countString событий',
      few: '$countString события',
      one: '$countString событие',
      zero: '$countString событий',
    );
    return '$_temp0';
  }

  @override
  String commonDurationHm(int hours, int minutes) {
    return '$hours ч $minutes мин';
  }

  @override
  String commonDurationH(int hours) {
    return '$hours ч';
  }

  @override
  String commonDurationM(int minutes) {
    return '$minutes мин';
  }

  @override
  String commonDaysAgo(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString дня назад',
      many: '$countString дней назад',
      few: '$countString дня назад',
      one: '$countString день назад',
      zero: '$countString дней назад',
    );
    return '$_temp0';
  }

  @override
  String commonMinutesAgo(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString минуты назад',
      many: '$countString минут назад',
      few: '$countString минуты назад',
      one: '$countString минуту назад',
      zero: '$countString минут назад',
    );
    return '$_temp0';
  }

  @override
  String get commonYesterday => 'вчера';

  @override
  String get commonToday => 'сегодня';

  @override
  String get navMusic => 'Музыка';

  @override
  String get navBooks => 'Книги';

  @override
  String get navPlaylists => 'Плейлисты';

  @override
  String get navDiscover => 'Обзор';

  @override
  String get navMe => 'Я';

  @override
  String get navSections => 'Разделы';

  @override
  String get miniPlayerOpen => 'Открыть плеер';

  @override
  String get miniPlayerNothing => 'Ничего не играет';

  @override
  String get musicTitle => 'Музыка';

  @override
  String get musicSort => 'Сортировка';

  @override
  String get musicGrouping => 'Группировка';

  @override
  String get musicGroupRecommended => 'Рекомендованное';

  @override
  String get musicGroupAll => 'Все';

  @override
  String get musicGroupFolders => 'Папки';

  @override
  String get musicGroupArtists => 'Исполнители';

  @override
  String get musicGroupAlbums => 'Альбомы';

  @override
  String get musicRecGreetingMorning => 'Доброе утро';

  @override
  String get musicRecGreetingDay => 'Добрый день';

  @override
  String get musicRecGreetingEvening => 'Добрый вечер';

  @override
  String get musicRecGreetingNight => 'Доброй ночи';

  @override
  String get musicRecContextForMood => 'Под настроение';

  @override
  String get musicRecHeroSubtitle => 'С чего начнём?';

  @override
  String get musicRecMoodForYou => 'Для вас';

  @override
  String get musicRecQuickPicksTitle => 'Быстрый старт';

  @override
  String get musicRecQuickPicksSubtitle =>
      'Выберите трек — подберём продолжение';

  @override
  String get musicRecPlayAll => 'Слушать всё';

  @override
  String get musicRecMixesTitle => 'Миксы под обстановку';

  @override
  String get musicRecMixMomentTitle => 'Микс под момент';

  @override
  String get musicRecMixMomentSubtitle => 'Под текущее время и вкус';

  @override
  String get musicRecMixLongNotHeardTitle => 'Давно не слушали';

  @override
  String get musicRecMixLongNotHeardSubtitle => 'Знакомые, но редкие треки';

  @override
  String get musicRecMixFreshTitle => 'Свежее в библиотеке';

  @override
  String get musicRecMixFreshSubtitle => 'Недавно добавленные';

  @override
  String musicRecMixMoodTitle(String mood) {
    return 'Волна: $mood';
  }

  @override
  String get musicRecMixMoodSubtitle => 'Подборка по настроению';

  @override
  String musicRecMixPlayLabel(String title) {
    return 'Включить «$title»';
  }

  @override
  String musicSummary(String tracks, int hours) {
    return '$tracks · $hours ч';
  }

  @override
  String get musicShuffle => 'Перемешать';

  @override
  String get musicWave => 'Волна';

  @override
  String get musicMoodAnalysisCharging => 'Анализ настроения · на зарядке';

  @override
  String get musicTrackLikedSuffix => '♥';

  @override
  String get musicTrackNeverPlayed => 'не играл';

  @override
  String get musicAlphabetIndex => 'Алфавитный указатель';

  @override
  String get musicSearchHint => 'Название, исполнитель, альбом, путь';

  @override
  String get musicSearchClose => 'Закрыть поиск';

  @override
  String get musicSearchEmpty => 'Ничего не найдено';

  @override
  String get musicEmpty => 'Здесь пока нет треков';

  @override
  String get musicLoadError => 'Не удалось загрузить библиотеку';

  @override
  String get musicSortSheetTitle => 'Сортировка и фильтр';

  @override
  String get musicSortSection => 'Сортировать по';

  @override
  String get musicSortByTitle => 'Название';

  @override
  String get musicSortByArtist => 'Исполнитель';

  @override
  String get musicSortByDateAdded => 'Дата добавления';

  @override
  String get musicSortByPlays => 'Прослушивания';

  @override
  String get musicSortByDuration => 'Длительность';

  @override
  String get musicSortByRating => 'Рейтинг';

  @override
  String get musicSortAscending => 'По возрастанию';

  @override
  String get musicSortDescending => 'По убыванию';

  @override
  String get musicFilterSection => 'Показывать';

  @override
  String get musicFilterAll => 'Все';

  @override
  String get musicFilterNeverPlayed => 'Ни разу не играли';

  @override
  String get musicFilterLiked => 'С лайком';

  @override
  String get musicFilterHidden => 'Скрытые';

  @override
  String get musicMenuPlayNext => 'Играть далее';

  @override
  String get musicMenuAddToEnd => 'В конец очереди';

  @override
  String get musicMenuAddToPlaylist => 'В плейлист';

  @override
  String get musicMenuGoToArtist => 'Перейти к исполнителю';

  @override
  String get musicMenuGoToAlbum => 'Перейти к альбому';

  @override
  String get musicMenuLike => 'Лайк';

  @override
  String get musicMenuUnlike => 'Убрать лайк';

  @override
  String get musicMenuHide => 'Скрыть';

  @override
  String get musicMenuUnhide => 'Вернуть из скрытых';

  @override
  String get musicMenuDeleteFile => 'Удалить файл';

  @override
  String musicDeleteConfirmTitle(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Удалить $countString файла?',
      many: 'Удалить $countString файлов?',
      few: 'Удалить $countString файла?',
      one: 'Удалить $countString файл?',
    );
    return '$_temp0';
  }

  @override
  String get musicDeleteConfirmBody =>
      'Файлы будут удалены с устройства. Это нельзя отменить.';

  @override
  String get musicSelectionActions => 'Действия с выбранными';

  @override
  String get foldersStorageRoot => 'Память';

  @override
  String get foldersPlayFolder => 'Играть папку';

  @override
  String get foldersShuffle => 'Вперемешку';

  @override
  String foldersTracksInFolder(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'ТРЕКИ В ПАПКЕ · $countString';
  }

  @override
  String get albumsViewToggle => 'Вид: сетка или список';

  @override
  String get albumsSortByYear => 'По году';

  @override
  String get musicUnknownArtist => 'Неизвестный исполнитель';

  @override
  String get musicUnknownAlbum => 'Без альбома';

  @override
  String musicArtistsCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString исполнителя',
      many: '$countString исполнителей',
      few: '$countString исполнителя',
      one: '$countString исполнитель',
      zero: '$countString исполнителей',
    );
    return '$_temp0';
  }

  @override
  String get musicSortOptionName => 'По названию';

  @override
  String get musicSortOptionCount => 'По числу треков';

  @override
  String get musicSortOptionPlays => 'По прослушиваниям';

  @override
  String get musicSortOptionArtist => 'По исполнителю';

  @override
  String musicTracksSection(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Треки · $countString';
  }

  @override
  String get musicFoldersEmpty => 'Здесь нет папок';

  @override
  String get musicFolderPath => 'Путь к папке';

  @override
  String get selectionCancel => 'Отменить выбор';

  @override
  String selectionCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Выбрано: $countString';
  }

  @override
  String get selectionSelectAll => 'Выбрать все';

  @override
  String get selectionAll => 'Все';

  @override
  String get selectionPlay => 'Играть';

  @override
  String get selectionPlayNext => 'Далее';

  @override
  String get selectionPlayLast => 'В конец';

  @override
  String get selectionTags => 'Теги';

  @override
  String get selectionAddToPlaylist => 'Добавить в плейлист';

  @override
  String get selectionNewPlaylist => 'Новый плейлист';

  @override
  String selectionDuplicateHint(
    String playlist,
    int existing,
    int total,
    int rest,
  ) {
    final intl.NumberFormat existingNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String existingString = existingNumberFormat.format(existing);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);
    final intl.NumberFormat restNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String restString = restNumberFormat.format(rest);

    return 'В «$playlist» уже есть $existingString из $totalString — добавить остальные $restString?';
  }

  @override
  String tagEditorTitle(String tracks) {
    return 'Теги · $tracks';
  }

  @override
  String tagEditorChangedFields(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Изменено полей: $countString';
  }

  @override
  String get tagEditorFromGallery => 'Из галереи';

  @override
  String get tagEditorCopyFromTrack => 'Скопировать с трека…';

  @override
  String get tagEditorRemoveCover => 'Удалить обложку';

  @override
  String get tagEditorArtist => 'Исполнитель';

  @override
  String get tagEditorAlbum => 'Альбом';

  @override
  String get tagEditorTrackTitle => 'Название';

  @override
  String get tagEditorYear => 'Год';

  @override
  String get tagEditorGenre => 'Жанр';

  @override
  String get tagEditorMixed => '‹разные›';

  @override
  String get tagEditorNumberSequentially => 'Номера по порядку';

  @override
  String get tagEditorFromFileName => 'Из имени файла';

  @override
  String get tagEditorPreview => 'Предпросмотр';

  @override
  String tagEditorAndMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'и ещё $countString трека',
      many: 'и ещё $countString треков',
      few: 'и ещё $countString трека',
      one: 'и ещё $countString трек',
      zero: 'и ещё $countString треков',
    );
    return '$_temp0';
  }

  @override
  String tagEditorSaveToFiles(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Сохранить в $countString файла',
      many: 'Сохранить в $countString файлов',
      few: 'Сохранить в $countString файла',
      one: 'Сохранить в $countString файл',
      zero: 'Сохранить в $countString файлов',
    );
    return '$_temp0';
  }

  @override
  String get onboardingTitle => 'Найдём вашу музыку';

  @override
  String get onboardingSubtitle =>
      'Всё хранится и анализируется только на телефоне.';

  @override
  String get onboardingAudioAccess => 'Доступ к аудио';

  @override
  String get onboardingGranted => 'Разрешено';

  @override
  String get onboardingScanFolders => 'Папки для сканирования';

  @override
  String get onboardingAddFolder => '+ Папка';

  @override
  String onboardingSkipShort(int seconds) {
    return 'Не считать музыкой файлы короче $seconds с';
  }

  @override
  String get onboardingContext => 'Контекст для рекомендаций';

  @override
  String get onboardingContextCaption =>
      'Погода, время, место — чтобы угадывать настроение';

  @override
  String get onboardingLocationWeather => 'Геопозиция и погода';

  @override
  String get onboardingWorkCalendar => 'Производственный календарь';

  @override
  String get onboardingScanning => 'Сканирование…';

  @override
  String onboardingFound(String tracks, String books) {
    return 'Найдено: $tracks, $books';
  }

  @override
  String get onboardingGoToMusic => 'Перейти к музыке';

  @override
  String get playerCollapse => 'Свернуть';

  @override
  String get playerWaveOverline => 'ВОЛНА';

  @override
  String playerWaveSource(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'по $countString вашим трекам',
      many: 'по $countString вашим трекам',
      few: 'по $countString вашим трекам',
      one: 'по $countString вашему треку',
      zero: 'по $countString вашим трекам',
    );
    return '$_temp0';
  }

  @override
  String get playerTrackMenu => 'Меню трека';

  @override
  String get playerContextEvening => 'Вечер';

  @override
  String get playerContextWeekday => 'Будний';

  @override
  String playerContextWeather(String condition, int temperature) {
    return '$condition, $temperature°';
  }

  @override
  String get playerWeatherCloudy => 'Пасмурно';

  @override
  String get playerDislike => 'Дизлайк';

  @override
  String get playerLike => 'Лайк';

  @override
  String get playerShuffle => 'Перемешать';

  @override
  String get playerPrevious => 'Предыдущий';

  @override
  String get playerPause => 'Пауза';

  @override
  String get playerPlay => 'Играть';

  @override
  String get playerNext => 'Следующий';

  @override
  String get playerRepeatAll => 'Повтор: все';

  @override
  String get playerRepeatOne => 'Повтор: один';

  @override
  String get playerRepeatOff => 'Повтор: выкл';

  @override
  String get playerDockSpeed => 'скорость';

  @override
  String get playerDockTimer => 'таймер';

  @override
  String get playerDockWave => 'волна';

  @override
  String get playerDockQueue => 'очередь';

  @override
  String get playerPlayingFrom => 'ИГРАЕТ ИЗ';

  @override
  String get playerLongNotHeard => 'Давно не слушали';

  @override
  String get playerOpenArtist => 'Открыть исполнителя';

  @override
  String get playerSeek => 'Позиция в треке';

  @override
  String get playerContextMorning => 'Утро';

  @override
  String get playerContextDay => 'День';

  @override
  String get playerContextNight => 'Ночь';

  @override
  String get playerContextWeekend => 'Выходной';

  @override
  String get playerContextHoliday => 'Праздник';

  @override
  String get playerWeatherClear => 'Ясно';

  @override
  String get playerWeatherRain => 'Дождь';

  @override
  String get playerWeatherSnow => 'Снег';

  @override
  String get playerWeatherPartlyCloudy => 'Облачно';

  @override
  String get playerWeatherFog => 'Туман';

  @override
  String get playerContextShortened => 'Сокращённый';

  @override
  String get playerPlaceHome => 'Дома';

  @override
  String get playerPlaceWork => 'На работе';

  @override
  String get playerPlaceOnTheRoad => 'В дороге';

  @override
  String get playerPlaceOtherCity => 'В другом городе';

  @override
  String get playerPlaceAbroad => 'За границей';

  @override
  String get playerOutputHeadphones => 'Наушники';

  @override
  String get playerOutputBluetoothSpeaker => 'Колонка';

  @override
  String get playerOutputCar => 'Машина';

  @override
  String get playerOutputSpeaker => 'Динамик';

  @override
  String playerContextWeatherSigned(String condition, String temperature) {
    return '$condition, $temperature°';
  }

  @override
  String get playerTimerActive => 'Таймер включён';

  @override
  String playerTimerRemaining(String time) {
    return 'Осталось $time';
  }

  @override
  String playerTimerTracksLeft(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Осталось $countString трека',
      many: 'Осталось $countString треков',
      few: 'Осталось $countString трека',
      one: 'Остался $countString трек',
      zero: 'Осталось $countString треков',
    );
    return '$_temp0';
  }

  @override
  String get playerTimerEndOfTrackActive =>
      'Остановится в конце трека или главы';

  @override
  String get playerTimerCancel => 'Отменить';

  @override
  String playerTimerExtend(int minutes) {
    return '+$minutes мин';
  }

  @override
  String playerTimerExtendLabel(int minutes) {
    return 'Продлить на $minutes мин';
  }

  @override
  String playerTimerHours(String value) {
    return '$value ч';
  }

  @override
  String get playerTimerFadeInfo =>
      'Громкость плавно снижается перед остановкой';

  @override
  String playerDockTimerTracks(int count) {
    return '$count тр.';
  }

  @override
  String get playerDockTimerEnd => 'конец';

  @override
  String get playerModesSourceNormalHint => 'Играет только то, что вы выбрали.';

  @override
  String get playerModesSourceWaveHint =>
      'Когда очередь закончится, волна продолжит похожими треками.';

  @override
  String get playerModesOrderInOrderHint =>
      'Как в альбоме, папке или плейлисте.';

  @override
  String get playerModesOrderShuffleHint =>
      'Честный рандом: каждый трек прозвучит один раз.';

  @override
  String get playerModesRepeatOffHint =>
      'После последнего трека воспроизведение остановится.';

  @override
  String get playerModesRepeatAllHint => 'Очередь начнётся заново.';

  @override
  String get playerModesRepeatOneHint => 'Текущий трек играет по кругу.';

  @override
  String get playerModesRepeatOnePriority =>
      '«Повтор: один» главнее порядка и источника: пока он включён, звучит текущий трек.';

  @override
  String get moodDark => 'тёмное';

  @override
  String get moodEpic => 'эпичное';

  @override
  String get moodGloomy => 'мрачное';

  @override
  String get moodMelancholic => 'меланхоличное';

  @override
  String get moodSlow => 'медленное';

  @override
  String get moodFemaleVocal => 'женский вокал';

  @override
  String get queueBackToPlayer => 'Назад к плееру';

  @override
  String get queueTitle => 'Очередь';

  @override
  String get queueMore => 'Ещё';

  @override
  String get queueWave => 'Волна';

  @override
  String get queueShuffle => 'Рандом';

  @override
  String get queueRepeatAll => 'Повтор: все';

  @override
  String get queueRepeatOff => 'Повтор: выкл';

  @override
  String get queueNowPlaying => 'СЕЙЧАС ИГРАЕТ';

  @override
  String get queueHistory => 'Прослушано';

  @override
  String queueAddedByYou(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'ДОБАВЛЕНО ВАМИ · $countString';
  }

  @override
  String get queueCountedInWave => 'учтено в волне';

  @override
  String queueWaveByTracks(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ВОЛНА · ПО $countString ТРЕКАМ',
      many: 'ВОЛНА · ПО $countString ТРЕКАМ',
      few: 'ВОЛНА · ПО $countString ТРЕКАМ',
      one: 'ВОЛНА · ПО $countString ТРЕКУ',
      zero: 'ВОЛНА · ПО $countString ТРЕКАМ',
    );
    return '$_temp0';
  }

  @override
  String queueNewShare(int percent) {
    return 'новое ≈ $percent%';
  }

  @override
  String get queueDrag => 'Перетащить';

  @override
  String get queueDelete => 'Удалить';

  @override
  String get queueLongNotPlayed => 'давно не слушали';

  @override
  String get queueNewForYou => 'новое для вас';

  @override
  String get queueClearNext => 'Очистить следующие';

  @override
  String get queueToPlaylist => 'В плейлист';

  @override
  String get queueNextLabel => 'следующий';

  @override
  String get queueRemove => 'Убрать из очереди';

  @override
  String get queueSurpriseTitle => 'Дальше — сюрприз';

  @override
  String queueSurpriseBody(String tracks, String source) {
    return 'Ещё $tracks из «$source» в случайном порядке. Каждый прозвучит один раз.';
  }

  @override
  String get queueAllTracksSource => 'Все треки';

  @override
  String get queueShowOnce => 'Показать один раз';

  @override
  String get queueReshuffle => 'Перемешать заново';

  @override
  String get queueHideShuffled => 'Скрывать перемешанную очередь';

  @override
  String get queueHideShuffledCaption =>
      'Следующий трек не виден и в уведомлении';

  @override
  String queueNextFrom(String source) {
    return 'Далее из: $source';
  }

  @override
  String get queueNextUp => 'Далее';

  @override
  String get queueRecommendations => 'Рекомендации';

  @override
  String get queueRepeatOne => 'Повтор: один';

  @override
  String get queuePlayNext => 'Играть далее';

  @override
  String get queueMoveToStart => 'В начало';

  @override
  String get queueMoveToEnd => 'В конец';

  @override
  String get queueMoveUp => 'Выше';

  @override
  String get queueMoveDown => 'Ниже';

  @override
  String get queueSimilar => 'Похожие';

  @override
  String get queueSaveAsPlaylist => 'Сохранить как плейлист';

  @override
  String queueRemoved(int count) {
    return 'Убрано из очереди: $count';
  }

  @override
  String get queueUndo => 'Отменить';

  @override
  String get queueHideAgain => 'Скрыть снова';

  @override
  String get queueEmpty => 'Очередь пуста';

  @override
  String get speedClose => 'Закрыть';

  @override
  String get speedShort => 'Скорость';

  @override
  String get speedTitle => 'Скорость воспроизведения';

  @override
  String speedSlower(String step) {
    return 'Медленнее на $step';
  }

  @override
  String speedFaster(String step) {
    return 'Быстрее на $step';
  }

  @override
  String get speedNormal => 'Обычная';

  @override
  String get speedKeepPitch => 'Сохранять тон';

  @override
  String get speedKeepPitchCaption => 'Голос не становится выше';

  @override
  String get speedFootnote =>
      'Для музыки — общая скорость. У каждой книги — своя.';

  @override
  String get timerTitle => 'Таймер сна';

  @override
  String get timerByTime => 'По времени';

  @override
  String get timerByTracks => 'По трекам';

  @override
  String get timerMinutesUnit => 'мин';

  @override
  String get timerEndOfTrack => 'Конец трека / главы';

  @override
  String get timerStopAfterTracks => 'По трекам: остановить после';

  @override
  String get timerLess => 'Меньше';

  @override
  String get timerMore => 'Больше';

  @override
  String timerFadeOut(int seconds) {
    return 'Плавно затихать ($seconds с)';
  }

  @override
  String timerShakeExtend(int minutes) {
    return 'Встряхнуть — +$minutes мин';
  }

  @override
  String get timerStart => 'Запустить';

  @override
  String get modesShort => 'Режимы';

  @override
  String get modesTitle => 'Воспроизведение';

  @override
  String get modesSource => 'ИСТОЧНИК';

  @override
  String get modesNormalQueue => 'Обычная очередь';

  @override
  String get modesWave => 'Волна';

  @override
  String get modesOrder => 'ПОРЯДОК';

  @override
  String get modesInOrder => 'По очереди';

  @override
  String get modesShuffle => 'Рандом';

  @override
  String get modesRepeat => 'ПОВТОР';

  @override
  String get modesRepeatOff => 'Не повторять';

  @override
  String get modesRepeatAll => 'Все';

  @override
  String get modesRepeatOne => 'Один';

  @override
  String get modesWaveSeeds => 'Волна строится по трекам';

  @override
  String modesWaveContext(String factors) {
    return 'Учитывает: $factors.';
  }

  @override
  String modesBalance(int familiar, int fresh) {
    return 'привычное $familiar · новое $fresh';
  }

  @override
  String get modesBalanceFootnote =>
      'Баланс подбирается сам по тому, что вы дослушиваете.';

  @override
  String get eqTitle => 'Эквалайзер';

  @override
  String eqProfile(String name) {
    return 'Профиль: $name';
  }

  @override
  String get eqProfileHeadphones => 'Наушники';

  @override
  String get eqProfileAuto => 'Переключается сам при подключении';

  @override
  String get eqPresetFlat => 'Ровно';

  @override
  String get eqPresetBass => 'Бас';

  @override
  String get eqPresetVocal => 'Вокал';

  @override
  String get eqPresetRock => 'Рок';

  @override
  String get eqPresetSpeech => 'Речь';

  @override
  String get eqPresetCustom => '+ Свой';

  @override
  String eqDb(String value) {
    return '$value дБ';
  }

  @override
  String eqKiloHertz(String value) {
    return '$valueк';
  }

  @override
  String get eqPreamp => 'Предусилитель';

  @override
  String get eqPreampCaption =>
      'Снижает громкость, чтобы усиление баса не хрипело.';

  @override
  String get eqProfileCar => 'Авто';

  @override
  String get eqProfileSpeaker => 'Динамик';

  @override
  String get eqProfileBluetoothSpeaker => 'Bluetooth-колонка';

  @override
  String get eqProfileUnknown => 'Выход';

  @override
  String get eqBooksProfile => 'Книги';

  @override
  String get eqPresetElectronic => 'Электроника';

  @override
  String get eqSaveAsPreset => 'Сохранить как пресет';

  @override
  String get eqReset => 'Сбросить';

  @override
  String get eqPresetNameLabel => 'Название пресета';

  @override
  String get eqSave => 'Сохранить';

  @override
  String get eqRename => 'Переименовать';

  @override
  String get eqPresetDelete => 'Удалить пресет';

  @override
  String get eqPreampAuto => 'Авто';

  @override
  String get eqUnavailable => 'Эквалайзер недоступен на этом устройстве.';

  @override
  String get eqBooksSpeech => 'Для книг по умолчанию — «Речь»';

  @override
  String eqBand(String freq) {
    return '$freq Гц';
  }

  @override
  String get lyricsCollapse => 'Свернуть текст';

  @override
  String lyricsSavedAs(String source) {
    return '$source · сохранено как .lrc';
  }

  @override
  String get lyricsTapHint => 'тап по строке — перемотка';

  @override
  String get lyricsTitle => 'Текст песни';

  @override
  String get lyricsFindOnline => 'Найти текст онлайн';

  @override
  String get lyricsSearching => 'Ищем текст…';

  @override
  String get lyricsNotFound => 'Текст не найден';

  @override
  String get lyricsOffline => 'Нет соединения';

  @override
  String get lyricsSourceEmbedded => 'Из файла';

  @override
  String get lyricsSourceFile => 'Файл .lrc';

  @override
  String get lyricsOpen => 'Открыть текст';

  @override
  String get booksTitle => 'Книги';

  @override
  String get booksContinue => 'ПРОДОЛЖИТЬ';

  @override
  String booksChapterOf(int current, int total) {
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Глава $current из $totalString';
  }

  @override
  String booksRemaining(String time) {
    return 'осталось $time';
  }

  @override
  String booksRemainingAtSpeed(String time, String speed, String timeAtSpeed) {
    return 'осталось $time · при $speed× — $timeAtSpeed';
  }

  @override
  String booksFilterListening(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Слушаю · $countString';
  }

  @override
  String booksFilterNotStarted(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Не начаты · $countString';
  }

  @override
  String booksFilterFinished(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Прослушаны · $countString';
  }

  @override
  String booksDurationRemaining(String duration, String remaining) {
    return '$duration · осталось $remaining';
  }

  @override
  String booksDurationNotStarted(String duration) {
    return '$duration · не начата';
  }

  @override
  String get booksHint =>
      'Найдено автоматически: длинные файлы, тег «Audiobook», папки с главами. Неверно? Долгое нажатие → «Это музыка».';

  @override
  String get booksIsMusic => 'Это музыка';

  @override
  String get bookPlayerOverline => 'АУДИОКНИГА';

  @override
  String get bookPlayerBookmarks => 'Закладки';

  @override
  String bookPlayerChapter(int number, String title) {
    return 'Глава $number · «$title»';
  }

  @override
  String get bookPlayerWholeBook => 'Вся книга';

  @override
  String bookPlayerRemainingAtSpeed(
    String time,
    String timeAtSpeed,
    String speed,
  ) {
    return 'осталось $time ($timeAtSpeed при $speed×)';
  }

  @override
  String bookPlayerChapterElapsed(String time) {
    return '$time главы';
  }

  @override
  String get bookPlayerPrevChapter => 'Предыдущая глава';

  @override
  String get bookPlayerNextChapter => 'Следующая глава';

  @override
  String bookPlayerBack(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Назад $countString секунды',
      many: 'Назад $countString секунд',
      few: 'Назад $countString секунды',
      one: 'Назад $countString секунду',
      zero: 'Назад $countString секунд',
    );
    return '$_temp0';
  }

  @override
  String bookPlayerForward(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Вперёд $countString секунды',
      many: 'Вперёд $countString секунд',
      few: 'Вперёд $countString секунды',
      one: 'Вперёд $countString секунду',
      zero: 'Вперёд $countString секунд',
    );
    return '$_temp0';
  }

  @override
  String get bookPlayerPlay => 'Играть';

  @override
  String get bookPlayerDockSpeed => 'скорость';

  @override
  String get bookPlayerEndOfChapter => 'конец гл.';

  @override
  String get bookPlayerDockTimer => 'таймер';

  @override
  String get bookPlayerDockChapters => 'главы';

  @override
  String get bookPlayerDockBookmark => 'закладка';

  @override
  String get booksActions => 'Действия с книгой';

  @override
  String get booksMarkFinished => 'Отметить прослушанной';

  @override
  String get booksMarkNotStarted => 'Отметить не начатой';

  @override
  String get booksDeleteConfirmTitle => 'Удалить книгу?';

  @override
  String get booksDeleteConfirmBody => 'Файлы книги будут удалены с телефона.';

  @override
  String get booksEmpty => 'Аудиокниг пока нет';

  @override
  String get booksEmptyFilter => 'Здесь пока пусто';

  @override
  String booksDurationFinished(String duration) {
    return '$duration · прослушана';
  }

  @override
  String get booksOpenPlayer => 'Открыть плеер книги';

  @override
  String get bookPlayerChapters => 'Главы';

  @override
  String get bookPlayerAddBookmark => 'Добавить закладку';

  @override
  String get bookPlayerBookmarkNote => 'Заметка';

  @override
  String get bookPlayerBookmarkSave => 'Сохранить';

  @override
  String get bookPlayerNoBookmarks => 'Закладок пока нет';

  @override
  String get bookPlayerDeleteBookmark => 'Удалить закладку';

  @override
  String get bookPlayerBookSeek => 'Позиция в книге';

  @override
  String get bookPlayerChapterSeek => 'Позиция в главе';

  @override
  String get bookPlayerNotFound => 'Книга не найдена';

  @override
  String get playlistsTitle => 'Плейлисты';

  @override
  String get playlistsNew => 'Новый плейлист';

  @override
  String get playlistsSmartSection => 'СОБИРАЮТСЯ САМИ';

  @override
  String get playlistsLiked => 'Понравившиеся';

  @override
  String get playlistsThisEvening => 'Под этот вечер';

  @override
  String get playlistsByContext => 'по контексту';

  @override
  String get playlistsDownloadedNotPlayed => 'Скачал, но не слушал';

  @override
  String get playlistsMine => 'МОИ';

  @override
  String get playlistsPlay => 'Играть плейлист';

  @override
  String get playlistsImportM3u => 'Импорт M3U';

  @override
  String get playlistsExport => 'Экспорт';

  @override
  String get playlistsRecentlyAdded => 'Недавно добавленные';

  @override
  String get playlistsFrequent => 'Часто слушаю';

  @override
  String get playlistsNeverPlayed => 'Ни разу не слушал';

  @override
  String get playlistsMoodSection => 'ПО НАСТРОЕНИЮ';

  @override
  String get playlistsMoodCalm => 'Спокойное';

  @override
  String get playlistsMoodEnergetic => 'Энергичное';

  @override
  String get playlistsMoodSad => 'Грустное';

  @override
  String get playlistsNameLabel => 'Название';

  @override
  String get playlistsCreate => 'Создать';

  @override
  String get playlistsSave => 'Сохранить';

  @override
  String get playlistsRename => 'Переименовать';

  @override
  String get playlistsDelete => 'Удалить плейлист';

  @override
  String get playlistsDeleteTitle => 'Удалить плейлист?';

  @override
  String playlistsDeleteBody(String name) {
    return '«$name» будет удалён. Треки останутся в библиотеке.';
  }

  @override
  String get playlistsChangeCover => 'Сменить обложку';

  @override
  String get playlistsExportM3u => 'Экспорт в M3U8';

  @override
  String get playlistsSort => 'Сортировка';

  @override
  String get playlistsSortManual => 'Свой порядок';

  @override
  String get playlistsEmpty => 'В плейлисте пока нет треков';

  @override
  String get playlistsNotFound => 'Плейлист не найден';

  @override
  String get playlistsCoverLabel => 'Обложка плейлиста';

  @override
  String playlistsAdded(int count) {
    return 'Добавлено: $count';
  }

  @override
  String playlistsDuplicateTitle(int existing, int total) {
    return 'Уже есть $existing из $total, добавить остальные?';
  }

  @override
  String playlistsDuplicateAllTitle(int total) {
    return 'Все $total уже в плейлисте. Добавить ещё раз?';
  }

  @override
  String get playlistsAddRest => 'Добавить остальные';

  @override
  String get playlistsAddAll => 'Добавить все';

  @override
  String playlistsImported(String name, int added, int unresolved) {
    return 'Импортировано «$name»: $added, не найдено: $unresolved';
  }

  @override
  String playlistsExported(String path) {
    return 'Экспортировано: $path';
  }

  @override
  String playlistsExportedMany(int count) {
    return 'Экспортировано плейлистов: $count';
  }

  @override
  String get playlistsError => 'Не удалось выполнить действие';

  @override
  String get playlistsRemovedTrack => 'Убрано из плейлиста';

  @override
  String get statsTitle => 'Я';

  @override
  String get statsTransfer => 'Перенос данных';

  @override
  String get statsSettings => 'Настройки';

  @override
  String get statsWeek => 'Неделя';

  @override
  String get statsMonth => 'Месяц';

  @override
  String get statsYear => 'Год';

  @override
  String get statsAllTime => 'Всё время';

  @override
  String get statsListenedLabel => 'слушали';

  @override
  String statsPlaysLabel(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'прослушивания',
      many: 'прослушиваний',
      few: 'прослушивания',
      one: 'прослушивание',
      zero: 'прослушиваний',
    );
    return '$_temp0';
  }

  @override
  String get statsLibraryLabel => 'библиотеки';

  @override
  String get statsMinutesPerDay => 'Минут в день';

  @override
  String get statsMoodMap => 'Карта настроения';

  @override
  String get statsMoodEnergetic => 'энергично';

  @override
  String get statsMoodBright => 'светло';

  @override
  String get statsTopArtists => 'Топ исполнителей';

  @override
  String get statsNeverOpened => 'Ни разу не открывались';

  @override
  String statsNeverOpenedCaption(String tracks, int percent) {
    return '$tracks · $percent% библиотеки';
  }

  @override
  String get statsForgottenFavorites => 'Забытые любимые';

  @override
  String statsForgottenCaption(String tracks, int days) {
    return '$tracks: много слушали, но > $days дней назад';
  }

  @override
  String get trackStatsTitle => 'О треке';

  @override
  String trackStatsPlaysLabel(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'прослушивания',
      many: 'прослушиваний',
      few: 'прослушивания',
      one: 'прослушивание',
      zero: 'прослушиваний',
    );
    return '$_temp0';
  }

  @override
  String get trackStatsTotalLabel => 'всего';

  @override
  String trackStatsQuickSkipsLabel(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'быстрых пропуска',
      many: 'быстрых пропусков',
      few: 'быстрых пропуска',
      one: 'быстрый пропуск',
      zero: 'быстрых пропусков',
    );
    return '$_temp0';
  }

  @override
  String trackStatsFirst(String date) {
    return 'Впервые: $date';
  }

  @override
  String trackStatsLast(String when) {
    return 'Последний раз: $when';
  }

  @override
  String get trackStatsByMonth => 'По месяцам';

  @override
  String get trackStatsWhenYouListen => 'Когда вы его слушаете';

  @override
  String get trackStatsEveningNight => 'Вечер, ночь';

  @override
  String get trackStatsCloudyRain => 'Пасмурно, дождь';

  @override
  String get trackStatsAutumnWinter => 'Осень, зима';

  @override
  String get trackStatsHome => 'Дома';

  @override
  String get trackStatsProfileHint =>
      'Профиль выраженный: волна ставит его вечером и в непогоду.';

  @override
  String get trackStatsWaveFromTrack => 'Волна от этого трека';

  @override
  String get statsScreenTitle => 'Статистика';

  @override
  String get statsPreviousPeriod => 'Предыдущий период';

  @override
  String get statsNextPeriod => 'Следующий период';

  @override
  String statsRange(String start, String end) {
    return '$start – $end';
  }

  @override
  String statsUniqueTracksLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'уникального трека',
      many: 'уникальных треков',
      few: 'уникальных трека',
      one: 'уникальный трек',
    );
    return '$_temp0';
  }

  @override
  String get statsHoursPerMonth => 'Часов в месяц';

  @override
  String statsChartSemantics(
    String title,
    String total,
    String peak,
    String date,
  ) {
    return '$title: всего $total. Больше всего — $peak, $date.';
  }

  @override
  String get statsPeriodEmpty => 'За этот период прослушиваний нет';

  @override
  String get statsTops => 'Топ';

  @override
  String get statsTopTracksTab => 'Треки';

  @override
  String get statsTopArtistsTab => 'Исполнители';

  @override
  String get statsTopAlbumsTab => 'Альбомы';

  @override
  String get statsTopFoldersTab => 'Папки';

  @override
  String statsTopRowSemantics(int rank, String name, String value) {
    return '$rank. $name, $value';
  }

  @override
  String get statsMoodEmpty => 'Треки ещё анализируются';

  @override
  String statsMoodSemantics(String tracks, String area) {
    return 'Карта настроения: $tracks. Больше всего времени — $area.';
  }

  @override
  String get statsMoodAreaEnergeticBright => 'энергично и светло';

  @override
  String get statsMoodAreaEnergeticDark => 'энергично и мрачно';

  @override
  String get statsMoodAreaCalmBright => 'спокойно и светло';

  @override
  String get statsMoodAreaCalmDark => 'спокойно и мрачно';

  @override
  String get statsActivity => 'Когда вы слушаете';

  @override
  String statsActivitySemantics(String day, int hour) {
    return 'Активность по дням и часам. Чаще всего — $day, $hour:00.';
  }

  @override
  String get statsLibraryShareTitle => 'Прослушано из библиотеки';

  @override
  String statsLibraryShareCaption(int listened, String total) {
    return '$listened из $total';
  }

  @override
  String get statsNeverOpenedEmpty => 'Вы открывали каждый трек';

  @override
  String get statsForgottenEmpty => 'Забытых любимых нет';

  @override
  String get statsShowMore => 'Показать ещё';

  @override
  String statsPlayTrack(String title) {
    return 'Играть «$title»';
  }

  @override
  String statsDeleteTrack(String title) {
    return 'Удалить «$title»';
  }

  @override
  String statsListensCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count прослушивания',
      many: '$count прослушиваний',
      few: '$count прослушивания',
      one: '$count прослушивание',
    );
    return '$_temp0';
  }

  @override
  String get statsAudiobooks => 'Аудиокниги';

  @override
  String statsBooksFinishedLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'книги дочитано',
      many: 'книг дочитано',
      few: 'книги дочитаны',
      one: 'книга дочитана',
    );
    return '$_temp0';
  }

  @override
  String get statsLoadError => 'Не удалось посчитать статистику';

  @override
  String get statsRetry => 'Повторить';

  @override
  String get trackStatsNever => 'ещё не слушали';

  @override
  String trackStatsCompletion(int percent) {
    return 'Дослушано до конца: $percent%';
  }

  @override
  String get trackStatsProfileStrong =>
      'Профиль выраженный: волна ставит его в такие моменты.';

  @override
  String get trackStatsProfileWeak =>
      'Профиль ровный: трек звучит в разное время.';

  @override
  String get trackStatsContextEmpty =>
      'Пока мало прослушиваний, чтобы понять, когда он звучит.';

  @override
  String trackStatsContextRow(String label, int percent) {
    return '$label: $percent%';
  }

  @override
  String get trackStatsSeasonWinter => 'Зима';

  @override
  String get trackStatsSeasonSpring => 'Весна';

  @override
  String get trackStatsSeasonSummer => 'Лето';

  @override
  String get trackStatsSeasonAutumn => 'Осень';

  @override
  String get trackStatsTempFrost => 'Мороз';

  @override
  String get trackStatsTempCold => 'Холодно';

  @override
  String get trackStatsTempCool => 'Прохладно';

  @override
  String get trackStatsTempWarm => 'Тепло';

  @override
  String get trackStatsTempHot => 'Жарко';

  @override
  String get trackStatsLight => 'Светло';

  @override
  String get trackStatsDark => 'Темно';

  @override
  String get trackStatsPlaceOther => 'В другом месте';

  @override
  String get trackStatsSimilar => 'Похожие треки';

  @override
  String get trackStatsMood => 'Настроение';

  @override
  String trackStatsMoodSemantics(String area) {
    return 'Настроение трека: $area';
  }

  @override
  String get trackStatsNotFound => 'Трек не найден';

  @override
  String trackStatsSampleRate(String khz) {
    return '$khz кГц';
  }

  @override
  String trackStatsBitrate(int kbps) {
    return '$kbps кбит/с';
  }

  @override
  String get discoverTitle => 'Обзор';

  @override
  String get discoverSubtitle =>
      'Что скачать — по вашей библиотеке. Обновлено сегодня.';

  @override
  String get discoverLegalSection => 'МОЖНО СКАЧАТЬ ЛЕГАЛЬНО';

  @override
  String discoverAlbumMeta(String artist, String tracks) {
    return '$artist · альбом · $tracks';
  }

  @override
  String discoverTrackMeta(String artist) {
    return '$artist · трек';
  }

  @override
  String discoverSimilarTo(String artists) {
    return 'Похоже на: $artists';
  }

  @override
  String get discoverDownload => 'Скачать';

  @override
  String get discoverDownloadAlbum => 'Скачать альбом';

  @override
  String get discoverFindYourself => 'НАЙДИТЕ САМИ';

  @override
  String get discoverCopyTitle => 'Скопировать название';

  @override
  String discoverReasonHaveAlbums(int owned, int total) {
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$totalString альбомов',
      one: '$totalString альбома',
    );
    return 'У вас $owned из $_temp0';
  }

  @override
  String discoverReasonListenedWith(String artist) {
    return 'Слушают вместе с $artist';
  }

  @override
  String get discoverReasonNewRelease => 'Новый релиз любимого исполнителя';

  @override
  String get discoverReasonEarlyAlbum => 'Ранний альбом, которого нет';

  @override
  String discoverArtistPrefix(String name) {
    return 'Исполнитель: $name';
  }

  @override
  String discoverSingleYear(String year) {
    return '(сингл, $year)';
  }

  @override
  String get discoverArtistsSection => 'ИСПОЛНИТЕЛИ';

  @override
  String get discoverRefresh => 'Обновить';

  @override
  String get discoverConsentTitle => 'Рекомендации из интернета';

  @override
  String get discoverConsentBody =>
      'Чтобы предложить новую музыку, приложение отправит в MusicBrainz, ListenBrainz, Jamendo и Internet Archive только имена ваших любимых исполнителей и названия альбомов. Файлы, теги, статистика и плейлисты остаются на телефоне. Ответы сохраняются на 7 дней, чтобы раздел работал без сети. Отключить можно в любой момент.';

  @override
  String get discoverConsentAllow => 'Разрешить';

  @override
  String get discoverConsentRevoke => 'Отключить рекомендации из интернета';

  @override
  String get discoverLoading => 'Ищем по вашей библиотеке…';

  @override
  String get discoverEmpty =>
      'Пока нечего предложить. Послушайте больше музыки — и список появится.';

  @override
  String get discoverOffline => 'Нет сети — показано из сохранённых данных';

  @override
  String get discoverError => 'Не удалось собрать список';

  @override
  String get discoverRetry => 'Повторить';

  @override
  String get discoverCopied => 'Скопировано';

  @override
  String discoverCopyLine(String line) {
    return 'Скачать: $line';
  }

  @override
  String get discoverDownloadFailed => 'Не удалось скачать';

  @override
  String get discoverDownloaded => 'Скачано';

  @override
  String discoverDownloadingPercent(String percent) {
    return 'Скачивание, $percent';
  }

  @override
  String get transferTitle => 'Перенос на новый телефон';

  @override
  String get transferSend => 'Отправить';

  @override
  String get transferReceive => 'Получить';

  @override
  String get transferWhat => 'Что перенести';

  @override
  String get transferListeningStats => 'Статистика прослушиваний';

  @override
  String get transferLikes => 'Лайки и дизлайки';

  @override
  String get transferPlaylistsQueue => 'Плейлисты и очередь';

  @override
  String get transferBookProgress => 'Прогресс аудиокниг';

  @override
  String get transferMoodModel => 'Анализ настроения и обученная модель';

  @override
  String get transferAudioFiles => 'Передать аудиофайлы';

  @override
  String transferAudioSize(String size, int minutes) {
    return '$size ГБ · ~$minutes мин';
  }

  @override
  String get transferQrTitle => 'QR-код для подключения';

  @override
  String get transferQrSubtitle => 'Отсканируйте на новом телефоне';

  @override
  String get transferQrBody =>
      'Оба телефона в одной Wi‑Fi сети. Соединение зашифровано, код одноразовый.';

  @override
  String get transferSaveFile => 'Сохранить файлом (.oxbak)';

  @override
  String get transferFootnote =>
      'На новом телефоне треки сопоставятся по пути, хэшу и тегам. Если файлы уже есть — переносится только статистика.';

  @override
  String get settingsTitle => 'Настройки';

  @override
  String get settingsPlaybackSection => 'ВОСПРОИЗВЕДЕНИЕ';

  @override
  String get settingsAudioFocus => 'Когда другое приложение берёт звук';

  @override
  String get settingsAudioFocusCaption => 'Например, запись видео';

  @override
  String get settingsAudioFocusValue => 'Играть, кроме звонков';

  @override
  String get settingsGapless => 'Gapless';

  @override
  String get settingsNormalization => 'Выравнивание громкости';

  @override
  String get settingsNormalizationAlbum => 'По альбому';

  @override
  String get settingsCrossfade => 'Кроссфейд';

  @override
  String settingsSeconds(int seconds) {
    return '$seconds с';
  }

  @override
  String get settingsSmartSection => 'УМНАЯ ЧАСТЬ';

  @override
  String get settingsMoodAnalysis => 'Анализ настроения';

  @override
  String settingsMoodWaitingCharge(String progress) {
    return '$progress · ждёт зарядки';
  }

  @override
  String get settingsRunNow => 'Запустить сейчас';

  @override
  String get settingsAnalyzeOnCharge => 'Анализировать только на зарядке';

  @override
  String get settingsPersonalModel => 'Персональная модель';

  @override
  String settingsModelTrained(int count, String when) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Обучена на $countString прослушиваниях · $when',
      many: 'Обучена на $countString прослушиваниях · $when',
      few: 'Обучена на $countString прослушиваниях · $when',
      one: 'Обучена на $countString прослушивании · $when',
      zero: 'Обучена на $countString прослушиваниях · $when',
    );
    return '$_temp0';
  }

  @override
  String get settingsExportTraining => 'Экспорт данных для обучения на ПК';

  @override
  String get settingsContextSection => 'КОНТЕКСТ';

  @override
  String get settingsWeatherLocation => 'Погода и геопозиция';

  @override
  String get settingsHomeWork => 'Дом и работа';

  @override
  String get settingsAutoDetected => 'Определены автоматически';

  @override
  String get settingsLibrarySection => 'БИБЛИОТЕКА';

  @override
  String get settingsFolders => 'Папки';

  @override
  String settingsFoldersExcluded(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString исключены',
      many: '$countString исключено',
      few: '$countString исключены',
      one: '$countString исключена',
      zero: '$countString исключено',
    );
    return '$_temp0';
  }

  @override
  String get settingsRescan => 'Пересканировать';

  @override
  String settingsVersion(String version) {
    return 'OxwaldPlayer $version · проверить обновления';
  }

  @override
  String get settingsOff => 'выкл';

  @override
  String get settingsQueueSection => 'ОЧЕРЕДЬ';

  @override
  String get settingsTimerSection => 'ТАЙМЕР СНА';

  @override
  String get settingsAppearanceSection => 'ВИД';

  @override
  String get settingsDataSection => 'ДАННЫЕ';

  @override
  String get settingsAboutSection => 'О ПРИЛОЖЕНИИ';

  @override
  String get settingsScanFolders => 'Сканировать папки';

  @override
  String get settingsExcludedFolders => 'Исключённые папки';

  @override
  String get settingsAddFolder => 'Добавить папку';

  @override
  String get settingsExcludeFolder => 'Исключить папку';

  @override
  String settingsRemoveFolder(String path) {
    return 'Убрать $path';
  }

  @override
  String get settingsNoFolders => 'Не выбраны — музыка ищется через MediaStore';

  @override
  String get settingsNoExcluded => 'Ничего не исключено';

  @override
  String get settingsMinDuration => 'Минимальная длительность';

  @override
  String get settingsMinDurationCaption => 'Файлы короче не считаются музыкой';

  @override
  String get settingsUseMediaStore => 'Использовать MediaStore';

  @override
  String get settingsUseMediaStoreCaption =>
      'Быстрый системный индекс; выбранные папки обходятся дополнительно';

  @override
  String get settingsRescanCaption => 'Найти новые и изменённые файлы';

  @override
  String get settingsScanPhaseEnumerating => 'Ищем файлы…';

  @override
  String get settingsScanPhaseProcessing => 'Читаем теги…';

  @override
  String get settingsScanPhaseFinishing => 'Сохраняем…';

  @override
  String settingsRescanResult(int added, int removed) {
    final intl.NumberFormat addedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String addedString = addedNumberFormat.format(added);
    final intl.NumberFormat removedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String removedString = removedNumberFormat.format(removed);

    return 'Новых: $addedString, удалено: $removedString';
  }

  @override
  String get settingsScanFailed => 'Не удалось просканировать';

  @override
  String get settingsReadFailed => 'Не удалось загрузить настройку';

  @override
  String get settingsReadRetry => 'Повторить';

  @override
  String get settingsFocusPause => 'Пауза';

  @override
  String get settingsFocusDuck => 'Приглушить';

  @override
  String get settingsFocusCallsNote =>
      'Во время звонков музыка всегда ставится на паузу';

  @override
  String get settingsDuckLevel => 'Громкость при приглушении';

  @override
  String get settingsGaplessCaption => 'Без паузы между треками альбома';

  @override
  String get settingsReplayGainOff => 'Выкл';

  @override
  String get settingsReplayGainTrack => 'По треку';

  @override
  String get settingsSkipBack => 'Перемотка назад';

  @override
  String get settingsSkipForward => 'Перемотка вперёд';

  @override
  String get settingsResumeRewind => 'Отмотать при продолжении';

  @override
  String get settingsBooksCaption => 'Для аудиокниг и кнопок в уведомлении';

  @override
  String get settingsDislikedExcluded => 'Не включать дизлайки в рандом';

  @override
  String get settingsSleepFade => 'Плавное затихание';

  @override
  String get settingsSimilarity => 'Похожесть в волне';

  @override
  String get settingsSimilarityMood => 'по настроению';

  @override
  String get settingsSimilaritySound => 'по звучанию';

  @override
  String settingsMoodAnalyzing(String progress) {
    return '$progress · идёт анализ';
  }

  @override
  String get settingsOnlineReco => 'Онлайн-рекомендации';

  @override
  String get settingsOnlineRecoCaption =>
      'Выкл: всё работает без сети. Вкл: отправляются только исполнители и названия треков — без файлов, статистики и места.';

  @override
  String get settingsOnlineRecoDialogTitle => 'Включить онлайн-рекомендации?';

  @override
  String get settingsOnlineRecoDialogBody =>
      'Чтобы подсказать, что скачать, приложение будет отправлять исполнителей и названия ваших любимых треков в открытые музыкальные каталоги. Файлы, история прослушиваний и геопозиция не передаются. Отключить можно в любой момент.';

  @override
  String get settingsAllow => 'Разрешить';

  @override
  String get settingsAutoLyrics => 'Загружать тексты по Wi‑Fi';

  @override
  String get settingsAutoLyricsCaption => 'Сохраняются как .lrc рядом с треком';

  @override
  String get settingsWeather => 'Погода';

  @override
  String get settingsWeatherCaption =>
      'Запрашивается по примерному месту, без аккаунта';

  @override
  String get settingsLocation => 'Геопозиция';

  @override
  String get settingsLocationCaption =>
      'Только на телефоне: узнаёт дом и работу. Никуда не отправляется.';

  @override
  String get settingsTheme => 'Тема';

  @override
  String get settingsThemeDark => 'Тёмная';

  @override
  String get settingsThemeLight => 'Светлая';

  @override
  String get settingsThemeSystem => 'Как в системе';

  @override
  String get settingsMaterialYou => 'Цвета Material You';

  @override
  String get settingsMaterialYouCaption => 'Акцент берётся из обоев';

  @override
  String get settingsDynamicBackground => 'Живой фон плеера';

  @override
  String get settingsDynamicBackgroundCaption => 'Цвет по обложке и настроению';

  @override
  String get settingsBackgroundIntensity => 'Яркость фона';

  @override
  String get settingsLanguage => 'Язык';

  @override
  String get settingsLanguageSystem => 'Как в системе';

  @override
  String get settingsLanguageRu => 'Русский';

  @override
  String get settingsLanguageEn => 'English';

  @override
  String get settingsTransferCaption => 'На новый телефон или файлом .oxbak';

  @override
  String get settingsCheckUpdates => 'Проверить обновления';

  @override
  String get settingsAppVersion => 'Версия';

  @override
  String get settingsLicenses => 'Лицензии';

  @override
  String get settingsLicensesCaption =>
      'Essentia — CC BY-NC-SA 4.0, шрифты Onest и Unbounded — OFL 1.1';

  @override
  String get settingsComingSoon => 'Скоро здесь можно будет перенести данные';

  @override
  String get onboardingAllowAccess => 'Разрешить доступ';

  @override
  String get onboardingAudioAccessCaption =>
      'Чтобы найти музыку и аудиокниги на телефоне';

  @override
  String get onboardingDenied => 'Доступ не выдан';

  @override
  String get onboardingOpenSettings => 'Открыть настройки';

  @override
  String get onboardingAllFiles => 'Все файлы';

  @override
  String get onboardingAllFilesCaption =>
      'Необязательно. Нужен для папок с .nomedia и редких форматов, которые Android не индексирует.';

  @override
  String get onboardingAllFilesAction => 'Открыть';

  @override
  String get onboardingNotifications => 'Уведомления';

  @override
  String get onboardingNotificationsCaption => 'Управление плеером из шторки';

  @override
  String onboardingRemoveFolder(String path) {
    return 'Убрать папку $path';
  }

  @override
  String get onboardingStartScan => 'Начать сканирование';

  @override
  String get onboardingScanDone => 'Готово';

  @override
  String get onboardingSkip => 'Пропустить';

  @override
  String get tagEditorAlbumArtist => 'Исполнитель альбома';

  @override
  String get tagEditorTrackNo => 'Номер трека';

  @override
  String get tagEditorDiscNo => 'Диск';

  @override
  String get tagEditorWrite => 'Записать';

  @override
  String get tagEditorPatternLabel => 'Шаблон';

  @override
  String get tagEditorPatternHelp =>
      'Подстановки: %artist% %title% %album% %track% %year% %disc%. Расширение файла игнорируется.';

  @override
  String get tagEditorPatternInvalid =>
      'Добавьте хотя бы одну подстановку, например %artist% - %title%';

  @override
  String get tagEditorApplyTemplate => 'Применить';

  @override
  String tagEditorTemplateResult(int matched, int total) {
    final intl.NumberFormat matchedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String matchedString = matchedNumberFormat.format(matched);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Подошло файлов: $matchedString из $totalString';
  }

  @override
  String get tagEditorTemplateNoMatch =>
      'Ни одно имя файла не подходит под шаблон';

  @override
  String get tagEditorPreviewTitle => 'Что изменится';

  @override
  String get tagEditorNoChanges => 'Изменений нет';

  @override
  String get tagEditorCoverReplacedLine => 'Обложка: заменена';

  @override
  String get tagEditorCoverRemovedLine => 'Обложка: удалена';

  @override
  String get tagEditorInvalidNumber => 'Только цифры';

  @override
  String get tagEditorWriting => 'Записываем теги…';

  @override
  String get tagEditorReportTitle => 'Результат';

  @override
  String get tagEditorUndoneTitle => 'Правка отменена';

  @override
  String tagEditorReportSummary(int ok, int failed) {
    final intl.NumberFormat okNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String okString = okNumberFormat.format(ok);
    final intl.NumberFormat failedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String failedString = failedNumberFormat.format(failed);

    return 'Записано: $okString, ошибок: $failedString';
  }

  @override
  String get tagEditorReportFailures => 'Не удалось записать';

  @override
  String get tagEditorDone => 'Готово';

  @override
  String get tagEditorUndoLast => 'Отменить последнюю правку';

  @override
  String tagEditorUndoConfirm(String tracks, String when) {
    return 'Вернуть теги $tracks, изменённых $when?';
  }

  @override
  String get tagEditorRestore => 'Вернуть';

  @override
  String get tagEditorPickTrackTitle => 'Взять обложку у трека';

  @override
  String get tagEditorTrackNoCover => 'У этого трека нет обложки';

  @override
  String get tagEditorLoadError => 'Не удалось загрузить треки';

  @override
  String get tagEditorCoverLabel => 'Обложка';

  @override
  String get transferFolders => 'Папки с аудио';

  @override
  String get transferShowQr => 'Показать QR-код';

  @override
  String get transferPreparing => 'Готовим данные…';

  @override
  String get transferWaiting => 'Ждём новый телефон…';

  @override
  String get transferCancel => 'Отмена';

  @override
  String get transferSending => 'Идёт передача';

  @override
  String get transferVerifying => 'Проверяем данные…';

  @override
  String get transferImporting => 'Переносим данные…';

  @override
  String get transferSentDone => 'Готово. Данные переданы на новый телефон.';

  @override
  String get transferSaved => 'Файл сохранён';

  @override
  String get transferShare => 'Поделиться';

  @override
  String get transferRetry => 'Повторить';

  @override
  String get transferScanHint => 'Наведите камеру на QR-код на старом телефоне';

  @override
  String get transferPickFile => 'Выбрать файл (.oxbak)';

  @override
  String get transferReceiveFootnote =>
      'Откройте «Отправить» на старом телефоне и отсканируйте код. Или выберите готовый файл .oxbak.';

  @override
  String get transferNotFound => 'Не найдены';

  @override
  String get transferDone => 'Готово';

  @override
  String get transferCameraDenied =>
      'Нет доступа к камере. Разрешите её в настройках или выберите файл.';

  @override
  String transferAudioRestored(int count) {
    return 'Скопировано аудиофайлов: $count';
  }

  @override
  String transferAndMore(int count) {
    return 'и ещё $count';
  }

  @override
  String updateAvailableTitle(String version) {
    return 'Доступна версия $version — скачать';
  }

  @override
  String get updateDownload => 'Скачать';

  @override
  String updateSnackAvailable(String version) {
    return 'Доступна версия $version';
  }

  @override
  String get updateSnackUpToDate => 'Установлена последняя версия';

  @override
  String get updateSnackFailed => 'Не удалось проверить обновления';

  @override
  String get meStats => 'Статистика';

  @override
  String get meEqualizer => 'Эквалайзер';

  @override
  String get settingsAnalysisLogTitle => 'Журнал анализа';

  @override
  String get settingsAnalysisLogNeverRun => 'Ещё не запускался';

  @override
  String get settingsAnalysisLogEmpty =>
      'Журнал пуст. Он заполнится после запуска анализа.';

  @override
  String get settingsAnalysisLogCopy => 'Копировать';

  @override
  String get settingsAnalysisLogCopied => 'Журнал скопирован';

  @override
  String get settingsAnalysisLogRefresh => 'Обновить';

  @override
  String get settingsAnalysisLogClear => 'Очистить';

  @override
  String get settingsAnalysisLogStartFailed => 'Не удалось запустить анализ';

  @override
  String get musicFoldersTree => 'Деревом';

  @override
  String musicAnalysisOpenSettings(int done, int total) {
    final intl.NumberFormat doneNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String doneString = doneNumberFormat.format(done);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Анализ настроения: $doneString из $totalString. Открыть настройки';
  }
}
