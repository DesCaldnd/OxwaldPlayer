import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ru'),
    Locale('en'),
  ];

  /// Brand wordmark
  ///
  /// In ru, this message translates to:
  /// **'OxwaldPlayer'**
  String get appName;

  /// No description provided for @accountTitle.
  ///
  /// In ru, this message translates to:
  /// **'Аккаунт OxwaldPass'**
  String get accountTitle;

  /// No description provided for @accountActivityCard.
  ///
  /// In ru, this message translates to:
  /// **'Продолжить в OxwaldPass'**
  String get accountActivityCard;

  /// No description provided for @accountActivityCardHint.
  ///
  /// In ru, this message translates to:
  /// **'Показывать название и прогресс текущей аудиокниги или трека в OxwaldPass.'**
  String get accountActivityCardHint;

  /// No description provided for @accountRequired.
  ///
  /// In ru, this message translates to:
  /// **'Войдите, чтобы пользоваться OxwaldPlayer и синхронизировать данные прослушивания.'**
  String get accountRequired;

  /// No description provided for @accountSignIn.
  ///
  /// In ru, this message translates to:
  /// **'Войти через OxwaldPass'**
  String get accountSignIn;

  /// No description provided for @accountLogin.
  ///
  /// In ru, this message translates to:
  /// **'Почта или имя пользователя'**
  String get accountLogin;

  /// No description provided for @accountPassword.
  ///
  /// In ru, this message translates to:
  /// **'Пароль'**
  String get accountPassword;

  /// No description provided for @accountTotp.
  ///
  /// In ru, this message translates to:
  /// **'Код двухфакторной защиты'**
  String get accountTotp;

  /// No description provided for @accountSignInPassword.
  ///
  /// In ru, this message translates to:
  /// **'Войти с паролем'**
  String get accountSignInPassword;

  /// No description provided for @accountSignInPasskey.
  ///
  /// In ru, this message translates to:
  /// **'Войти с ключом доступа'**
  String get accountSignInPasskey;

  /// No description provided for @accountOpenApproval.
  ///
  /// In ru, this message translates to:
  /// **'Открыть страницу входа'**
  String get accountOpenApproval;

  /// No description provided for @accountSignInFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось войти в OxwaldPass. Проверьте данные или попробуйте ещё раз.'**
  String get accountSignInFailed;

  /// No description provided for @accountSignOut.
  ///
  /// In ru, this message translates to:
  /// **'Выйти из аккаунта'**
  String get accountSignOut;

  /// No description provided for @accountOffline.
  ///
  /// In ru, this message translates to:
  /// **'Нет сети'**
  String get accountOffline;

  /// No description provided for @accountSyncTitle.
  ///
  /// In ru, this message translates to:
  /// **'Синхронизация прослушивания'**
  String get accountSyncTitle;

  /// No description provided for @accountSyncNow.
  ///
  /// In ru, this message translates to:
  /// **'Синхронизировать'**
  String get accountSyncNow;

  /// No description provided for @accountSyncReady.
  ///
  /// In ru, this message translates to:
  /// **'Статистика, оценки и прогресс аудиокниг синхронизированы.'**
  String get accountSyncReady;

  /// No description provided for @accountSyncFailed.
  ///
  /// In ru, this message translates to:
  /// **'Синхронизация не удалась. Повторите при подключении к сети.'**
  String get accountSyncFailed;

  /// No description provided for @accountSyncKeyRequired.
  ///
  /// In ru, this message translates to:
  /// **'Введите ключ восстановления, чтобы перенести данные на это устройство.'**
  String get accountSyncKeyRequired;

  /// No description provided for @accountSyncRecoveryKey.
  ///
  /// In ru, this message translates to:
  /// **'Ключ восстановления'**
  String get accountSyncRecoveryKey;

  /// No description provided for @accountSyncKeyHint.
  ///
  /// In ru, this message translates to:
  /// **'Сохраните этот ключ. Он открывает зашифрованные данные прослушивания на другом устройстве.'**
  String get accountSyncKeyHint;

  /// No description provided for @accountSyncEnable.
  ///
  /// In ru, this message translates to:
  /// **'Включить зашифрованную синхронизацию'**
  String get accountSyncEnable;

  /// No description provided for @accountSyncRestore.
  ///
  /// In ru, this message translates to:
  /// **'Восстановить по ключу'**
  String get accountSyncRestore;

  /// No description provided for @accountSyncWaitingForFiles.
  ///
  /// In ru, this message translates to:
  /// **'Часть данных появится после сканирования соответствующих аудиофайлов.'**
  String get accountSyncWaitingForFiles;

  /// No description provided for @commonBack.
  ///
  /// In ru, this message translates to:
  /// **'Назад'**
  String get commonBack;

  /// No description provided for @commonClose.
  ///
  /// In ru, this message translates to:
  /// **'Закрыть'**
  String get commonClose;

  /// No description provided for @commonCancel.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get commonCancel;

  /// No description provided for @commonMore.
  ///
  /// In ru, this message translates to:
  /// **'Ещё'**
  String get commonMore;

  /// No description provided for @commonSearch.
  ///
  /// In ru, this message translates to:
  /// **'Поиск'**
  String get commonSearch;

  /// No description provided for @commonPlay.
  ///
  /// In ru, this message translates to:
  /// **'Играть'**
  String get commonPlay;

  /// No description provided for @commonPause.
  ///
  /// In ru, this message translates to:
  /// **'Пауза'**
  String get commonPause;

  /// No description provided for @commonNext.
  ///
  /// In ru, this message translates to:
  /// **'Следующий'**
  String get commonNext;

  /// Next button label when next track is visible
  ///
  /// In ru, this message translates to:
  /// **'Следующий: {title}'**
  String commonNextWithTitle(String title);

  /// No description provided for @commonPrevious.
  ///
  /// In ru, this message translates to:
  /// **'Предыдущий'**
  String get commonPrevious;

  /// No description provided for @commonShuffle.
  ///
  /// In ru, this message translates to:
  /// **'Перемешать'**
  String get commonShuffle;

  /// No description provided for @commonWave.
  ///
  /// In ru, this message translates to:
  /// **'Волна'**
  String get commonWave;

  /// No description provided for @commonCollapse.
  ///
  /// In ru, this message translates to:
  /// **'Свернуть'**
  String get commonCollapse;

  /// No description provided for @commonDelete.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get commonDelete;

  /// No description provided for @commonSettings.
  ///
  /// In ru, this message translates to:
  /// **'Настройки'**
  String get commonSettings;

  /// Overflow button on a track row
  ///
  /// In ru, this message translates to:
  /// **'Действия с треком'**
  String get commonTrackActions;

  /// NEW badge
  ///
  /// In ru, this message translates to:
  /// **'Новое для вас'**
  String get commonNewForYou;

  /// Joins two meta parts with a middle dot
  ///
  /// In ru, this message translates to:
  /// **'{first} · {second}'**
  String commonMetaJoin(String first, String second);

  /// Joins two parts with a comma
  ///
  /// In ru, this message translates to:
  /// **'{first}, {second}'**
  String commonCommaJoin(String first, String second);

  /// Progress counter
  ///
  /// In ru, this message translates to:
  /// **'{done} / {total}'**
  String commonProgressOf(int done, int total);

  /// No description provided for @commonPercent.
  ///
  /// In ru, this message translates to:
  /// **'{percent}%'**
  String commonPercent(int percent);

  /// Formatted speed, value already localized (1,25)
  ///
  /// In ru, this message translates to:
  /// **'{value}×'**
  String commonSpeed(String value);

  /// Remaining time with U+2212
  ///
  /// In ru, this message translates to:
  /// **'−{time}'**
  String commonRemainingTime(String time);

  /// No description provided for @commonTracks.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{{count} треков} one{{count} трек} few{{count} трека} many{{count} треков} other{{count} трека}}'**
  String commonTracks(int count);

  /// No description provided for @commonAlbums.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{{count} альбомов} one{{count} альбом} few{{count} альбома} many{{count} альбомов} other{{count} альбома}}'**
  String commonAlbums(int count);

  /// No description provided for @commonFolders.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{{count} папок} one{{count} папка} few{{count} папки} many{{count} папок} other{{count} папки}}'**
  String commonFolders(int count);

  /// No description provided for @commonFiles.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{{count} файлов} one{{count} файл} few{{count} файла} many{{count} файлов} other{{count} файла}}'**
  String commonFiles(int count);

  /// No description provided for @commonBooks.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{{count} книг} one{{count} книга} few{{count} книги} many{{count} книг} other{{count} книги}}'**
  String commonBooks(int count);

  /// No description provided for @commonAudiobooks.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{{count} аудиокниг} one{{count} аудиокнига} few{{count} аудиокниги} many{{count} аудиокниг} other{{count} аудиокниги}}'**
  String commonAudiobooks(int count);

  /// No description provided for @commonEvents.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{{count} событий} one{{count} событие} few{{count} события} many{{count} событий} other{{count} события}}'**
  String commonEvents(int count);

  /// No description provided for @commonDurationHm.
  ///
  /// In ru, this message translates to:
  /// **'{hours} ч {minutes} мин'**
  String commonDurationHm(int hours, int minutes);

  /// No description provided for @commonDurationH.
  ///
  /// In ru, this message translates to:
  /// **'{hours} ч'**
  String commonDurationH(int hours);

  /// No description provided for @commonDurationM.
  ///
  /// In ru, this message translates to:
  /// **'{minutes} мин'**
  String commonDurationM(int minutes);

  /// No description provided for @commonDaysAgo.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{{count} дней назад} one{{count} день назад} few{{count} дня назад} many{{count} дней назад} other{{count} дня назад}}'**
  String commonDaysAgo(int count);

  /// No description provided for @commonMinutesAgo.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{{count} минут назад} one{{count} минуту назад} few{{count} минуты назад} many{{count} минут назад} other{{count} минуты назад}}'**
  String commonMinutesAgo(int count);

  /// No description provided for @commonYesterday.
  ///
  /// In ru, this message translates to:
  /// **'вчера'**
  String get commonYesterday;

  /// No description provided for @commonToday.
  ///
  /// In ru, this message translates to:
  /// **'сегодня'**
  String get commonToday;

  /// No description provided for @navMusic.
  ///
  /// In ru, this message translates to:
  /// **'Музыка'**
  String get navMusic;

  /// No description provided for @navBooks.
  ///
  /// In ru, this message translates to:
  /// **'Книги'**
  String get navBooks;

  /// No description provided for @navPlaylists.
  ///
  /// In ru, this message translates to:
  /// **'Плейлисты'**
  String get navPlaylists;

  /// No description provided for @navDiscover.
  ///
  /// In ru, this message translates to:
  /// **'Обзор'**
  String get navDiscover;

  /// No description provided for @navMe.
  ///
  /// In ru, this message translates to:
  /// **'Я'**
  String get navMe;

  /// Semantic label of the bottom navigation
  ///
  /// In ru, this message translates to:
  /// **'Разделы'**
  String get navSections;

  /// Semantic hint for tapping the mini player
  ///
  /// In ru, this message translates to:
  /// **'Открыть плеер'**
  String get miniPlayerOpen;

  /// No description provided for @miniPlayerNothing.
  ///
  /// In ru, this message translates to:
  /// **'Ничего не играет'**
  String get miniPlayerNothing;

  /// No description provided for @musicTitle.
  ///
  /// In ru, this message translates to:
  /// **'Музыка'**
  String get musicTitle;

  /// No description provided for @musicSort.
  ///
  /// In ru, this message translates to:
  /// **'Сортировка'**
  String get musicSort;

  /// Semantic label of segment chips
  ///
  /// In ru, this message translates to:
  /// **'Группировка'**
  String get musicGrouping;

  /// No description provided for @musicGroupRecommended.
  ///
  /// In ru, this message translates to:
  /// **'Рекомендованное'**
  String get musicGroupRecommended;

  /// No description provided for @musicGroupAll.
  ///
  /// In ru, this message translates to:
  /// **'Все'**
  String get musicGroupAll;

  /// No description provided for @musicGroupFolders.
  ///
  /// In ru, this message translates to:
  /// **'Папки'**
  String get musicGroupFolders;

  /// No description provided for @musicGroupArtists.
  ///
  /// In ru, this message translates to:
  /// **'Исполнители'**
  String get musicGroupArtists;

  /// No description provided for @musicGroupAlbums.
  ///
  /// In ru, this message translates to:
  /// **'Альбомы'**
  String get musicGroupAlbums;

  /// No description provided for @musicRecGreetingMorning.
  ///
  /// In ru, this message translates to:
  /// **'Доброе утро'**
  String get musicRecGreetingMorning;

  /// No description provided for @musicRecGreetingDay.
  ///
  /// In ru, this message translates to:
  /// **'Добрый день'**
  String get musicRecGreetingDay;

  /// No description provided for @musicRecGreetingEvening.
  ///
  /// In ru, this message translates to:
  /// **'Добрый вечер'**
  String get musicRecGreetingEvening;

  /// No description provided for @musicRecGreetingNight.
  ///
  /// In ru, this message translates to:
  /// **'Доброй ночи'**
  String get musicRecGreetingNight;

  /// No description provided for @musicRecContextForMood.
  ///
  /// In ru, this message translates to:
  /// **'Под настроение'**
  String get musicRecContextForMood;

  /// No description provided for @musicRecHeroSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'С чего начнём?'**
  String get musicRecHeroSubtitle;

  /// No description provided for @musicRecMoodForYou.
  ///
  /// In ru, this message translates to:
  /// **'Для вас'**
  String get musicRecMoodForYou;

  /// No description provided for @musicRecQuickPicksTitle.
  ///
  /// In ru, this message translates to:
  /// **'Быстрый старт'**
  String get musicRecQuickPicksTitle;

  /// No description provided for @musicRecQuickPicksSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Выберите трек — подберём продолжение'**
  String get musicRecQuickPicksSubtitle;

  /// No description provided for @musicRecPlayAll.
  ///
  /// In ru, this message translates to:
  /// **'Слушать всё'**
  String get musicRecPlayAll;

  /// No description provided for @musicRecMixesTitle.
  ///
  /// In ru, this message translates to:
  /// **'Миксы под обстановку'**
  String get musicRecMixesTitle;

  /// No description provided for @musicRecMixMomentTitle.
  ///
  /// In ru, this message translates to:
  /// **'Микс под момент'**
  String get musicRecMixMomentTitle;

  /// No description provided for @musicRecMixMomentSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Под текущее время и вкус'**
  String get musicRecMixMomentSubtitle;

  /// No description provided for @musicRecMixLongNotHeardTitle.
  ///
  /// In ru, this message translates to:
  /// **'Давно не слушали'**
  String get musicRecMixLongNotHeardTitle;

  /// No description provided for @musicRecMixLongNotHeardSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Знакомые, но редкие треки'**
  String get musicRecMixLongNotHeardSubtitle;

  /// No description provided for @musicRecMixFreshTitle.
  ///
  /// In ru, this message translates to:
  /// **'Свежее в библиотеке'**
  String get musicRecMixFreshTitle;

  /// No description provided for @musicRecMixFreshSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Недавно добавленные'**
  String get musicRecMixFreshSubtitle;

  /// No description provided for @musicRecMixMoodTitle.
  ///
  /// In ru, this message translates to:
  /// **'Волна: {mood}'**
  String musicRecMixMoodTitle(String mood);

  /// No description provided for @musicRecMixMoodSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Подборка по настроению'**
  String get musicRecMixMoodSubtitle;

  /// No description provided for @musicRecMixPlayLabel.
  ///
  /// In ru, this message translates to:
  /// **'Включить «{title}»'**
  String musicRecMixPlayLabel(String title);

  /// tracks = commonTracks(n)
  ///
  /// In ru, this message translates to:
  /// **'{tracks} · {hours} ч'**
  String musicSummary(String tracks, int hours);

  /// No description provided for @musicShuffle.
  ///
  /// In ru, this message translates to:
  /// **'Перемешать'**
  String get musicShuffle;

  /// No description provided for @musicWave.
  ///
  /// In ru, this message translates to:
  /// **'Волна'**
  String get musicWave;

  /// No description provided for @musicMoodAnalysisCharging.
  ///
  /// In ru, this message translates to:
  /// **'Анализ настроения · на зарядке'**
  String get musicMoodAnalysisCharging;

  /// No description provided for @musicTrackLikedSuffix.
  ///
  /// In ru, this message translates to:
  /// **'♥'**
  String get musicTrackLikedSuffix;

  /// No description provided for @musicTrackNeverPlayed.
  ///
  /// In ru, this message translates to:
  /// **'не играл'**
  String get musicTrackNeverPlayed;

  /// No description provided for @musicAlphabetIndex.
  ///
  /// In ru, this message translates to:
  /// **'Алфавитный указатель'**
  String get musicAlphabetIndex;

  /// No description provided for @musicSearchHint.
  ///
  /// In ru, this message translates to:
  /// **'Название, исполнитель, альбом, путь'**
  String get musicSearchHint;

  /// No description provided for @musicSearchClose.
  ///
  /// In ru, this message translates to:
  /// **'Закрыть поиск'**
  String get musicSearchClose;

  /// No description provided for @musicSearchEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Ничего не найдено'**
  String get musicSearchEmpty;

  /// No description provided for @musicEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Здесь пока нет треков'**
  String get musicEmpty;

  /// No description provided for @musicLoadError.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось загрузить библиотеку'**
  String get musicLoadError;

  /// No description provided for @musicSortSheetTitle.
  ///
  /// In ru, this message translates to:
  /// **'Сортировка и фильтр'**
  String get musicSortSheetTitle;

  /// No description provided for @musicSortSection.
  ///
  /// In ru, this message translates to:
  /// **'Сортировать по'**
  String get musicSortSection;

  /// No description provided for @musicSortByTitle.
  ///
  /// In ru, this message translates to:
  /// **'Название'**
  String get musicSortByTitle;

  /// No description provided for @musicSortByArtist.
  ///
  /// In ru, this message translates to:
  /// **'Исполнитель'**
  String get musicSortByArtist;

  /// No description provided for @musicSortByDateAdded.
  ///
  /// In ru, this message translates to:
  /// **'Дата добавления'**
  String get musicSortByDateAdded;

  /// No description provided for @musicSortByPlays.
  ///
  /// In ru, this message translates to:
  /// **'Прослушивания'**
  String get musicSortByPlays;

  /// No description provided for @musicSortByDuration.
  ///
  /// In ru, this message translates to:
  /// **'Длительность'**
  String get musicSortByDuration;

  /// No description provided for @musicSortByRating.
  ///
  /// In ru, this message translates to:
  /// **'Рейтинг'**
  String get musicSortByRating;

  /// No description provided for @musicSortAscending.
  ///
  /// In ru, this message translates to:
  /// **'По возрастанию'**
  String get musicSortAscending;

  /// No description provided for @musicSortDescending.
  ///
  /// In ru, this message translates to:
  /// **'По убыванию'**
  String get musicSortDescending;

  /// No description provided for @musicFilterSection.
  ///
  /// In ru, this message translates to:
  /// **'Показывать'**
  String get musicFilterSection;

  /// No description provided for @musicFilterAll.
  ///
  /// In ru, this message translates to:
  /// **'Все'**
  String get musicFilterAll;

  /// No description provided for @musicFilterNeverPlayed.
  ///
  /// In ru, this message translates to:
  /// **'Ни разу не играли'**
  String get musicFilterNeverPlayed;

  /// No description provided for @musicFilterLiked.
  ///
  /// In ru, this message translates to:
  /// **'С лайком'**
  String get musicFilterLiked;

  /// No description provided for @musicFilterHidden.
  ///
  /// In ru, this message translates to:
  /// **'Скрытые'**
  String get musicFilterHidden;

  /// No description provided for @musicMenuPlayNext.
  ///
  /// In ru, this message translates to:
  /// **'Играть далее'**
  String get musicMenuPlayNext;

  /// No description provided for @musicMenuAddToEnd.
  ///
  /// In ru, this message translates to:
  /// **'В конец очереди'**
  String get musicMenuAddToEnd;

  /// No description provided for @musicMenuAddToPlaylist.
  ///
  /// In ru, this message translates to:
  /// **'В плейлист'**
  String get musicMenuAddToPlaylist;

  /// No description provided for @musicMenuGoToArtist.
  ///
  /// In ru, this message translates to:
  /// **'Перейти к исполнителю'**
  String get musicMenuGoToArtist;

  /// No description provided for @musicMenuGoToAlbum.
  ///
  /// In ru, this message translates to:
  /// **'Перейти к альбому'**
  String get musicMenuGoToAlbum;

  /// No description provided for @musicMenuLike.
  ///
  /// In ru, this message translates to:
  /// **'Лайк'**
  String get musicMenuLike;

  /// No description provided for @musicMenuUnlike.
  ///
  /// In ru, this message translates to:
  /// **'Убрать лайк'**
  String get musicMenuUnlike;

  /// No description provided for @musicMenuHide.
  ///
  /// In ru, this message translates to:
  /// **'Скрыть'**
  String get musicMenuHide;

  /// No description provided for @musicMenuUnhide.
  ///
  /// In ru, this message translates to:
  /// **'Вернуть из скрытых'**
  String get musicMenuUnhide;

  /// No description provided for @musicMenuDeleteFile.
  ///
  /// In ru, this message translates to:
  /// **'Удалить файл'**
  String get musicMenuDeleteFile;

  /// No description provided for @musicDeleteConfirmTitle.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{Удалить {count} файл?} few{Удалить {count} файла?} many{Удалить {count} файлов?} other{Удалить {count} файла?}}'**
  String musicDeleteConfirmTitle(int count);

  /// No description provided for @musicDeleteConfirmBody.
  ///
  /// In ru, this message translates to:
  /// **'Файлы будут удалены с устройства. Это нельзя отменить.'**
  String get musicDeleteConfirmBody;

  /// No description provided for @musicSelectionActions.
  ///
  /// In ru, this message translates to:
  /// **'Действия с выбранными'**
  String get musicSelectionActions;

  /// No description provided for @foldersStorageRoot.
  ///
  /// In ru, this message translates to:
  /// **'Память'**
  String get foldersStorageRoot;

  /// No description provided for @foldersPlayFolder.
  ///
  /// In ru, this message translates to:
  /// **'Играть папку'**
  String get foldersPlayFolder;

  /// No description provided for @foldersShuffle.
  ///
  /// In ru, this message translates to:
  /// **'Вперемешку'**
  String get foldersShuffle;

  /// No description provided for @foldersTracksInFolder.
  ///
  /// In ru, this message translates to:
  /// **'ТРЕКИ В ПАПКЕ · {count}'**
  String foldersTracksInFolder(int count);

  /// No description provided for @albumsViewToggle.
  ///
  /// In ru, this message translates to:
  /// **'Вид: сетка или список'**
  String get albumsViewToggle;

  /// No description provided for @albumsSortByYear.
  ///
  /// In ru, this message translates to:
  /// **'По году'**
  String get albumsSortByYear;

  /// No description provided for @musicUnknownArtist.
  ///
  /// In ru, this message translates to:
  /// **'Неизвестный исполнитель'**
  String get musicUnknownArtist;

  /// No description provided for @musicUnknownAlbum.
  ///
  /// In ru, this message translates to:
  /// **'Без альбома'**
  String get musicUnknownAlbum;

  /// No description provided for @musicArtistsCount.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{{count} исполнителей} one{{count} исполнитель} few{{count} исполнителя} many{{count} исполнителей} other{{count} исполнителя}}'**
  String musicArtistsCount(int count);

  /// No description provided for @musicSortOptionName.
  ///
  /// In ru, this message translates to:
  /// **'По названию'**
  String get musicSortOptionName;

  /// No description provided for @musicSortOptionCount.
  ///
  /// In ru, this message translates to:
  /// **'По числу треков'**
  String get musicSortOptionCount;

  /// No description provided for @musicSortOptionPlays.
  ///
  /// In ru, this message translates to:
  /// **'По прослушиваниям'**
  String get musicSortOptionPlays;

  /// No description provided for @musicSortOptionArtist.
  ///
  /// In ru, this message translates to:
  /// **'По исполнителю'**
  String get musicSortOptionArtist;

  /// No description provided for @musicTracksSection.
  ///
  /// In ru, this message translates to:
  /// **'Треки · {count}'**
  String musicTracksSection(int count);

  /// No description provided for @musicFoldersEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Здесь нет папок'**
  String get musicFoldersEmpty;

  /// No description provided for @musicFolderPath.
  ///
  /// In ru, this message translates to:
  /// **'Путь к папке'**
  String get musicFolderPath;

  /// No description provided for @selectionCancel.
  ///
  /// In ru, this message translates to:
  /// **'Отменить выбор'**
  String get selectionCancel;

  /// No description provided for @selectionCount.
  ///
  /// In ru, this message translates to:
  /// **'Выбрано: {count}'**
  String selectionCount(int count);

  /// No description provided for @selectionSelectAll.
  ///
  /// In ru, this message translates to:
  /// **'Выбрать все'**
  String get selectionSelectAll;

  /// No description provided for @selectionAll.
  ///
  /// In ru, this message translates to:
  /// **'Все'**
  String get selectionAll;

  /// No description provided for @selectionPlay.
  ///
  /// In ru, this message translates to:
  /// **'Играть'**
  String get selectionPlay;

  /// No description provided for @selectionPlayNext.
  ///
  /// In ru, this message translates to:
  /// **'Далее'**
  String get selectionPlayNext;

  /// No description provided for @selectionPlayLast.
  ///
  /// In ru, this message translates to:
  /// **'В конец'**
  String get selectionPlayLast;

  /// No description provided for @selectionTags.
  ///
  /// In ru, this message translates to:
  /// **'Теги'**
  String get selectionTags;

  /// No description provided for @selectionAddToPlaylist.
  ///
  /// In ru, this message translates to:
  /// **'Добавить в плейлист'**
  String get selectionAddToPlaylist;

  /// No description provided for @selectionNewPlaylist.
  ///
  /// In ru, this message translates to:
  /// **'Новый плейлист'**
  String get selectionNewPlaylist;

  /// No description provided for @selectionDuplicateHint.
  ///
  /// In ru, this message translates to:
  /// **'В «{playlist}» уже есть {existing} из {total} — добавить остальные {rest}?'**
  String selectionDuplicateHint(
    String playlist,
    int existing,
    int total,
    int rest,
  );

  /// tracks = commonTracks(n)
  ///
  /// In ru, this message translates to:
  /// **'Теги · {tracks}'**
  String tagEditorTitle(String tracks);

  /// No description provided for @tagEditorChangedFields.
  ///
  /// In ru, this message translates to:
  /// **'Изменено полей: {count}'**
  String tagEditorChangedFields(int count);

  /// No description provided for @tagEditorFromGallery.
  ///
  /// In ru, this message translates to:
  /// **'Из галереи'**
  String get tagEditorFromGallery;

  /// No description provided for @tagEditorCopyFromTrack.
  ///
  /// In ru, this message translates to:
  /// **'Скопировать с трека…'**
  String get tagEditorCopyFromTrack;

  /// No description provided for @tagEditorRemoveCover.
  ///
  /// In ru, this message translates to:
  /// **'Удалить обложку'**
  String get tagEditorRemoveCover;

  /// No description provided for @tagEditorArtist.
  ///
  /// In ru, this message translates to:
  /// **'Исполнитель'**
  String get tagEditorArtist;

  /// No description provided for @tagEditorAlbum.
  ///
  /// In ru, this message translates to:
  /// **'Альбом'**
  String get tagEditorAlbum;

  /// No description provided for @tagEditorTrackTitle.
  ///
  /// In ru, this message translates to:
  /// **'Название'**
  String get tagEditorTrackTitle;

  /// No description provided for @tagEditorYear.
  ///
  /// In ru, this message translates to:
  /// **'Год'**
  String get tagEditorYear;

  /// No description provided for @tagEditorGenre.
  ///
  /// In ru, this message translates to:
  /// **'Жанр'**
  String get tagEditorGenre;

  /// Placeholder for mixed values
  ///
  /// In ru, this message translates to:
  /// **'‹разные›'**
  String get tagEditorMixed;

  /// No description provided for @tagEditorNumberSequentially.
  ///
  /// In ru, this message translates to:
  /// **'Номера по порядку'**
  String get tagEditorNumberSequentially;

  /// No description provided for @tagEditorFromFileName.
  ///
  /// In ru, this message translates to:
  /// **'Из имени файла'**
  String get tagEditorFromFileName;

  /// No description provided for @tagEditorPreview.
  ///
  /// In ru, this message translates to:
  /// **'Предпросмотр'**
  String get tagEditorPreview;

  /// No description provided for @tagEditorAndMore.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{и ещё {count} треков} one{и ещё {count} трек} few{и ещё {count} трека} many{и ещё {count} треков} other{и ещё {count} трека}}'**
  String tagEditorAndMore(int count);

  /// No description provided for @tagEditorSaveToFiles.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{Сохранить в {count} файлов} one{Сохранить в {count} файл} few{Сохранить в {count} файла} many{Сохранить в {count} файлов} other{Сохранить в {count} файла}}'**
  String tagEditorSaveToFiles(int count);

  /// No description provided for @onboardingTitle.
  ///
  /// In ru, this message translates to:
  /// **'Найдём вашу музыку'**
  String get onboardingTitle;

  /// No description provided for @onboardingSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Всё хранится и анализируется только на телефоне.'**
  String get onboardingSubtitle;

  /// No description provided for @onboardingAudioAccess.
  ///
  /// In ru, this message translates to:
  /// **'Доступ к аудио'**
  String get onboardingAudioAccess;

  /// No description provided for @onboardingGranted.
  ///
  /// In ru, this message translates to:
  /// **'Разрешено'**
  String get onboardingGranted;

  /// No description provided for @onboardingScanFolders.
  ///
  /// In ru, this message translates to:
  /// **'Папки для сканирования'**
  String get onboardingScanFolders;

  /// No description provided for @onboardingAddFolder.
  ///
  /// In ru, this message translates to:
  /// **'+ Папка'**
  String get onboardingAddFolder;

  /// No description provided for @onboardingSkipShort.
  ///
  /// In ru, this message translates to:
  /// **'Не считать музыкой файлы короче {seconds} с'**
  String onboardingSkipShort(int seconds);

  /// No description provided for @onboardingContext.
  ///
  /// In ru, this message translates to:
  /// **'Контекст для рекомендаций'**
  String get onboardingContext;

  /// No description provided for @onboardingContextCaption.
  ///
  /// In ru, this message translates to:
  /// **'Погода, время, место — чтобы угадывать настроение'**
  String get onboardingContextCaption;

  /// No description provided for @onboardingLocationWeather.
  ///
  /// In ru, this message translates to:
  /// **'Геопозиция и погода'**
  String get onboardingLocationWeather;

  /// No description provided for @onboardingWorkCalendar.
  ///
  /// In ru, this message translates to:
  /// **'Производственный календарь'**
  String get onboardingWorkCalendar;

  /// No description provided for @onboardingScanning.
  ///
  /// In ru, this message translates to:
  /// **'Сканирование…'**
  String get onboardingScanning;

  /// tracks = commonTracks, books = commonAudiobooks
  ///
  /// In ru, this message translates to:
  /// **'Найдено: {tracks}, {books}'**
  String onboardingFound(String tracks, String books);

  /// No description provided for @onboardingGoToMusic.
  ///
  /// In ru, this message translates to:
  /// **'Перейти к музыке'**
  String get onboardingGoToMusic;

  /// No description provided for @playerCollapse.
  ///
  /// In ru, this message translates to:
  /// **'Свернуть'**
  String get playerCollapse;

  /// No description provided for @playerWaveOverline.
  ///
  /// In ru, this message translates to:
  /// **'ВОЛНА'**
  String get playerWaveOverline;

  /// No description provided for @playerWaveSource.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{по {count} вашим трекам} one{по {count} вашему треку} few{по {count} вашим трекам} many{по {count} вашим трекам} other{по {count} вашим трекам}}'**
  String playerWaveSource(int count);

  /// No description provided for @playerTrackMenu.
  ///
  /// In ru, this message translates to:
  /// **'Меню трека'**
  String get playerTrackMenu;

  /// No description provided for @playerContextEvening.
  ///
  /// In ru, this message translates to:
  /// **'Вечер'**
  String get playerContextEvening;

  /// No description provided for @playerContextWeekday.
  ///
  /// In ru, this message translates to:
  /// **'Будний'**
  String get playerContextWeekday;

  /// No description provided for @playerContextWeather.
  ///
  /// In ru, this message translates to:
  /// **'{condition}, {temperature}°'**
  String playerContextWeather(String condition, int temperature);

  /// No description provided for @playerWeatherCloudy.
  ///
  /// In ru, this message translates to:
  /// **'Пасмурно'**
  String get playerWeatherCloudy;

  /// No description provided for @playerDislike.
  ///
  /// In ru, this message translates to:
  /// **'Дизлайк'**
  String get playerDislike;

  /// No description provided for @playerLike.
  ///
  /// In ru, this message translates to:
  /// **'Лайк'**
  String get playerLike;

  /// No description provided for @playerShuffle.
  ///
  /// In ru, this message translates to:
  /// **'Перемешать'**
  String get playerShuffle;

  /// No description provided for @playerPrevious.
  ///
  /// In ru, this message translates to:
  /// **'Предыдущий'**
  String get playerPrevious;

  /// No description provided for @playerPause.
  ///
  /// In ru, this message translates to:
  /// **'Пауза'**
  String get playerPause;

  /// No description provided for @playerPlay.
  ///
  /// In ru, this message translates to:
  /// **'Играть'**
  String get playerPlay;

  /// No description provided for @playerNext.
  ///
  /// In ru, this message translates to:
  /// **'Следующий'**
  String get playerNext;

  /// No description provided for @playerRepeatAll.
  ///
  /// In ru, this message translates to:
  /// **'Повтор: все'**
  String get playerRepeatAll;

  /// No description provided for @playerRepeatOne.
  ///
  /// In ru, this message translates to:
  /// **'Повтор: один'**
  String get playerRepeatOne;

  /// No description provided for @playerRepeatOff.
  ///
  /// In ru, this message translates to:
  /// **'Повтор: выкл'**
  String get playerRepeatOff;

  /// No description provided for @playerDockSpeed.
  ///
  /// In ru, this message translates to:
  /// **'скорость'**
  String get playerDockSpeed;

  /// No description provided for @playerDockTimer.
  ///
  /// In ru, this message translates to:
  /// **'таймер'**
  String get playerDockTimer;

  /// No description provided for @playerDockWave.
  ///
  /// In ru, this message translates to:
  /// **'волна'**
  String get playerDockWave;

  /// No description provided for @playerDockQueue.
  ///
  /// In ru, this message translates to:
  /// **'очередь'**
  String get playerDockQueue;

  /// No description provided for @playerPlayingFrom.
  ///
  /// In ru, this message translates to:
  /// **'ИГРАЕТ ИЗ'**
  String get playerPlayingFrom;

  /// No description provided for @playerLongNotHeard.
  ///
  /// In ru, this message translates to:
  /// **'Давно не слушали'**
  String get playerLongNotHeard;

  /// No description provided for @playerOpenArtist.
  ///
  /// In ru, this message translates to:
  /// **'Открыть исполнителя'**
  String get playerOpenArtist;

  /// No description provided for @playerSeek.
  ///
  /// In ru, this message translates to:
  /// **'Позиция в треке'**
  String get playerSeek;

  /// No description provided for @playerContextMorning.
  ///
  /// In ru, this message translates to:
  /// **'Утро'**
  String get playerContextMorning;

  /// No description provided for @playerContextDay.
  ///
  /// In ru, this message translates to:
  /// **'День'**
  String get playerContextDay;

  /// No description provided for @playerContextNight.
  ///
  /// In ru, this message translates to:
  /// **'Ночь'**
  String get playerContextNight;

  /// No description provided for @playerContextWeekend.
  ///
  /// In ru, this message translates to:
  /// **'Выходной'**
  String get playerContextWeekend;

  /// No description provided for @playerContextHoliday.
  ///
  /// In ru, this message translates to:
  /// **'Праздник'**
  String get playerContextHoliday;

  /// No description provided for @playerWeatherClear.
  ///
  /// In ru, this message translates to:
  /// **'Ясно'**
  String get playerWeatherClear;

  /// No description provided for @playerWeatherRain.
  ///
  /// In ru, this message translates to:
  /// **'Дождь'**
  String get playerWeatherRain;

  /// No description provided for @playerWeatherSnow.
  ///
  /// In ru, this message translates to:
  /// **'Снег'**
  String get playerWeatherSnow;

  /// No description provided for @playerWeatherPartlyCloudy.
  ///
  /// In ru, this message translates to:
  /// **'Облачно'**
  String get playerWeatherPartlyCloudy;

  /// No description provided for @playerWeatherFog.
  ///
  /// In ru, this message translates to:
  /// **'Туман'**
  String get playerWeatherFog;

  /// No description provided for @playerContextShortened.
  ///
  /// In ru, this message translates to:
  /// **'Сокращённый'**
  String get playerContextShortened;

  /// No description provided for @playerPlaceHome.
  ///
  /// In ru, this message translates to:
  /// **'Дома'**
  String get playerPlaceHome;

  /// No description provided for @playerPlaceWork.
  ///
  /// In ru, this message translates to:
  /// **'На работе'**
  String get playerPlaceWork;

  /// No description provided for @playerPlaceOnTheRoad.
  ///
  /// In ru, this message translates to:
  /// **'В дороге'**
  String get playerPlaceOnTheRoad;

  /// No description provided for @playerPlaceOtherCity.
  ///
  /// In ru, this message translates to:
  /// **'В другом городе'**
  String get playerPlaceOtherCity;

  /// No description provided for @playerPlaceAbroad.
  ///
  /// In ru, this message translates to:
  /// **'За границей'**
  String get playerPlaceAbroad;

  /// No description provided for @playerOutputHeadphones.
  ///
  /// In ru, this message translates to:
  /// **'Наушники'**
  String get playerOutputHeadphones;

  /// No description provided for @playerOutputBluetoothSpeaker.
  ///
  /// In ru, this message translates to:
  /// **'Колонка'**
  String get playerOutputBluetoothSpeaker;

  /// No description provided for @playerOutputCar.
  ///
  /// In ru, this message translates to:
  /// **'Машина'**
  String get playerOutputCar;

  /// No description provided for @playerOutputSpeaker.
  ///
  /// In ru, this message translates to:
  /// **'Динамик'**
  String get playerOutputSpeaker;

  /// Weather chip; temperature already signed (+6, −3)
  ///
  /// In ru, this message translates to:
  /// **'{condition}, {temperature}°'**
  String playerContextWeatherSigned(String condition, String temperature);

  /// No description provided for @playerTimerActive.
  ///
  /// In ru, this message translates to:
  /// **'Таймер включён'**
  String get playerTimerActive;

  /// No description provided for @playerTimerRemaining.
  ///
  /// In ru, this message translates to:
  /// **'Осталось {time}'**
  String playerTimerRemaining(String time);

  /// No description provided for @playerTimerTracksLeft.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{Осталось {count} треков} one{Остался {count} трек} few{Осталось {count} трека} many{Осталось {count} треков} other{Осталось {count} трека}}'**
  String playerTimerTracksLeft(int count);

  /// No description provided for @playerTimerEndOfTrackActive.
  ///
  /// In ru, this message translates to:
  /// **'Остановится в конце трека или главы'**
  String get playerTimerEndOfTrackActive;

  /// No description provided for @playerTimerCancel.
  ///
  /// In ru, this message translates to:
  /// **'Отменить'**
  String get playerTimerCancel;

  /// No description provided for @playerTimerExtend.
  ///
  /// In ru, this message translates to:
  /// **'+{minutes} мин'**
  String playerTimerExtend(int minutes);

  /// No description provided for @playerTimerExtendLabel.
  ///
  /// In ru, this message translates to:
  /// **'Продлить на {minutes} мин'**
  String playerTimerExtendLabel(int minutes);

  /// Fractional hours preset, value localized (1,5)
  ///
  /// In ru, this message translates to:
  /// **'{value} ч'**
  String playerTimerHours(String value);

  /// No description provided for @playerTimerFadeInfo.
  ///
  /// In ru, this message translates to:
  /// **'Громкость плавно снижается перед остановкой'**
  String get playerTimerFadeInfo;

  /// No description provided for @playerDockTimerTracks.
  ///
  /// In ru, this message translates to:
  /// **'{count} тр.'**
  String playerDockTimerTracks(int count);

  /// No description provided for @playerDockTimerEnd.
  ///
  /// In ru, this message translates to:
  /// **'конец'**
  String get playerDockTimerEnd;

  /// No description provided for @playerModesSourceNormalHint.
  ///
  /// In ru, this message translates to:
  /// **'Играет только то, что вы выбрали.'**
  String get playerModesSourceNormalHint;

  /// No description provided for @playerModesSourceWaveHint.
  ///
  /// In ru, this message translates to:
  /// **'Когда очередь закончится, волна продолжит похожими треками.'**
  String get playerModesSourceWaveHint;

  /// No description provided for @playerModesOrderInOrderHint.
  ///
  /// In ru, this message translates to:
  /// **'Как в альбоме, папке или плейлисте.'**
  String get playerModesOrderInOrderHint;

  /// No description provided for @playerModesOrderShuffleHint.
  ///
  /// In ru, this message translates to:
  /// **'Честный рандом: каждый трек прозвучит один раз.'**
  String get playerModesOrderShuffleHint;

  /// No description provided for @playerModesRepeatOffHint.
  ///
  /// In ru, this message translates to:
  /// **'После последнего трека воспроизведение остановится.'**
  String get playerModesRepeatOffHint;

  /// No description provided for @playerModesRepeatAllHint.
  ///
  /// In ru, this message translates to:
  /// **'Очередь начнётся заново.'**
  String get playerModesRepeatAllHint;

  /// No description provided for @playerModesRepeatOneHint.
  ///
  /// In ru, this message translates to:
  /// **'Текущий трек играет по кругу.'**
  String get playerModesRepeatOneHint;

  /// No description provided for @playerModesRepeatOnePriority.
  ///
  /// In ru, this message translates to:
  /// **'«Повтор: один» главнее порядка и источника: пока он включён, звучит текущий трек.'**
  String get playerModesRepeatOnePriority;

  /// No description provided for @moodDark.
  ///
  /// In ru, this message translates to:
  /// **'тёмное'**
  String get moodDark;

  /// No description provided for @moodEpic.
  ///
  /// In ru, this message translates to:
  /// **'эпичное'**
  String get moodEpic;

  /// No description provided for @moodGloomy.
  ///
  /// In ru, this message translates to:
  /// **'мрачное'**
  String get moodGloomy;

  /// No description provided for @moodMelancholic.
  ///
  /// In ru, this message translates to:
  /// **'меланхоличное'**
  String get moodMelancholic;

  /// No description provided for @moodSlow.
  ///
  /// In ru, this message translates to:
  /// **'медленное'**
  String get moodSlow;

  /// No description provided for @moodFemaleVocal.
  ///
  /// In ru, this message translates to:
  /// **'женский вокал'**
  String get moodFemaleVocal;

  /// No description provided for @queueBackToPlayer.
  ///
  /// In ru, this message translates to:
  /// **'Назад к плееру'**
  String get queueBackToPlayer;

  /// No description provided for @queueTitle.
  ///
  /// In ru, this message translates to:
  /// **'Очередь'**
  String get queueTitle;

  /// No description provided for @queueMore.
  ///
  /// In ru, this message translates to:
  /// **'Ещё'**
  String get queueMore;

  /// No description provided for @queueWave.
  ///
  /// In ru, this message translates to:
  /// **'Волна'**
  String get queueWave;

  /// No description provided for @queueShuffle.
  ///
  /// In ru, this message translates to:
  /// **'Рандом'**
  String get queueShuffle;

  /// No description provided for @queueRepeatAll.
  ///
  /// In ru, this message translates to:
  /// **'Повтор: все'**
  String get queueRepeatAll;

  /// No description provided for @queueRepeatOff.
  ///
  /// In ru, this message translates to:
  /// **'Повтор: выкл'**
  String get queueRepeatOff;

  /// No description provided for @queueNowPlaying.
  ///
  /// In ru, this message translates to:
  /// **'СЕЙЧАС ИГРАЕТ'**
  String get queueNowPlaying;

  /// No description provided for @queueHistory.
  ///
  /// In ru, this message translates to:
  /// **'Прослушано'**
  String get queueHistory;

  /// No description provided for @queueAddedByYou.
  ///
  /// In ru, this message translates to:
  /// **'ДОБАВЛЕНО ВАМИ · {count}'**
  String queueAddedByYou(int count);

  /// No description provided for @queueCountedInWave.
  ///
  /// In ru, this message translates to:
  /// **'учтено в волне'**
  String get queueCountedInWave;

  /// No description provided for @queueWaveByTracks.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{ВОЛНА · ПО {count} ТРЕКАМ} one{ВОЛНА · ПО {count} ТРЕКУ} few{ВОЛНА · ПО {count} ТРЕКАМ} many{ВОЛНА · ПО {count} ТРЕКАМ} other{ВОЛНА · ПО {count} ТРЕКАМ}}'**
  String queueWaveByTracks(int count);

  /// No description provided for @queueNewShare.
  ///
  /// In ru, this message translates to:
  /// **'новое ≈ {percent}%'**
  String queueNewShare(int percent);

  /// No description provided for @queueDrag.
  ///
  /// In ru, this message translates to:
  /// **'Перетащить'**
  String get queueDrag;

  /// No description provided for @queueDelete.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get queueDelete;

  /// No description provided for @queueLongNotPlayed.
  ///
  /// In ru, this message translates to:
  /// **'давно не слушали'**
  String get queueLongNotPlayed;

  /// No description provided for @queueNewForYou.
  ///
  /// In ru, this message translates to:
  /// **'новое для вас'**
  String get queueNewForYou;

  /// No description provided for @queueClearNext.
  ///
  /// In ru, this message translates to:
  /// **'Очистить следующие'**
  String get queueClearNext;

  /// No description provided for @queueToPlaylist.
  ///
  /// In ru, this message translates to:
  /// **'В плейлист'**
  String get queueToPlaylist;

  /// No description provided for @queueNextLabel.
  ///
  /// In ru, this message translates to:
  /// **'следующий'**
  String get queueNextLabel;

  /// No description provided for @queueRemove.
  ///
  /// In ru, this message translates to:
  /// **'Убрать из очереди'**
  String get queueRemove;

  /// No description provided for @queueSurpriseTitle.
  ///
  /// In ru, this message translates to:
  /// **'Дальше — сюрприз'**
  String get queueSurpriseTitle;

  /// tracks = commonTracks(n)
  ///
  /// In ru, this message translates to:
  /// **'Ещё {tracks} из «{source}» в случайном порядке. Каждый прозвучит один раз.'**
  String queueSurpriseBody(String tracks, String source);

  /// No description provided for @queueAllTracksSource.
  ///
  /// In ru, this message translates to:
  /// **'Все треки'**
  String get queueAllTracksSource;

  /// No description provided for @queueShowOnce.
  ///
  /// In ru, this message translates to:
  /// **'Показать один раз'**
  String get queueShowOnce;

  /// No description provided for @queueReshuffle.
  ///
  /// In ru, this message translates to:
  /// **'Перемешать заново'**
  String get queueReshuffle;

  /// No description provided for @queueHideShuffled.
  ///
  /// In ru, this message translates to:
  /// **'Скрывать перемешанную очередь'**
  String get queueHideShuffled;

  /// No description provided for @queueHideShuffledCaption.
  ///
  /// In ru, this message translates to:
  /// **'Следующий трек не виден и в уведомлении'**
  String get queueHideShuffledCaption;

  /// No description provided for @queueNextFrom.
  ///
  /// In ru, this message translates to:
  /// **'Далее из: {source}'**
  String queueNextFrom(String source);

  /// No description provided for @queueNextUp.
  ///
  /// In ru, this message translates to:
  /// **'Далее'**
  String get queueNextUp;

  /// No description provided for @queueRecommendations.
  ///
  /// In ru, this message translates to:
  /// **'Рекомендации'**
  String get queueRecommendations;

  /// No description provided for @queueRepeatOne.
  ///
  /// In ru, this message translates to:
  /// **'Повтор: один'**
  String get queueRepeatOne;

  /// No description provided for @queuePlayNext.
  ///
  /// In ru, this message translates to:
  /// **'Играть далее'**
  String get queuePlayNext;

  /// No description provided for @queueMoveToStart.
  ///
  /// In ru, this message translates to:
  /// **'В начало'**
  String get queueMoveToStart;

  /// No description provided for @queueMoveToEnd.
  ///
  /// In ru, this message translates to:
  /// **'В конец'**
  String get queueMoveToEnd;

  /// No description provided for @queueMoveUp.
  ///
  /// In ru, this message translates to:
  /// **'Выше'**
  String get queueMoveUp;

  /// No description provided for @queueMoveDown.
  ///
  /// In ru, this message translates to:
  /// **'Ниже'**
  String get queueMoveDown;

  /// No description provided for @queueSimilar.
  ///
  /// In ru, this message translates to:
  /// **'Похожие'**
  String get queueSimilar;

  /// No description provided for @queueSaveAsPlaylist.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить как плейлист'**
  String get queueSaveAsPlaylist;

  /// No description provided for @queueRemoved.
  ///
  /// In ru, this message translates to:
  /// **'Убрано из очереди: {count}'**
  String queueRemoved(int count);

  /// No description provided for @queueUndo.
  ///
  /// In ru, this message translates to:
  /// **'Отменить'**
  String get queueUndo;

  /// No description provided for @queueHideAgain.
  ///
  /// In ru, this message translates to:
  /// **'Скрыть снова'**
  String get queueHideAgain;

  /// No description provided for @queueEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Очередь пуста'**
  String get queueEmpty;

  /// No description provided for @speedClose.
  ///
  /// In ru, this message translates to:
  /// **'Закрыть'**
  String get speedClose;

  /// No description provided for @speedShort.
  ///
  /// In ru, this message translates to:
  /// **'Скорость'**
  String get speedShort;

  /// No description provided for @speedTitle.
  ///
  /// In ru, this message translates to:
  /// **'Скорость воспроизведения'**
  String get speedTitle;

  /// No description provided for @speedSlower.
  ///
  /// In ru, this message translates to:
  /// **'Медленнее на {step}'**
  String speedSlower(String step);

  /// No description provided for @speedFaster.
  ///
  /// In ru, this message translates to:
  /// **'Быстрее на {step}'**
  String speedFaster(String step);

  /// No description provided for @speedNormal.
  ///
  /// In ru, this message translates to:
  /// **'Обычная'**
  String get speedNormal;

  /// No description provided for @speedKeepPitch.
  ///
  /// In ru, this message translates to:
  /// **'Сохранять тон'**
  String get speedKeepPitch;

  /// No description provided for @speedKeepPitchCaption.
  ///
  /// In ru, this message translates to:
  /// **'Голос не становится выше'**
  String get speedKeepPitchCaption;

  /// No description provided for @speedFootnote.
  ///
  /// In ru, this message translates to:
  /// **'Для музыки — общая скорость. У каждой книги — своя.'**
  String get speedFootnote;

  /// No description provided for @timerTitle.
  ///
  /// In ru, this message translates to:
  /// **'Таймер сна'**
  String get timerTitle;

  /// No description provided for @timerByTime.
  ///
  /// In ru, this message translates to:
  /// **'По времени'**
  String get timerByTime;

  /// No description provided for @timerByTracks.
  ///
  /// In ru, this message translates to:
  /// **'По трекам'**
  String get timerByTracks;

  /// No description provided for @timerMinutesUnit.
  ///
  /// In ru, this message translates to:
  /// **'мин'**
  String get timerMinutesUnit;

  /// No description provided for @timerEndOfTrack.
  ///
  /// In ru, this message translates to:
  /// **'Конец трека / главы'**
  String get timerEndOfTrack;

  /// No description provided for @timerStopAfterTracks.
  ///
  /// In ru, this message translates to:
  /// **'По трекам: остановить после'**
  String get timerStopAfterTracks;

  /// No description provided for @timerLess.
  ///
  /// In ru, this message translates to:
  /// **'Меньше'**
  String get timerLess;

  /// No description provided for @timerMore.
  ///
  /// In ru, this message translates to:
  /// **'Больше'**
  String get timerMore;

  /// No description provided for @timerFadeOut.
  ///
  /// In ru, this message translates to:
  /// **'Плавно затихать ({seconds} с)'**
  String timerFadeOut(int seconds);

  /// No description provided for @timerShakeExtend.
  ///
  /// In ru, this message translates to:
  /// **'Встряхнуть — +{minutes} мин'**
  String timerShakeExtend(int minutes);

  /// No description provided for @timerStart.
  ///
  /// In ru, this message translates to:
  /// **'Запустить'**
  String get timerStart;

  /// No description provided for @modesShort.
  ///
  /// In ru, this message translates to:
  /// **'Режимы'**
  String get modesShort;

  /// No description provided for @modesTitle.
  ///
  /// In ru, this message translates to:
  /// **'Воспроизведение'**
  String get modesTitle;

  /// No description provided for @modesSource.
  ///
  /// In ru, this message translates to:
  /// **'ИСТОЧНИК'**
  String get modesSource;

  /// No description provided for @modesNormalQueue.
  ///
  /// In ru, this message translates to:
  /// **'Обычная очередь'**
  String get modesNormalQueue;

  /// No description provided for @modesWave.
  ///
  /// In ru, this message translates to:
  /// **'Волна'**
  String get modesWave;

  /// No description provided for @modesOrder.
  ///
  /// In ru, this message translates to:
  /// **'ПОРЯДОК'**
  String get modesOrder;

  /// No description provided for @modesInOrder.
  ///
  /// In ru, this message translates to:
  /// **'По очереди'**
  String get modesInOrder;

  /// No description provided for @modesShuffle.
  ///
  /// In ru, this message translates to:
  /// **'Рандом'**
  String get modesShuffle;

  /// No description provided for @modesRepeat.
  ///
  /// In ru, this message translates to:
  /// **'ПОВТОР'**
  String get modesRepeat;

  /// No description provided for @modesRepeatOff.
  ///
  /// In ru, this message translates to:
  /// **'Не повторять'**
  String get modesRepeatOff;

  /// No description provided for @modesRepeatAll.
  ///
  /// In ru, this message translates to:
  /// **'Все'**
  String get modesRepeatAll;

  /// No description provided for @modesRepeatOne.
  ///
  /// In ru, this message translates to:
  /// **'Один'**
  String get modesRepeatOne;

  /// No description provided for @modesWaveSeeds.
  ///
  /// In ru, this message translates to:
  /// **'Волна строится по трекам'**
  String get modesWaveSeeds;

  /// No description provided for @modesWaveContext.
  ///
  /// In ru, this message translates to:
  /// **'Учитывает: {factors}.'**
  String modesWaveContext(String factors);

  /// No description provided for @modesBalance.
  ///
  /// In ru, this message translates to:
  /// **'привычное {familiar} · новое {fresh}'**
  String modesBalance(int familiar, int fresh);

  /// No description provided for @modesBalanceFootnote.
  ///
  /// In ru, this message translates to:
  /// **'Баланс подбирается сам по тому, что вы дослушиваете.'**
  String get modesBalanceFootnote;

  /// No description provided for @eqTitle.
  ///
  /// In ru, this message translates to:
  /// **'Эквалайзер'**
  String get eqTitle;

  /// No description provided for @eqProfile.
  ///
  /// In ru, this message translates to:
  /// **'Профиль: {name}'**
  String eqProfile(String name);

  /// No description provided for @eqProfileHeadphones.
  ///
  /// In ru, this message translates to:
  /// **'Наушники'**
  String get eqProfileHeadphones;

  /// No description provided for @eqProfileAuto.
  ///
  /// In ru, this message translates to:
  /// **'Переключается сам при подключении'**
  String get eqProfileAuto;

  /// No description provided for @eqPresetFlat.
  ///
  /// In ru, this message translates to:
  /// **'Ровно'**
  String get eqPresetFlat;

  /// No description provided for @eqPresetBass.
  ///
  /// In ru, this message translates to:
  /// **'Бас'**
  String get eqPresetBass;

  /// No description provided for @eqPresetVocal.
  ///
  /// In ru, this message translates to:
  /// **'Вокал'**
  String get eqPresetVocal;

  /// No description provided for @eqPresetRock.
  ///
  /// In ru, this message translates to:
  /// **'Рок'**
  String get eqPresetRock;

  /// No description provided for @eqPresetSpeech.
  ///
  /// In ru, this message translates to:
  /// **'Речь'**
  String get eqPresetSpeech;

  /// No description provided for @eqPresetCustom.
  ///
  /// In ru, this message translates to:
  /// **'+ Свой'**
  String get eqPresetCustom;

  /// value already signed, e.g. +12 or −3
  ///
  /// In ru, this message translates to:
  /// **'{value} дБ'**
  String eqDb(String value);

  /// No description provided for @eqKiloHertz.
  ///
  /// In ru, this message translates to:
  /// **'{value}к'**
  String eqKiloHertz(String value);

  /// No description provided for @eqPreamp.
  ///
  /// In ru, this message translates to:
  /// **'Предусилитель'**
  String get eqPreamp;

  /// No description provided for @eqPreampCaption.
  ///
  /// In ru, this message translates to:
  /// **'Снижает громкость, чтобы усиление баса не хрипело.'**
  String get eqPreampCaption;

  /// No description provided for @eqProfileCar.
  ///
  /// In ru, this message translates to:
  /// **'Авто'**
  String get eqProfileCar;

  /// No description provided for @eqProfileSpeaker.
  ///
  /// In ru, this message translates to:
  /// **'Динамик'**
  String get eqProfileSpeaker;

  /// No description provided for @eqProfileBluetoothSpeaker.
  ///
  /// In ru, this message translates to:
  /// **'Bluetooth-колонка'**
  String get eqProfileBluetoothSpeaker;

  /// No description provided for @eqProfileUnknown.
  ///
  /// In ru, this message translates to:
  /// **'Выход'**
  String get eqProfileUnknown;

  /// No description provided for @eqBooksProfile.
  ///
  /// In ru, this message translates to:
  /// **'Книги'**
  String get eqBooksProfile;

  /// No description provided for @eqPresetElectronic.
  ///
  /// In ru, this message translates to:
  /// **'Электроника'**
  String get eqPresetElectronic;

  /// No description provided for @eqSaveAsPreset.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить как пресет'**
  String get eqSaveAsPreset;

  /// No description provided for @eqReset.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить'**
  String get eqReset;

  /// No description provided for @eqPresetNameLabel.
  ///
  /// In ru, this message translates to:
  /// **'Название пресета'**
  String get eqPresetNameLabel;

  /// No description provided for @eqSave.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить'**
  String get eqSave;

  /// No description provided for @eqRename.
  ///
  /// In ru, this message translates to:
  /// **'Переименовать'**
  String get eqRename;

  /// No description provided for @eqPresetDelete.
  ///
  /// In ru, this message translates to:
  /// **'Удалить пресет'**
  String get eqPresetDelete;

  /// No description provided for @eqPreampAuto.
  ///
  /// In ru, this message translates to:
  /// **'Авто'**
  String get eqPreampAuto;

  /// No description provided for @eqUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Эквалайзер недоступен на этом устройстве.'**
  String get eqUnavailable;

  /// No description provided for @eqBooksSpeech.
  ///
  /// In ru, this message translates to:
  /// **'Для книг по умолчанию — «Речь»'**
  String get eqBooksSpeech;

  /// No description provided for @eqBand.
  ///
  /// In ru, this message translates to:
  /// **'{freq} Гц'**
  String eqBand(String freq);

  /// No description provided for @lyricsCollapse.
  ///
  /// In ru, this message translates to:
  /// **'Свернуть текст'**
  String get lyricsCollapse;

  /// No description provided for @lyricsSavedAs.
  ///
  /// In ru, this message translates to:
  /// **'{source} · сохранено как .lrc'**
  String lyricsSavedAs(String source);

  /// No description provided for @lyricsTapHint.
  ///
  /// In ru, this message translates to:
  /// **'тап по строке — перемотка'**
  String get lyricsTapHint;

  /// No description provided for @lyricsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Текст песни'**
  String get lyricsTitle;

  /// No description provided for @lyricsFindOnline.
  ///
  /// In ru, this message translates to:
  /// **'Найти текст онлайн'**
  String get lyricsFindOnline;

  /// No description provided for @lyricsSearching.
  ///
  /// In ru, this message translates to:
  /// **'Ищем текст…'**
  String get lyricsSearching;

  /// No description provided for @lyricsNotFound.
  ///
  /// In ru, this message translates to:
  /// **'Текст не найден'**
  String get lyricsNotFound;

  /// No description provided for @lyricsOffline.
  ///
  /// In ru, this message translates to:
  /// **'Нет соединения'**
  String get lyricsOffline;

  /// No description provided for @lyricsSourceEmbedded.
  ///
  /// In ru, this message translates to:
  /// **'Из файла'**
  String get lyricsSourceEmbedded;

  /// No description provided for @lyricsSourceFile.
  ///
  /// In ru, this message translates to:
  /// **'Файл .lrc'**
  String get lyricsSourceFile;

  /// No description provided for @lyricsOpen.
  ///
  /// In ru, this message translates to:
  /// **'Открыть текст'**
  String get lyricsOpen;

  /// No description provided for @booksTitle.
  ///
  /// In ru, this message translates to:
  /// **'Книги'**
  String get booksTitle;

  /// No description provided for @booksContinue.
  ///
  /// In ru, this message translates to:
  /// **'ПРОДОЛЖИТЬ'**
  String get booksContinue;

  /// No description provided for @booksChapterOf.
  ///
  /// In ru, this message translates to:
  /// **'Глава {current} из {total}'**
  String booksChapterOf(int current, int total);

  /// No description provided for @booksRemaining.
  ///
  /// In ru, this message translates to:
  /// **'осталось {time}'**
  String booksRemaining(String time);

  /// No description provided for @booksRemainingAtSpeed.
  ///
  /// In ru, this message translates to:
  /// **'осталось {time} · при {speed}× — {timeAtSpeed}'**
  String booksRemainingAtSpeed(String time, String speed, String timeAtSpeed);

  /// No description provided for @booksFilterListening.
  ///
  /// In ru, this message translates to:
  /// **'Слушаю · {count}'**
  String booksFilterListening(int count);

  /// No description provided for @booksFilterNotStarted.
  ///
  /// In ru, this message translates to:
  /// **'Не начаты · {count}'**
  String booksFilterNotStarted(int count);

  /// No description provided for @booksFilterFinished.
  ///
  /// In ru, this message translates to:
  /// **'Прослушаны · {count}'**
  String booksFilterFinished(int count);

  /// No description provided for @booksDurationRemaining.
  ///
  /// In ru, this message translates to:
  /// **'{duration} · осталось {remaining}'**
  String booksDurationRemaining(String duration, String remaining);

  /// No description provided for @booksDurationNotStarted.
  ///
  /// In ru, this message translates to:
  /// **'{duration} · не начата'**
  String booksDurationNotStarted(String duration);

  /// No description provided for @booksHint.
  ///
  /// In ru, this message translates to:
  /// **'Найдено автоматически: длинные файлы, тег «Audiobook», папки с главами. Неверно? Долгое нажатие → «Это музыка».'**
  String get booksHint;

  /// No description provided for @booksIsMusic.
  ///
  /// In ru, this message translates to:
  /// **'Это музыка'**
  String get booksIsMusic;

  /// No description provided for @bookPlayerOverline.
  ///
  /// In ru, this message translates to:
  /// **'АУДИОКНИГА'**
  String get bookPlayerOverline;

  /// No description provided for @bookPlayerBookmarks.
  ///
  /// In ru, this message translates to:
  /// **'Закладки'**
  String get bookPlayerBookmarks;

  /// No description provided for @bookPlayerChapter.
  ///
  /// In ru, this message translates to:
  /// **'Глава {number} · «{title}»'**
  String bookPlayerChapter(int number, String title);

  /// No description provided for @bookPlayerWholeBook.
  ///
  /// In ru, this message translates to:
  /// **'Вся книга'**
  String get bookPlayerWholeBook;

  /// No description provided for @bookPlayerRemainingAtSpeed.
  ///
  /// In ru, this message translates to:
  /// **'осталось {time} ({timeAtSpeed} при {speed}×)'**
  String bookPlayerRemainingAtSpeed(
    String time,
    String timeAtSpeed,
    String speed,
  );

  /// No description provided for @bookPlayerChapterElapsed.
  ///
  /// In ru, this message translates to:
  /// **'{time} главы'**
  String bookPlayerChapterElapsed(String time);

  /// No description provided for @bookPlayerPrevChapter.
  ///
  /// In ru, this message translates to:
  /// **'Предыдущая глава'**
  String get bookPlayerPrevChapter;

  /// No description provided for @bookPlayerNextChapter.
  ///
  /// In ru, this message translates to:
  /// **'Следующая глава'**
  String get bookPlayerNextChapter;

  /// No description provided for @bookPlayerBack.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{Назад {count} секунд} one{Назад {count} секунду} few{Назад {count} секунды} many{Назад {count} секунд} other{Назад {count} секунды}}'**
  String bookPlayerBack(int count);

  /// No description provided for @bookPlayerForward.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{Вперёд {count} секунд} one{Вперёд {count} секунду} few{Вперёд {count} секунды} many{Вперёд {count} секунд} other{Вперёд {count} секунды}}'**
  String bookPlayerForward(int count);

  /// No description provided for @bookPlayerPlay.
  ///
  /// In ru, this message translates to:
  /// **'Играть'**
  String get bookPlayerPlay;

  /// No description provided for @bookPlayerDockSpeed.
  ///
  /// In ru, this message translates to:
  /// **'скорость'**
  String get bookPlayerDockSpeed;

  /// No description provided for @bookPlayerEndOfChapter.
  ///
  /// In ru, this message translates to:
  /// **'конец гл.'**
  String get bookPlayerEndOfChapter;

  /// No description provided for @bookPlayerDockTimer.
  ///
  /// In ru, this message translates to:
  /// **'таймер'**
  String get bookPlayerDockTimer;

  /// No description provided for @bookPlayerDockChapters.
  ///
  /// In ru, this message translates to:
  /// **'главы'**
  String get bookPlayerDockChapters;

  /// No description provided for @bookPlayerDockBookmark.
  ///
  /// In ru, this message translates to:
  /// **'закладка'**
  String get bookPlayerDockBookmark;

  /// No description provided for @booksActions.
  ///
  /// In ru, this message translates to:
  /// **'Действия с книгой'**
  String get booksActions;

  /// No description provided for @booksMarkFinished.
  ///
  /// In ru, this message translates to:
  /// **'Отметить прослушанной'**
  String get booksMarkFinished;

  /// No description provided for @booksMarkNotStarted.
  ///
  /// In ru, this message translates to:
  /// **'Отметить не начатой'**
  String get booksMarkNotStarted;

  /// No description provided for @booksDeleteConfirmTitle.
  ///
  /// In ru, this message translates to:
  /// **'Удалить книгу?'**
  String get booksDeleteConfirmTitle;

  /// No description provided for @booksDeleteConfirmBody.
  ///
  /// In ru, this message translates to:
  /// **'Файлы книги будут удалены с телефона.'**
  String get booksDeleteConfirmBody;

  /// No description provided for @booksEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Аудиокниг пока нет'**
  String get booksEmpty;

  /// No description provided for @booksEmptyFilter.
  ///
  /// In ru, this message translates to:
  /// **'Здесь пока пусто'**
  String get booksEmptyFilter;

  /// No description provided for @booksDurationFinished.
  ///
  /// In ru, this message translates to:
  /// **'{duration} · прослушана'**
  String booksDurationFinished(String duration);

  /// No description provided for @booksOpenPlayer.
  ///
  /// In ru, this message translates to:
  /// **'Открыть плеер книги'**
  String get booksOpenPlayer;

  /// No description provided for @bookPlayerChapters.
  ///
  /// In ru, this message translates to:
  /// **'Главы'**
  String get bookPlayerChapters;

  /// No description provided for @bookPlayerAddBookmark.
  ///
  /// In ru, this message translates to:
  /// **'Добавить закладку'**
  String get bookPlayerAddBookmark;

  /// No description provided for @bookPlayerBookmarkNote.
  ///
  /// In ru, this message translates to:
  /// **'Заметка'**
  String get bookPlayerBookmarkNote;

  /// No description provided for @bookPlayerBookmarkSave.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить'**
  String get bookPlayerBookmarkSave;

  /// No description provided for @bookPlayerNoBookmarks.
  ///
  /// In ru, this message translates to:
  /// **'Закладок пока нет'**
  String get bookPlayerNoBookmarks;

  /// No description provided for @bookPlayerDeleteBookmark.
  ///
  /// In ru, this message translates to:
  /// **'Удалить закладку'**
  String get bookPlayerDeleteBookmark;

  /// No description provided for @bookPlayerBookSeek.
  ///
  /// In ru, this message translates to:
  /// **'Позиция в книге'**
  String get bookPlayerBookSeek;

  /// No description provided for @bookPlayerChapterSeek.
  ///
  /// In ru, this message translates to:
  /// **'Позиция в главе'**
  String get bookPlayerChapterSeek;

  /// No description provided for @bookPlayerNotFound.
  ///
  /// In ru, this message translates to:
  /// **'Книга не найдена'**
  String get bookPlayerNotFound;

  /// No description provided for @playlistsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Плейлисты'**
  String get playlistsTitle;

  /// No description provided for @playlistsNew.
  ///
  /// In ru, this message translates to:
  /// **'Новый плейлист'**
  String get playlistsNew;

  /// No description provided for @playlistsSmartSection.
  ///
  /// In ru, this message translates to:
  /// **'СОБИРАЮТСЯ САМИ'**
  String get playlistsSmartSection;

  /// No description provided for @playlistsLiked.
  ///
  /// In ru, this message translates to:
  /// **'Понравившиеся'**
  String get playlistsLiked;

  /// No description provided for @playlistsThisEvening.
  ///
  /// In ru, this message translates to:
  /// **'Под этот вечер'**
  String get playlistsThisEvening;

  /// No description provided for @playlistsByContext.
  ///
  /// In ru, this message translates to:
  /// **'по контексту'**
  String get playlistsByContext;

  /// No description provided for @playlistsDownloadedNotPlayed.
  ///
  /// In ru, this message translates to:
  /// **'Скачал, но не слушал'**
  String get playlistsDownloadedNotPlayed;

  /// No description provided for @playlistsMine.
  ///
  /// In ru, this message translates to:
  /// **'МОИ'**
  String get playlistsMine;

  /// No description provided for @playlistsPlay.
  ///
  /// In ru, this message translates to:
  /// **'Играть плейлист'**
  String get playlistsPlay;

  /// No description provided for @playlistsImportM3u.
  ///
  /// In ru, this message translates to:
  /// **'Импорт M3U'**
  String get playlistsImportM3u;

  /// No description provided for @playlistsExport.
  ///
  /// In ru, this message translates to:
  /// **'Экспорт'**
  String get playlistsExport;

  /// No description provided for @playlistsRecentlyAdded.
  ///
  /// In ru, this message translates to:
  /// **'Недавно добавленные'**
  String get playlistsRecentlyAdded;

  /// No description provided for @playlistsFrequent.
  ///
  /// In ru, this message translates to:
  /// **'Часто слушаю'**
  String get playlistsFrequent;

  /// No description provided for @playlistsNeverPlayed.
  ///
  /// In ru, this message translates to:
  /// **'Ни разу не слушал'**
  String get playlistsNeverPlayed;

  /// No description provided for @playlistsMoodSection.
  ///
  /// In ru, this message translates to:
  /// **'ПО НАСТРОЕНИЮ'**
  String get playlistsMoodSection;

  /// No description provided for @playlistsMoodCalm.
  ///
  /// In ru, this message translates to:
  /// **'Спокойное'**
  String get playlistsMoodCalm;

  /// No description provided for @playlistsMoodEnergetic.
  ///
  /// In ru, this message translates to:
  /// **'Энергичное'**
  String get playlistsMoodEnergetic;

  /// No description provided for @playlistsMoodSad.
  ///
  /// In ru, this message translates to:
  /// **'Грустное'**
  String get playlistsMoodSad;

  /// No description provided for @playlistsNameLabel.
  ///
  /// In ru, this message translates to:
  /// **'Название'**
  String get playlistsNameLabel;

  /// No description provided for @playlistsCreate.
  ///
  /// In ru, this message translates to:
  /// **'Создать'**
  String get playlistsCreate;

  /// No description provided for @playlistsSave.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить'**
  String get playlistsSave;

  /// No description provided for @playlistsRename.
  ///
  /// In ru, this message translates to:
  /// **'Переименовать'**
  String get playlistsRename;

  /// No description provided for @playlistsDelete.
  ///
  /// In ru, this message translates to:
  /// **'Удалить плейлист'**
  String get playlistsDelete;

  /// No description provided for @playlistsDeleteTitle.
  ///
  /// In ru, this message translates to:
  /// **'Удалить плейлист?'**
  String get playlistsDeleteTitle;

  /// No description provided for @playlistsDeleteBody.
  ///
  /// In ru, this message translates to:
  /// **'«{name}» будет удалён. Треки останутся в библиотеке.'**
  String playlistsDeleteBody(String name);

  /// No description provided for @playlistsChangeCover.
  ///
  /// In ru, this message translates to:
  /// **'Сменить обложку'**
  String get playlistsChangeCover;

  /// No description provided for @playlistsExportM3u.
  ///
  /// In ru, this message translates to:
  /// **'Экспорт в M3U8'**
  String get playlistsExportM3u;

  /// No description provided for @playlistsSort.
  ///
  /// In ru, this message translates to:
  /// **'Сортировка'**
  String get playlistsSort;

  /// No description provided for @playlistsSortManual.
  ///
  /// In ru, this message translates to:
  /// **'Свой порядок'**
  String get playlistsSortManual;

  /// No description provided for @playlistsEmpty.
  ///
  /// In ru, this message translates to:
  /// **'В плейлисте пока нет треков'**
  String get playlistsEmpty;

  /// No description provided for @playlistsNotFound.
  ///
  /// In ru, this message translates to:
  /// **'Плейлист не найден'**
  String get playlistsNotFound;

  /// No description provided for @playlistsCoverLabel.
  ///
  /// In ru, this message translates to:
  /// **'Обложка плейлиста'**
  String get playlistsCoverLabel;

  /// No description provided for @playlistsAdded.
  ///
  /// In ru, this message translates to:
  /// **'Добавлено: {count}'**
  String playlistsAdded(int count);

  /// No description provided for @playlistsDuplicateTitle.
  ///
  /// In ru, this message translates to:
  /// **'Уже есть {existing} из {total}, добавить остальные?'**
  String playlistsDuplicateTitle(int existing, int total);

  /// No description provided for @playlistsDuplicateAllTitle.
  ///
  /// In ru, this message translates to:
  /// **'Все {total} уже в плейлисте. Добавить ещё раз?'**
  String playlistsDuplicateAllTitle(int total);

  /// No description provided for @playlistsAddRest.
  ///
  /// In ru, this message translates to:
  /// **'Добавить остальные'**
  String get playlistsAddRest;

  /// No description provided for @playlistsAddAll.
  ///
  /// In ru, this message translates to:
  /// **'Добавить все'**
  String get playlistsAddAll;

  /// No description provided for @playlistsImported.
  ///
  /// In ru, this message translates to:
  /// **'Импортировано «{name}»: {added}, не найдено: {unresolved}'**
  String playlistsImported(String name, int added, int unresolved);

  /// No description provided for @playlistsExported.
  ///
  /// In ru, this message translates to:
  /// **'Экспортировано: {path}'**
  String playlistsExported(String path);

  /// No description provided for @playlistsExportedMany.
  ///
  /// In ru, this message translates to:
  /// **'Экспортировано плейлистов: {count}'**
  String playlistsExportedMany(int count);

  /// No description provided for @playlistsError.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось выполнить действие'**
  String get playlistsError;

  /// No description provided for @playlistsRemovedTrack.
  ///
  /// In ru, this message translates to:
  /// **'Убрано из плейлиста'**
  String get playlistsRemovedTrack;

  /// No description provided for @statsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Я'**
  String get statsTitle;

  /// No description provided for @statsTransfer.
  ///
  /// In ru, this message translates to:
  /// **'Перенос данных'**
  String get statsTransfer;

  /// No description provided for @statsSettings.
  ///
  /// In ru, this message translates to:
  /// **'Настройки'**
  String get statsSettings;

  /// No description provided for @statsWeek.
  ///
  /// In ru, this message translates to:
  /// **'Неделя'**
  String get statsWeek;

  /// No description provided for @statsMonth.
  ///
  /// In ru, this message translates to:
  /// **'Месяц'**
  String get statsMonth;

  /// No description provided for @statsYear.
  ///
  /// In ru, this message translates to:
  /// **'Год'**
  String get statsYear;

  /// No description provided for @statsAllTime.
  ///
  /// In ru, this message translates to:
  /// **'Всё время'**
  String get statsAllTime;

  /// No description provided for @statsListenedLabel.
  ///
  /// In ru, this message translates to:
  /// **'слушали'**
  String get statsListenedLabel;

  /// Label under a number; number not included
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{прослушиваний} one{прослушивание} few{прослушивания} many{прослушиваний} other{прослушивания}}'**
  String statsPlaysLabel(int count);

  /// No description provided for @statsLibraryLabel.
  ///
  /// In ru, this message translates to:
  /// **'библиотеки'**
  String get statsLibraryLabel;

  /// No description provided for @statsMinutesPerDay.
  ///
  /// In ru, this message translates to:
  /// **'Минут в день'**
  String get statsMinutesPerDay;

  /// No description provided for @statsMoodMap.
  ///
  /// In ru, this message translates to:
  /// **'Карта настроения'**
  String get statsMoodMap;

  /// No description provided for @statsMoodEnergetic.
  ///
  /// In ru, this message translates to:
  /// **'энергично'**
  String get statsMoodEnergetic;

  /// No description provided for @statsMoodBright.
  ///
  /// In ru, this message translates to:
  /// **'светло'**
  String get statsMoodBright;

  /// No description provided for @statsTopArtists.
  ///
  /// In ru, this message translates to:
  /// **'Топ исполнителей'**
  String get statsTopArtists;

  /// No description provided for @statsNeverOpened.
  ///
  /// In ru, this message translates to:
  /// **'Ни разу не открывались'**
  String get statsNeverOpened;

  /// tracks = commonTracks(n)
  ///
  /// In ru, this message translates to:
  /// **'{tracks} · {percent}% библиотеки'**
  String statsNeverOpenedCaption(String tracks, int percent);

  /// No description provided for @statsForgottenFavorites.
  ///
  /// In ru, this message translates to:
  /// **'Забытые любимые'**
  String get statsForgottenFavorites;

  /// tracks = commonTracks(n)
  ///
  /// In ru, this message translates to:
  /// **'{tracks}: много слушали, но > {days} дней назад'**
  String statsForgottenCaption(String tracks, int days);

  /// No description provided for @trackStatsTitle.
  ///
  /// In ru, this message translates to:
  /// **'О треке'**
  String get trackStatsTitle;

  /// No description provided for @trackStatsPlaysLabel.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{прослушиваний} one{прослушивание} few{прослушивания} many{прослушиваний} other{прослушивания}}'**
  String trackStatsPlaysLabel(int count);

  /// No description provided for @trackStatsTotalLabel.
  ///
  /// In ru, this message translates to:
  /// **'всего'**
  String get trackStatsTotalLabel;

  /// No description provided for @trackStatsQuickSkipsLabel.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{быстрых пропусков} one{быстрый пропуск} few{быстрых пропуска} many{быстрых пропусков} other{быстрых пропуска}}'**
  String trackStatsQuickSkipsLabel(int count);

  /// No description provided for @trackStatsFirst.
  ///
  /// In ru, this message translates to:
  /// **'Впервые: {date}'**
  String trackStatsFirst(String date);

  /// No description provided for @trackStatsLast.
  ///
  /// In ru, this message translates to:
  /// **'Последний раз: {when}'**
  String trackStatsLast(String when);

  /// No description provided for @trackStatsByMonth.
  ///
  /// In ru, this message translates to:
  /// **'По месяцам'**
  String get trackStatsByMonth;

  /// No description provided for @trackStatsWhenYouListen.
  ///
  /// In ru, this message translates to:
  /// **'Когда вы его слушаете'**
  String get trackStatsWhenYouListen;

  /// No description provided for @trackStatsEveningNight.
  ///
  /// In ru, this message translates to:
  /// **'Вечер, ночь'**
  String get trackStatsEveningNight;

  /// No description provided for @trackStatsCloudyRain.
  ///
  /// In ru, this message translates to:
  /// **'Пасмурно, дождь'**
  String get trackStatsCloudyRain;

  /// No description provided for @trackStatsAutumnWinter.
  ///
  /// In ru, this message translates to:
  /// **'Осень, зима'**
  String get trackStatsAutumnWinter;

  /// No description provided for @trackStatsHome.
  ///
  /// In ru, this message translates to:
  /// **'Дома'**
  String get trackStatsHome;

  /// No description provided for @trackStatsProfileHint.
  ///
  /// In ru, this message translates to:
  /// **'Профиль выраженный: волна ставит его вечером и в непогоду.'**
  String get trackStatsProfileHint;

  /// No description provided for @trackStatsWaveFromTrack.
  ///
  /// In ru, this message translates to:
  /// **'Волна от этого трека'**
  String get trackStatsWaveFromTrack;

  /// No description provided for @statsScreenTitle.
  ///
  /// In ru, this message translates to:
  /// **'Статистика'**
  String get statsScreenTitle;

  /// No description provided for @statsPreviousPeriod.
  ///
  /// In ru, this message translates to:
  /// **'Предыдущий период'**
  String get statsPreviousPeriod;

  /// No description provided for @statsNextPeriod.
  ///
  /// In ru, this message translates to:
  /// **'Следующий период'**
  String get statsNextPeriod;

  /// No description provided for @statsRange.
  ///
  /// In ru, this message translates to:
  /// **'{start} – {end}'**
  String statsRange(String start, String end);

  /// No description provided for @statsUniqueTracksLabel.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{уникальный трек} few{уникальных трека} many{уникальных треков} other{уникального трека}}'**
  String statsUniqueTracksLabel(int count);

  /// No description provided for @statsHoursPerMonth.
  ///
  /// In ru, this message translates to:
  /// **'Часов в месяц'**
  String get statsHoursPerMonth;

  /// No description provided for @statsChartSemantics.
  ///
  /// In ru, this message translates to:
  /// **'{title}: всего {total}. Больше всего — {peak}, {date}.'**
  String statsChartSemantics(
    String title,
    String total,
    String peak,
    String date,
  );

  /// No description provided for @statsPeriodEmpty.
  ///
  /// In ru, this message translates to:
  /// **'За этот период прослушиваний нет'**
  String get statsPeriodEmpty;

  /// No description provided for @statsTops.
  ///
  /// In ru, this message translates to:
  /// **'Топ'**
  String get statsTops;

  /// No description provided for @statsTopTracksTab.
  ///
  /// In ru, this message translates to:
  /// **'Треки'**
  String get statsTopTracksTab;

  /// No description provided for @statsTopArtistsTab.
  ///
  /// In ru, this message translates to:
  /// **'Исполнители'**
  String get statsTopArtistsTab;

  /// No description provided for @statsTopAlbumsTab.
  ///
  /// In ru, this message translates to:
  /// **'Альбомы'**
  String get statsTopAlbumsTab;

  /// No description provided for @statsTopFoldersTab.
  ///
  /// In ru, this message translates to:
  /// **'Папки'**
  String get statsTopFoldersTab;

  /// No description provided for @statsTopRowSemantics.
  ///
  /// In ru, this message translates to:
  /// **'{rank}. {name}, {value}'**
  String statsTopRowSemantics(int rank, String name, String value);

  /// No description provided for @statsMoodEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Треки ещё анализируются'**
  String get statsMoodEmpty;

  /// No description provided for @statsMoodSemantics.
  ///
  /// In ru, this message translates to:
  /// **'Карта настроения: {tracks}. Больше всего времени — {area}.'**
  String statsMoodSemantics(String tracks, String area);

  /// No description provided for @statsMoodAreaEnergeticBright.
  ///
  /// In ru, this message translates to:
  /// **'энергично и светло'**
  String get statsMoodAreaEnergeticBright;

  /// No description provided for @statsMoodAreaEnergeticDark.
  ///
  /// In ru, this message translates to:
  /// **'энергично и мрачно'**
  String get statsMoodAreaEnergeticDark;

  /// No description provided for @statsMoodAreaCalmBright.
  ///
  /// In ru, this message translates to:
  /// **'спокойно и светло'**
  String get statsMoodAreaCalmBright;

  /// No description provided for @statsMoodAreaCalmDark.
  ///
  /// In ru, this message translates to:
  /// **'спокойно и мрачно'**
  String get statsMoodAreaCalmDark;

  /// No description provided for @statsActivity.
  ///
  /// In ru, this message translates to:
  /// **'Когда вы слушаете'**
  String get statsActivity;

  /// No description provided for @statsActivitySemantics.
  ///
  /// In ru, this message translates to:
  /// **'Активность по дням и часам. Чаще всего — {day}, {hour}:00.'**
  String statsActivitySemantics(String day, int hour);

  /// No description provided for @statsLibraryShareTitle.
  ///
  /// In ru, this message translates to:
  /// **'Прослушано из библиотеки'**
  String get statsLibraryShareTitle;

  /// No description provided for @statsLibraryShareCaption.
  ///
  /// In ru, this message translates to:
  /// **'{listened} из {total}'**
  String statsLibraryShareCaption(int listened, String total);

  /// No description provided for @statsNeverOpenedEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Вы открывали каждый трек'**
  String get statsNeverOpenedEmpty;

  /// No description provided for @statsForgottenEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Забытых любимых нет'**
  String get statsForgottenEmpty;

  /// No description provided for @statsShowMore.
  ///
  /// In ru, this message translates to:
  /// **'Показать ещё'**
  String get statsShowMore;

  /// No description provided for @statsPlayTrack.
  ///
  /// In ru, this message translates to:
  /// **'Играть «{title}»'**
  String statsPlayTrack(String title);

  /// No description provided for @statsDeleteTrack.
  ///
  /// In ru, this message translates to:
  /// **'Удалить «{title}»'**
  String statsDeleteTrack(String title);

  /// No description provided for @statsListensCount.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{{count} прослушивание} few{{count} прослушивания} many{{count} прослушиваний} other{{count} прослушивания}}'**
  String statsListensCount(int count);

  /// No description provided for @statsAudiobooks.
  ///
  /// In ru, this message translates to:
  /// **'Аудиокниги'**
  String get statsAudiobooks;

  /// No description provided for @statsBooksFinishedLabel.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{книга дочитана} few{книги дочитаны} many{книг дочитано} other{книги дочитано}}'**
  String statsBooksFinishedLabel(int count);

  /// No description provided for @statsLoadError.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось посчитать статистику'**
  String get statsLoadError;

  /// No description provided for @statsRetry.
  ///
  /// In ru, this message translates to:
  /// **'Повторить'**
  String get statsRetry;

  /// No description provided for @trackStatsNever.
  ///
  /// In ru, this message translates to:
  /// **'ещё не слушали'**
  String get trackStatsNever;

  /// No description provided for @trackStatsCompletion.
  ///
  /// In ru, this message translates to:
  /// **'Дослушано до конца: {percent}%'**
  String trackStatsCompletion(int percent);

  /// No description provided for @trackStatsProfileStrong.
  ///
  /// In ru, this message translates to:
  /// **'Профиль выраженный: волна ставит его в такие моменты.'**
  String get trackStatsProfileStrong;

  /// No description provided for @trackStatsProfileWeak.
  ///
  /// In ru, this message translates to:
  /// **'Профиль ровный: трек звучит в разное время.'**
  String get trackStatsProfileWeak;

  /// No description provided for @trackStatsContextEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Пока мало прослушиваний, чтобы понять, когда он звучит.'**
  String get trackStatsContextEmpty;

  /// No description provided for @trackStatsContextRow.
  ///
  /// In ru, this message translates to:
  /// **'{label}: {percent}%'**
  String trackStatsContextRow(String label, int percent);

  /// No description provided for @trackStatsSeasonWinter.
  ///
  /// In ru, this message translates to:
  /// **'Зима'**
  String get trackStatsSeasonWinter;

  /// No description provided for @trackStatsSeasonSpring.
  ///
  /// In ru, this message translates to:
  /// **'Весна'**
  String get trackStatsSeasonSpring;

  /// No description provided for @trackStatsSeasonSummer.
  ///
  /// In ru, this message translates to:
  /// **'Лето'**
  String get trackStatsSeasonSummer;

  /// No description provided for @trackStatsSeasonAutumn.
  ///
  /// In ru, this message translates to:
  /// **'Осень'**
  String get trackStatsSeasonAutumn;

  /// No description provided for @trackStatsTempFrost.
  ///
  /// In ru, this message translates to:
  /// **'Мороз'**
  String get trackStatsTempFrost;

  /// No description provided for @trackStatsTempCold.
  ///
  /// In ru, this message translates to:
  /// **'Холодно'**
  String get trackStatsTempCold;

  /// No description provided for @trackStatsTempCool.
  ///
  /// In ru, this message translates to:
  /// **'Прохладно'**
  String get trackStatsTempCool;

  /// No description provided for @trackStatsTempWarm.
  ///
  /// In ru, this message translates to:
  /// **'Тепло'**
  String get trackStatsTempWarm;

  /// No description provided for @trackStatsTempHot.
  ///
  /// In ru, this message translates to:
  /// **'Жарко'**
  String get trackStatsTempHot;

  /// No description provided for @trackStatsLight.
  ///
  /// In ru, this message translates to:
  /// **'Светло'**
  String get trackStatsLight;

  /// No description provided for @trackStatsDark.
  ///
  /// In ru, this message translates to:
  /// **'Темно'**
  String get trackStatsDark;

  /// No description provided for @trackStatsPlaceOther.
  ///
  /// In ru, this message translates to:
  /// **'В другом месте'**
  String get trackStatsPlaceOther;

  /// No description provided for @trackStatsSimilar.
  ///
  /// In ru, this message translates to:
  /// **'Похожие треки'**
  String get trackStatsSimilar;

  /// No description provided for @trackStatsMood.
  ///
  /// In ru, this message translates to:
  /// **'Настроение'**
  String get trackStatsMood;

  /// No description provided for @trackStatsMoodSemantics.
  ///
  /// In ru, this message translates to:
  /// **'Настроение трека: {area}'**
  String trackStatsMoodSemantics(String area);

  /// No description provided for @trackStatsNotFound.
  ///
  /// In ru, this message translates to:
  /// **'Трек не найден'**
  String get trackStatsNotFound;

  /// No description provided for @trackStatsSampleRate.
  ///
  /// In ru, this message translates to:
  /// **'{khz} кГц'**
  String trackStatsSampleRate(String khz);

  /// No description provided for @trackStatsBitrate.
  ///
  /// In ru, this message translates to:
  /// **'{kbps} кбит/с'**
  String trackStatsBitrate(int kbps);

  /// No description provided for @discoverTitle.
  ///
  /// In ru, this message translates to:
  /// **'Обзор'**
  String get discoverTitle;

  /// No description provided for @discoverSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Что скачать — по вашей библиотеке. Обновлено сегодня.'**
  String get discoverSubtitle;

  /// No description provided for @discoverLegalSection.
  ///
  /// In ru, this message translates to:
  /// **'МОЖНО СКАЧАТЬ ЛЕГАЛЬНО'**
  String get discoverLegalSection;

  /// tracks = commonTracks(n)
  ///
  /// In ru, this message translates to:
  /// **'{artist} · альбом · {tracks}'**
  String discoverAlbumMeta(String artist, String tracks);

  /// No description provided for @discoverTrackMeta.
  ///
  /// In ru, this message translates to:
  /// **'{artist} · трек'**
  String discoverTrackMeta(String artist);

  /// No description provided for @discoverSimilarTo.
  ///
  /// In ru, this message translates to:
  /// **'Похоже на: {artists}'**
  String discoverSimilarTo(String artists);

  /// No description provided for @discoverDownload.
  ///
  /// In ru, this message translates to:
  /// **'Скачать'**
  String get discoverDownload;

  /// No description provided for @discoverDownloadAlbum.
  ///
  /// In ru, this message translates to:
  /// **'Скачать альбом'**
  String get discoverDownloadAlbum;

  /// No description provided for @discoverFindYourself.
  ///
  /// In ru, this message translates to:
  /// **'НАЙДИТЕ САМИ'**
  String get discoverFindYourself;

  /// No description provided for @discoverCopyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Скопировать название'**
  String get discoverCopyTitle;

  /// No description provided for @discoverReasonHaveAlbums.
  ///
  /// In ru, this message translates to:
  /// **'У вас {owned} из {total, plural, one{{total} альбома} other{{total} альбомов}}'**
  String discoverReasonHaveAlbums(int owned, int total);

  /// No description provided for @discoverReasonListenedWith.
  ///
  /// In ru, this message translates to:
  /// **'Слушают вместе с {artist}'**
  String discoverReasonListenedWith(String artist);

  /// No description provided for @discoverReasonNewRelease.
  ///
  /// In ru, this message translates to:
  /// **'Новый релиз любимого исполнителя'**
  String get discoverReasonNewRelease;

  /// No description provided for @discoverReasonEarlyAlbum.
  ///
  /// In ru, this message translates to:
  /// **'Ранний альбом, которого нет'**
  String get discoverReasonEarlyAlbum;

  /// No description provided for @discoverArtistPrefix.
  ///
  /// In ru, this message translates to:
  /// **'Исполнитель: {name}'**
  String discoverArtistPrefix(String name);

  /// No description provided for @discoverSingleYear.
  ///
  /// In ru, this message translates to:
  /// **'(сингл, {year})'**
  String discoverSingleYear(String year);

  /// No description provided for @discoverArtistsSection.
  ///
  /// In ru, this message translates to:
  /// **'ИСПОЛНИТЕЛИ'**
  String get discoverArtistsSection;

  /// No description provided for @discoverRefresh.
  ///
  /// In ru, this message translates to:
  /// **'Обновить'**
  String get discoverRefresh;

  /// No description provided for @discoverConsentTitle.
  ///
  /// In ru, this message translates to:
  /// **'Рекомендации из интернета'**
  String get discoverConsentTitle;

  /// No description provided for @discoverConsentBody.
  ///
  /// In ru, this message translates to:
  /// **'Чтобы предложить новую музыку, приложение отправит в MusicBrainz, ListenBrainz, Jamendo и Internet Archive только имена ваших любимых исполнителей и названия альбомов. Файлы, теги, статистика и плейлисты остаются на телефоне. Ответы сохраняются на 7 дней, чтобы раздел работал без сети. Отключить можно в любой момент.'**
  String get discoverConsentBody;

  /// No description provided for @discoverConsentAllow.
  ///
  /// In ru, this message translates to:
  /// **'Разрешить'**
  String get discoverConsentAllow;

  /// No description provided for @discoverConsentRevoke.
  ///
  /// In ru, this message translates to:
  /// **'Отключить рекомендации из интернета'**
  String get discoverConsentRevoke;

  /// No description provided for @discoverLoading.
  ///
  /// In ru, this message translates to:
  /// **'Ищем по вашей библиотеке…'**
  String get discoverLoading;

  /// No description provided for @discoverEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Пока нечего предложить. Послушайте больше музыки — и список появится.'**
  String get discoverEmpty;

  /// No description provided for @discoverOffline.
  ///
  /// In ru, this message translates to:
  /// **'Нет сети — показано из сохранённых данных'**
  String get discoverOffline;

  /// No description provided for @discoverError.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось собрать список'**
  String get discoverError;

  /// No description provided for @discoverRetry.
  ///
  /// In ru, this message translates to:
  /// **'Повторить'**
  String get discoverRetry;

  /// No description provided for @discoverCopied.
  ///
  /// In ru, this message translates to:
  /// **'Скопировано'**
  String get discoverCopied;

  /// No description provided for @discoverCopyLine.
  ///
  /// In ru, this message translates to:
  /// **'Скачать: {line}'**
  String discoverCopyLine(String line);

  /// No description provided for @discoverDownloadFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось скачать'**
  String get discoverDownloadFailed;

  /// No description provided for @discoverDownloaded.
  ///
  /// In ru, this message translates to:
  /// **'Скачано'**
  String get discoverDownloaded;

  /// No description provided for @discoverDownloadingPercent.
  ///
  /// In ru, this message translates to:
  /// **'Скачивание, {percent}'**
  String discoverDownloadingPercent(String percent);

  /// No description provided for @transferTitle.
  ///
  /// In ru, this message translates to:
  /// **'Перенос на новый телефон'**
  String get transferTitle;

  /// No description provided for @transferSend.
  ///
  /// In ru, this message translates to:
  /// **'Отправить'**
  String get transferSend;

  /// No description provided for @transferReceive.
  ///
  /// In ru, this message translates to:
  /// **'Получить'**
  String get transferReceive;

  /// No description provided for @transferWhat.
  ///
  /// In ru, this message translates to:
  /// **'Что перенести'**
  String get transferWhat;

  /// No description provided for @transferListeningStats.
  ///
  /// In ru, this message translates to:
  /// **'Статистика прослушиваний'**
  String get transferListeningStats;

  /// No description provided for @transferLikes.
  ///
  /// In ru, this message translates to:
  /// **'Лайки и дизлайки'**
  String get transferLikes;

  /// No description provided for @transferPlaylistsQueue.
  ///
  /// In ru, this message translates to:
  /// **'Плейлисты и очередь'**
  String get transferPlaylistsQueue;

  /// No description provided for @transferBookProgress.
  ///
  /// In ru, this message translates to:
  /// **'Прогресс аудиокниг'**
  String get transferBookProgress;

  /// No description provided for @transferMoodModel.
  ///
  /// In ru, this message translates to:
  /// **'Анализ настроения и обученная модель'**
  String get transferMoodModel;

  /// No description provided for @transferAudioFiles.
  ///
  /// In ru, this message translates to:
  /// **'Передать аудиофайлы'**
  String get transferAudioFiles;

  /// No description provided for @transferAudioSize.
  ///
  /// In ru, this message translates to:
  /// **'{size} ГБ · ~{minutes} мин'**
  String transferAudioSize(String size, int minutes);

  /// No description provided for @transferQrTitle.
  ///
  /// In ru, this message translates to:
  /// **'QR-код для подключения'**
  String get transferQrTitle;

  /// No description provided for @transferQrSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Отсканируйте на новом телефоне'**
  String get transferQrSubtitle;

  /// No description provided for @transferQrBody.
  ///
  /// In ru, this message translates to:
  /// **'Оба телефона в одной Wi‑Fi сети. Соединение зашифровано, код одноразовый.'**
  String get transferQrBody;

  /// No description provided for @transferSaveFile.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить файлом (.oxbak)'**
  String get transferSaveFile;

  /// No description provided for @transferFootnote.
  ///
  /// In ru, this message translates to:
  /// **'На новом телефоне треки сопоставятся по пути, хэшу и тегам. Если файлы уже есть — переносится только статистика.'**
  String get transferFootnote;

  /// No description provided for @settingsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Настройки'**
  String get settingsTitle;

  /// No description provided for @settingsPlaybackSection.
  ///
  /// In ru, this message translates to:
  /// **'ВОСПРОИЗВЕДЕНИЕ'**
  String get settingsPlaybackSection;

  /// No description provided for @settingsAudioFocus.
  ///
  /// In ru, this message translates to:
  /// **'Когда другое приложение берёт звук'**
  String get settingsAudioFocus;

  /// No description provided for @settingsAudioFocusCaption.
  ///
  /// In ru, this message translates to:
  /// **'Например, запись видео'**
  String get settingsAudioFocusCaption;

  /// No description provided for @settingsAudioFocusValue.
  ///
  /// In ru, this message translates to:
  /// **'Играть, кроме звонков'**
  String get settingsAudioFocusValue;

  /// No description provided for @settingsGapless.
  ///
  /// In ru, this message translates to:
  /// **'Gapless'**
  String get settingsGapless;

  /// No description provided for @settingsNormalization.
  ///
  /// In ru, this message translates to:
  /// **'Выравнивание громкости'**
  String get settingsNormalization;

  /// No description provided for @settingsNormalizationAlbum.
  ///
  /// In ru, this message translates to:
  /// **'По альбому'**
  String get settingsNormalizationAlbum;

  /// No description provided for @settingsCrossfade.
  ///
  /// In ru, this message translates to:
  /// **'Кроссфейд'**
  String get settingsCrossfade;

  /// No description provided for @settingsSeconds.
  ///
  /// In ru, this message translates to:
  /// **'{seconds} с'**
  String settingsSeconds(int seconds);

  /// No description provided for @settingsSmartSection.
  ///
  /// In ru, this message translates to:
  /// **'УМНАЯ ЧАСТЬ'**
  String get settingsSmartSection;

  /// No description provided for @settingsMoodAnalysis.
  ///
  /// In ru, this message translates to:
  /// **'Анализ настроения'**
  String get settingsMoodAnalysis;

  /// progress = commonProgressOf
  ///
  /// In ru, this message translates to:
  /// **'{progress} · ждёт зарядки'**
  String settingsMoodWaitingCharge(String progress);

  /// No description provided for @settingsRunNow.
  ///
  /// In ru, this message translates to:
  /// **'Запустить сейчас'**
  String get settingsRunNow;

  /// No description provided for @settingsAnalyzeOnCharge.
  ///
  /// In ru, this message translates to:
  /// **'Анализировать только на зарядке'**
  String get settingsAnalyzeOnCharge;

  /// No description provided for @settingsPersonalModel.
  ///
  /// In ru, this message translates to:
  /// **'Персональная модель'**
  String get settingsPersonalModel;

  /// No description provided for @settingsModelTrained.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{Обучена на {count} прослушиваниях · {when}} one{Обучена на {count} прослушивании · {when}} few{Обучена на {count} прослушиваниях · {when}} many{Обучена на {count} прослушиваниях · {when}} other{Обучена на {count} прослушиваниях · {when}}}'**
  String settingsModelTrained(int count, String when);

  /// No description provided for @settingsExportTraining.
  ///
  /// In ru, this message translates to:
  /// **'Экспорт данных для обучения на ПК'**
  String get settingsExportTraining;

  /// No description provided for @settingsContextSection.
  ///
  /// In ru, this message translates to:
  /// **'КОНТЕКСТ'**
  String get settingsContextSection;

  /// No description provided for @settingsWeatherLocation.
  ///
  /// In ru, this message translates to:
  /// **'Погода и геопозиция'**
  String get settingsWeatherLocation;

  /// No description provided for @settingsHomeWork.
  ///
  /// In ru, this message translates to:
  /// **'Дом и работа'**
  String get settingsHomeWork;

  /// No description provided for @settingsAutoDetected.
  ///
  /// In ru, this message translates to:
  /// **'Определены автоматически'**
  String get settingsAutoDetected;

  /// No description provided for @settingsLibrarySection.
  ///
  /// In ru, this message translates to:
  /// **'БИБЛИОТЕКА'**
  String get settingsLibrarySection;

  /// No description provided for @settingsFolders.
  ///
  /// In ru, this message translates to:
  /// **'Папки'**
  String get settingsFolders;

  /// No description provided for @settingsFoldersExcluded.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{{count} исключено} one{{count} исключена} few{{count} исключены} many{{count} исключено} other{{count} исключены}}'**
  String settingsFoldersExcluded(int count);

  /// No description provided for @settingsRescan.
  ///
  /// In ru, this message translates to:
  /// **'Пересканировать'**
  String get settingsRescan;

  /// No description provided for @settingsVersion.
  ///
  /// In ru, this message translates to:
  /// **'OxwaldPlayer {version} · проверить обновления'**
  String settingsVersion(String version);

  /// No description provided for @settingsOff.
  ///
  /// In ru, this message translates to:
  /// **'выкл'**
  String get settingsOff;

  /// No description provided for @settingsQueueSection.
  ///
  /// In ru, this message translates to:
  /// **'ОЧЕРЕДЬ'**
  String get settingsQueueSection;

  /// No description provided for @settingsTimerSection.
  ///
  /// In ru, this message translates to:
  /// **'ТАЙМЕР СНА'**
  String get settingsTimerSection;

  /// No description provided for @settingsAppearanceSection.
  ///
  /// In ru, this message translates to:
  /// **'ВИД'**
  String get settingsAppearanceSection;

  /// No description provided for @settingsDataSection.
  ///
  /// In ru, this message translates to:
  /// **'ДАННЫЕ'**
  String get settingsDataSection;

  /// No description provided for @settingsAboutSection.
  ///
  /// In ru, this message translates to:
  /// **'О ПРИЛОЖЕНИИ'**
  String get settingsAboutSection;

  /// No description provided for @settingsScanFolders.
  ///
  /// In ru, this message translates to:
  /// **'Сканировать папки'**
  String get settingsScanFolders;

  /// No description provided for @settingsExcludedFolders.
  ///
  /// In ru, this message translates to:
  /// **'Исключённые папки'**
  String get settingsExcludedFolders;

  /// No description provided for @settingsAddFolder.
  ///
  /// In ru, this message translates to:
  /// **'Добавить папку'**
  String get settingsAddFolder;

  /// No description provided for @settingsExcludeFolder.
  ///
  /// In ru, this message translates to:
  /// **'Исключить папку'**
  String get settingsExcludeFolder;

  /// No description provided for @settingsRemoveFolder.
  ///
  /// In ru, this message translates to:
  /// **'Убрать {path}'**
  String settingsRemoveFolder(String path);

  /// No description provided for @settingsNoFolders.
  ///
  /// In ru, this message translates to:
  /// **'Не выбраны — музыка ищется через MediaStore'**
  String get settingsNoFolders;

  /// No description provided for @settingsNoExcluded.
  ///
  /// In ru, this message translates to:
  /// **'Ничего не исключено'**
  String get settingsNoExcluded;

  /// No description provided for @settingsMinDuration.
  ///
  /// In ru, this message translates to:
  /// **'Минимальная длительность'**
  String get settingsMinDuration;

  /// No description provided for @settingsMinDurationCaption.
  ///
  /// In ru, this message translates to:
  /// **'Файлы короче не считаются музыкой'**
  String get settingsMinDurationCaption;

  /// No description provided for @settingsUseMediaStore.
  ///
  /// In ru, this message translates to:
  /// **'Использовать MediaStore'**
  String get settingsUseMediaStore;

  /// No description provided for @settingsUseMediaStoreCaption.
  ///
  /// In ru, this message translates to:
  /// **'Быстрый системный индекс; выбранные папки обходятся дополнительно'**
  String get settingsUseMediaStoreCaption;

  /// No description provided for @settingsRescanCaption.
  ///
  /// In ru, this message translates to:
  /// **'Найти новые и изменённые файлы'**
  String get settingsRescanCaption;

  /// No description provided for @settingsScanPhaseEnumerating.
  ///
  /// In ru, this message translates to:
  /// **'Ищем файлы…'**
  String get settingsScanPhaseEnumerating;

  /// No description provided for @settingsScanPhaseProcessing.
  ///
  /// In ru, this message translates to:
  /// **'Читаем теги…'**
  String get settingsScanPhaseProcessing;

  /// No description provided for @settingsScanPhaseFinishing.
  ///
  /// In ru, this message translates to:
  /// **'Сохраняем…'**
  String get settingsScanPhaseFinishing;

  /// No description provided for @settingsRescanResult.
  ///
  /// In ru, this message translates to:
  /// **'Новых: {added}, удалено: {removed}'**
  String settingsRescanResult(int added, int removed);

  /// No description provided for @settingsScanFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось просканировать'**
  String get settingsScanFailed;

  /// No description provided for @settingsReadFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось загрузить настройку'**
  String get settingsReadFailed;

  /// No description provided for @settingsReadRetry.
  ///
  /// In ru, this message translates to:
  /// **'Повторить'**
  String get settingsReadRetry;

  /// No description provided for @settingsFocusPause.
  ///
  /// In ru, this message translates to:
  /// **'Пауза'**
  String get settingsFocusPause;

  /// No description provided for @settingsFocusDuck.
  ///
  /// In ru, this message translates to:
  /// **'Приглушить'**
  String get settingsFocusDuck;

  /// No description provided for @settingsFocusCallsNote.
  ///
  /// In ru, this message translates to:
  /// **'Во время звонков музыка всегда ставится на паузу'**
  String get settingsFocusCallsNote;

  /// No description provided for @settingsDuckLevel.
  ///
  /// In ru, this message translates to:
  /// **'Громкость при приглушении'**
  String get settingsDuckLevel;

  /// No description provided for @settingsGaplessCaption.
  ///
  /// In ru, this message translates to:
  /// **'Без паузы между треками альбома'**
  String get settingsGaplessCaption;

  /// No description provided for @settingsReplayGainOff.
  ///
  /// In ru, this message translates to:
  /// **'Выкл'**
  String get settingsReplayGainOff;

  /// No description provided for @settingsReplayGainTrack.
  ///
  /// In ru, this message translates to:
  /// **'По треку'**
  String get settingsReplayGainTrack;

  /// No description provided for @settingsSkipBack.
  ///
  /// In ru, this message translates to:
  /// **'Перемотка назад'**
  String get settingsSkipBack;

  /// No description provided for @settingsSkipForward.
  ///
  /// In ru, this message translates to:
  /// **'Перемотка вперёд'**
  String get settingsSkipForward;

  /// No description provided for @settingsResumeRewind.
  ///
  /// In ru, this message translates to:
  /// **'Отмотать при продолжении'**
  String get settingsResumeRewind;

  /// No description provided for @settingsBooksCaption.
  ///
  /// In ru, this message translates to:
  /// **'Для аудиокниг и кнопок в уведомлении'**
  String get settingsBooksCaption;

  /// No description provided for @settingsDislikedExcluded.
  ///
  /// In ru, this message translates to:
  /// **'Не включать дизлайки в рандом'**
  String get settingsDislikedExcluded;

  /// No description provided for @settingsSleepFade.
  ///
  /// In ru, this message translates to:
  /// **'Плавное затихание'**
  String get settingsSleepFade;

  /// No description provided for @settingsSimilarity.
  ///
  /// In ru, this message translates to:
  /// **'Похожесть в волне'**
  String get settingsSimilarity;

  /// No description provided for @settingsSimilarityMood.
  ///
  /// In ru, this message translates to:
  /// **'по настроению'**
  String get settingsSimilarityMood;

  /// No description provided for @settingsSimilaritySound.
  ///
  /// In ru, this message translates to:
  /// **'по звучанию'**
  String get settingsSimilaritySound;

  /// progress = commonProgressOf
  ///
  /// In ru, this message translates to:
  /// **'{progress} · идёт анализ'**
  String settingsMoodAnalyzing(String progress);

  /// No description provided for @settingsOnlineReco.
  ///
  /// In ru, this message translates to:
  /// **'Онлайн-рекомендации'**
  String get settingsOnlineReco;

  /// No description provided for @settingsOnlineRecoCaption.
  ///
  /// In ru, this message translates to:
  /// **'Выкл: всё работает без сети. Вкл: отправляются только исполнители и названия треков — без файлов, статистики и места.'**
  String get settingsOnlineRecoCaption;

  /// No description provided for @settingsOnlineRecoDialogTitle.
  ///
  /// In ru, this message translates to:
  /// **'Включить онлайн-рекомендации?'**
  String get settingsOnlineRecoDialogTitle;

  /// No description provided for @settingsOnlineRecoDialogBody.
  ///
  /// In ru, this message translates to:
  /// **'Чтобы подсказать, что скачать, приложение будет отправлять исполнителей и названия ваших любимых треков в открытые музыкальные каталоги. Файлы, история прослушиваний и геопозиция не передаются. Отключить можно в любой момент.'**
  String get settingsOnlineRecoDialogBody;

  /// No description provided for @settingsAllow.
  ///
  /// In ru, this message translates to:
  /// **'Разрешить'**
  String get settingsAllow;

  /// No description provided for @settingsAutoLyrics.
  ///
  /// In ru, this message translates to:
  /// **'Загружать тексты по Wi‑Fi'**
  String get settingsAutoLyrics;

  /// No description provided for @settingsAutoLyricsCaption.
  ///
  /// In ru, this message translates to:
  /// **'Сохраняются как .lrc рядом с треком'**
  String get settingsAutoLyricsCaption;

  /// No description provided for @settingsWeather.
  ///
  /// In ru, this message translates to:
  /// **'Погода'**
  String get settingsWeather;

  /// No description provided for @settingsWeatherCaption.
  ///
  /// In ru, this message translates to:
  /// **'Запрашивается по примерному месту, без аккаунта'**
  String get settingsWeatherCaption;

  /// No description provided for @settingsLocation.
  ///
  /// In ru, this message translates to:
  /// **'Геопозиция'**
  String get settingsLocation;

  /// No description provided for @settingsLocationCaption.
  ///
  /// In ru, this message translates to:
  /// **'Только на телефоне: узнаёт дом и работу. Никуда не отправляется.'**
  String get settingsLocationCaption;

  /// No description provided for @settingsTheme.
  ///
  /// In ru, this message translates to:
  /// **'Тема'**
  String get settingsTheme;

  /// No description provided for @settingsThemeDark.
  ///
  /// In ru, this message translates to:
  /// **'Тёмная'**
  String get settingsThemeDark;

  /// No description provided for @settingsThemeLight.
  ///
  /// In ru, this message translates to:
  /// **'Светлая'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In ru, this message translates to:
  /// **'Как в системе'**
  String get settingsThemeSystem;

  /// No description provided for @settingsMaterialYou.
  ///
  /// In ru, this message translates to:
  /// **'Цвета Material You'**
  String get settingsMaterialYou;

  /// No description provided for @settingsMaterialYouCaption.
  ///
  /// In ru, this message translates to:
  /// **'Акцент берётся из обоев'**
  String get settingsMaterialYouCaption;

  /// No description provided for @settingsDynamicBackground.
  ///
  /// In ru, this message translates to:
  /// **'Живой фон плеера'**
  String get settingsDynamicBackground;

  /// No description provided for @settingsDynamicBackgroundCaption.
  ///
  /// In ru, this message translates to:
  /// **'Цвет по обложке и настроению'**
  String get settingsDynamicBackgroundCaption;

  /// No description provided for @settingsBackgroundIntensity.
  ///
  /// In ru, this message translates to:
  /// **'Яркость фона'**
  String get settingsBackgroundIntensity;

  /// No description provided for @settingsLanguage.
  ///
  /// In ru, this message translates to:
  /// **'Язык'**
  String get settingsLanguage;

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In ru, this message translates to:
  /// **'Как в системе'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsLanguageRu.
  ///
  /// In ru, this message translates to:
  /// **'Русский'**
  String get settingsLanguageRu;

  /// No description provided for @settingsLanguageEn.
  ///
  /// In ru, this message translates to:
  /// **'English'**
  String get settingsLanguageEn;

  /// No description provided for @settingsTransferCaption.
  ///
  /// In ru, this message translates to:
  /// **'На новый телефон или файлом .oxbak'**
  String get settingsTransferCaption;

  /// No description provided for @settingsCheckUpdates.
  ///
  /// In ru, this message translates to:
  /// **'Проверить обновления'**
  String get settingsCheckUpdates;

  /// No description provided for @settingsAppVersion.
  ///
  /// In ru, this message translates to:
  /// **'Версия'**
  String get settingsAppVersion;

  /// No description provided for @settingsLicenses.
  ///
  /// In ru, this message translates to:
  /// **'Лицензии'**
  String get settingsLicenses;

  /// No description provided for @settingsLicensesCaption.
  ///
  /// In ru, this message translates to:
  /// **'Essentia — CC BY-NC-SA 4.0, шрифты Onest и Unbounded — OFL 1.1'**
  String get settingsLicensesCaption;

  /// No description provided for @settingsComingSoon.
  ///
  /// In ru, this message translates to:
  /// **'Скоро здесь можно будет перенести данные'**
  String get settingsComingSoon;

  /// No description provided for @onboardingAllowAccess.
  ///
  /// In ru, this message translates to:
  /// **'Разрешить доступ'**
  String get onboardingAllowAccess;

  /// No description provided for @onboardingAudioAccessCaption.
  ///
  /// In ru, this message translates to:
  /// **'Чтобы найти музыку и аудиокниги на телефоне'**
  String get onboardingAudioAccessCaption;

  /// No description provided for @onboardingDenied.
  ///
  /// In ru, this message translates to:
  /// **'Доступ не выдан'**
  String get onboardingDenied;

  /// No description provided for @onboardingOpenSettings.
  ///
  /// In ru, this message translates to:
  /// **'Открыть настройки'**
  String get onboardingOpenSettings;

  /// No description provided for @onboardingAllFiles.
  ///
  /// In ru, this message translates to:
  /// **'Все файлы'**
  String get onboardingAllFiles;

  /// No description provided for @onboardingAllFilesCaption.
  ///
  /// In ru, this message translates to:
  /// **'Необязательно. Нужен для папок с .nomedia и редких форматов, которые Android не индексирует.'**
  String get onboardingAllFilesCaption;

  /// No description provided for @onboardingAllFilesAction.
  ///
  /// In ru, this message translates to:
  /// **'Открыть'**
  String get onboardingAllFilesAction;

  /// No description provided for @onboardingNotifications.
  ///
  /// In ru, this message translates to:
  /// **'Уведомления'**
  String get onboardingNotifications;

  /// No description provided for @onboardingNotificationsCaption.
  ///
  /// In ru, this message translates to:
  /// **'Управление плеером из шторки'**
  String get onboardingNotificationsCaption;

  /// No description provided for @onboardingRemoveFolder.
  ///
  /// In ru, this message translates to:
  /// **'Убрать папку {path}'**
  String onboardingRemoveFolder(String path);

  /// No description provided for @onboardingStartScan.
  ///
  /// In ru, this message translates to:
  /// **'Начать сканирование'**
  String get onboardingStartScan;

  /// No description provided for @onboardingScanDone.
  ///
  /// In ru, this message translates to:
  /// **'Готово'**
  String get onboardingScanDone;

  /// No description provided for @onboardingSkip.
  ///
  /// In ru, this message translates to:
  /// **'Пропустить'**
  String get onboardingSkip;

  /// No description provided for @tagEditorAlbumArtist.
  ///
  /// In ru, this message translates to:
  /// **'Исполнитель альбома'**
  String get tagEditorAlbumArtist;

  /// No description provided for @tagEditorTrackNo.
  ///
  /// In ru, this message translates to:
  /// **'Номер трека'**
  String get tagEditorTrackNo;

  /// No description provided for @tagEditorDiscNo.
  ///
  /// In ru, this message translates to:
  /// **'Диск'**
  String get tagEditorDiscNo;

  /// No description provided for @tagEditorWrite.
  ///
  /// In ru, this message translates to:
  /// **'Записать'**
  String get tagEditorWrite;

  /// No description provided for @tagEditorPatternLabel.
  ///
  /// In ru, this message translates to:
  /// **'Шаблон'**
  String get tagEditorPatternLabel;

  /// No description provided for @tagEditorPatternHelp.
  ///
  /// In ru, this message translates to:
  /// **'Подстановки: %artist% %title% %album% %track% %year% %disc%. Расширение файла игнорируется.'**
  String get tagEditorPatternHelp;

  /// No description provided for @tagEditorPatternInvalid.
  ///
  /// In ru, this message translates to:
  /// **'Добавьте хотя бы одну подстановку, например %artist% - %title%'**
  String get tagEditorPatternInvalid;

  /// No description provided for @tagEditorApplyTemplate.
  ///
  /// In ru, this message translates to:
  /// **'Применить'**
  String get tagEditorApplyTemplate;

  /// No description provided for @tagEditorTemplateResult.
  ///
  /// In ru, this message translates to:
  /// **'Подошло файлов: {matched} из {total}'**
  String tagEditorTemplateResult(int matched, int total);

  /// No description provided for @tagEditorTemplateNoMatch.
  ///
  /// In ru, this message translates to:
  /// **'Ни одно имя файла не подходит под шаблон'**
  String get tagEditorTemplateNoMatch;

  /// No description provided for @tagEditorPreviewTitle.
  ///
  /// In ru, this message translates to:
  /// **'Что изменится'**
  String get tagEditorPreviewTitle;

  /// No description provided for @tagEditorNoChanges.
  ///
  /// In ru, this message translates to:
  /// **'Изменений нет'**
  String get tagEditorNoChanges;

  /// No description provided for @tagEditorCoverReplacedLine.
  ///
  /// In ru, this message translates to:
  /// **'Обложка: заменена'**
  String get tagEditorCoverReplacedLine;

  /// No description provided for @tagEditorCoverRemovedLine.
  ///
  /// In ru, this message translates to:
  /// **'Обложка: удалена'**
  String get tagEditorCoverRemovedLine;

  /// No description provided for @tagEditorInvalidNumber.
  ///
  /// In ru, this message translates to:
  /// **'Только цифры'**
  String get tagEditorInvalidNumber;

  /// No description provided for @tagEditorWriting.
  ///
  /// In ru, this message translates to:
  /// **'Записываем теги…'**
  String get tagEditorWriting;

  /// No description provided for @tagEditorReportTitle.
  ///
  /// In ru, this message translates to:
  /// **'Результат'**
  String get tagEditorReportTitle;

  /// No description provided for @tagEditorUndoneTitle.
  ///
  /// In ru, this message translates to:
  /// **'Правка отменена'**
  String get tagEditorUndoneTitle;

  /// No description provided for @tagEditorReportSummary.
  ///
  /// In ru, this message translates to:
  /// **'Записано: {ok}, ошибок: {failed}'**
  String tagEditorReportSummary(int ok, int failed);

  /// No description provided for @tagEditorReportFailures.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось записать'**
  String get tagEditorReportFailures;

  /// No description provided for @tagEditorDone.
  ///
  /// In ru, this message translates to:
  /// **'Готово'**
  String get tagEditorDone;

  /// No description provided for @tagEditorUndoLast.
  ///
  /// In ru, this message translates to:
  /// **'Отменить последнюю правку'**
  String get tagEditorUndoLast;

  /// No description provided for @tagEditorUndoConfirm.
  ///
  /// In ru, this message translates to:
  /// **'Вернуть теги {tracks}, изменённых {when}?'**
  String tagEditorUndoConfirm(String tracks, String when);

  /// No description provided for @tagEditorRestore.
  ///
  /// In ru, this message translates to:
  /// **'Вернуть'**
  String get tagEditorRestore;

  /// No description provided for @tagEditorPickTrackTitle.
  ///
  /// In ru, this message translates to:
  /// **'Взять обложку у трека'**
  String get tagEditorPickTrackTitle;

  /// No description provided for @tagEditorTrackNoCover.
  ///
  /// In ru, this message translates to:
  /// **'У этого трека нет обложки'**
  String get tagEditorTrackNoCover;

  /// No description provided for @tagEditorLoadError.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось загрузить треки'**
  String get tagEditorLoadError;

  /// No description provided for @tagEditorCoverLabel.
  ///
  /// In ru, this message translates to:
  /// **'Обложка'**
  String get tagEditorCoverLabel;

  /// No description provided for @transferFolders.
  ///
  /// In ru, this message translates to:
  /// **'Папки с аудио'**
  String get transferFolders;

  /// No description provided for @transferShowQr.
  ///
  /// In ru, this message translates to:
  /// **'Показать QR-код'**
  String get transferShowQr;

  /// No description provided for @transferPreparing.
  ///
  /// In ru, this message translates to:
  /// **'Готовим данные…'**
  String get transferPreparing;

  /// No description provided for @transferWaiting.
  ///
  /// In ru, this message translates to:
  /// **'Ждём новый телефон…'**
  String get transferWaiting;

  /// No description provided for @transferCancel.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get transferCancel;

  /// No description provided for @transferSending.
  ///
  /// In ru, this message translates to:
  /// **'Идёт передача'**
  String get transferSending;

  /// No description provided for @transferVerifying.
  ///
  /// In ru, this message translates to:
  /// **'Проверяем данные…'**
  String get transferVerifying;

  /// No description provided for @transferImporting.
  ///
  /// In ru, this message translates to:
  /// **'Переносим данные…'**
  String get transferImporting;

  /// No description provided for @transferSentDone.
  ///
  /// In ru, this message translates to:
  /// **'Готово. Данные переданы на новый телефон.'**
  String get transferSentDone;

  /// No description provided for @transferSaved.
  ///
  /// In ru, this message translates to:
  /// **'Файл сохранён'**
  String get transferSaved;

  /// No description provided for @transferShare.
  ///
  /// In ru, this message translates to:
  /// **'Поделиться'**
  String get transferShare;

  /// No description provided for @transferRetry.
  ///
  /// In ru, this message translates to:
  /// **'Повторить'**
  String get transferRetry;

  /// No description provided for @transferScanHint.
  ///
  /// In ru, this message translates to:
  /// **'Наведите камеру на QR-код на старом телефоне'**
  String get transferScanHint;

  /// No description provided for @transferPickFile.
  ///
  /// In ru, this message translates to:
  /// **'Выбрать файл (.oxbak)'**
  String get transferPickFile;

  /// No description provided for @transferReceiveFootnote.
  ///
  /// In ru, this message translates to:
  /// **'Откройте «Отправить» на старом телефоне и отсканируйте код. Или выберите готовый файл .oxbak.'**
  String get transferReceiveFootnote;

  /// No description provided for @transferNotFound.
  ///
  /// In ru, this message translates to:
  /// **'Не найдены'**
  String get transferNotFound;

  /// No description provided for @transferDone.
  ///
  /// In ru, this message translates to:
  /// **'Готово'**
  String get transferDone;

  /// No description provided for @transferCameraDenied.
  ///
  /// In ru, this message translates to:
  /// **'Нет доступа к камере. Разрешите её в настройках или выберите файл.'**
  String get transferCameraDenied;

  /// No description provided for @transferAudioRestored.
  ///
  /// In ru, this message translates to:
  /// **'Скопировано аудиофайлов: {count}'**
  String transferAudioRestored(int count);

  /// No description provided for @transferAndMore.
  ///
  /// In ru, this message translates to:
  /// **'и ещё {count}'**
  String transferAndMore(int count);

  /// No description provided for @updateAvailableTitle.
  ///
  /// In ru, this message translates to:
  /// **'Доступна версия {version} — скачать'**
  String updateAvailableTitle(String version);

  /// No description provided for @updateDownload.
  ///
  /// In ru, this message translates to:
  /// **'Скачать'**
  String get updateDownload;

  /// No description provided for @updateSnackAvailable.
  ///
  /// In ru, this message translates to:
  /// **'Доступна версия {version}'**
  String updateSnackAvailable(String version);

  /// No description provided for @updateSnackUpToDate.
  ///
  /// In ru, this message translates to:
  /// **'Установлена последняя версия'**
  String get updateSnackUpToDate;

  /// No description provided for @updateSnackFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось проверить обновления'**
  String get updateSnackFailed;

  /// No description provided for @meStats.
  ///
  /// In ru, this message translates to:
  /// **'Статистика'**
  String get meStats;

  /// No description provided for @meEqualizer.
  ///
  /// In ru, this message translates to:
  /// **'Эквалайзер'**
  String get meEqualizer;

  /// No description provided for @settingsAnalysisLogTitle.
  ///
  /// In ru, this message translates to:
  /// **'Журнал анализа'**
  String get settingsAnalysisLogTitle;

  /// No description provided for @settingsAnalysisLogNeverRun.
  ///
  /// In ru, this message translates to:
  /// **'Ещё не запускался'**
  String get settingsAnalysisLogNeverRun;

  /// No description provided for @settingsAnalysisLogEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Журнал пуст. Он заполнится после запуска анализа.'**
  String get settingsAnalysisLogEmpty;

  /// No description provided for @settingsAnalysisLogCopy.
  ///
  /// In ru, this message translates to:
  /// **'Копировать'**
  String get settingsAnalysisLogCopy;

  /// No description provided for @settingsAnalysisLogCopied.
  ///
  /// In ru, this message translates to:
  /// **'Журнал скопирован'**
  String get settingsAnalysisLogCopied;

  /// No description provided for @settingsAnalysisLogRefresh.
  ///
  /// In ru, this message translates to:
  /// **'Обновить'**
  String get settingsAnalysisLogRefresh;

  /// No description provided for @settingsAnalysisLogClear.
  ///
  /// In ru, this message translates to:
  /// **'Очистить'**
  String get settingsAnalysisLogClear;

  /// No description provided for @settingsAnalysisLogStartFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось запустить анализ'**
  String get settingsAnalysisLogStartFailed;

  /// No description provided for @musicFoldersTree.
  ///
  /// In ru, this message translates to:
  /// **'Деревом'**
  String get musicFoldersTree;

  /// No description provided for @musicAnalysisOpenSettings.
  ///
  /// In ru, this message translates to:
  /// **'Анализ настроения: {done} из {total}. Открыть настройки'**
  String musicAnalysisOpenSettings(int done, int total);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
