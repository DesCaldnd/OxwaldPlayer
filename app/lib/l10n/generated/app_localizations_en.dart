// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'OxwaldPlayer';

  @override
  String get accountTitle => 'OxwaldPass account';

  @override
  String get accountActivityCard => 'Continue on OxwaldPass';

  @override
  String get accountActivityCardHint =>
      'Show your current audiobook or track in OxwaldPass. Includes its title and playback progress.';

  @override
  String get accountRequired =>
      'Sign in to use OxwaldPlayer and sync your listening data.';

  @override
  String get accountSignIn => 'Sign in with OxwaldPass';

  @override
  String get accountLogin => 'Email or username';

  @override
  String get accountPassword => 'Password';

  @override
  String get accountTotp => 'Two-factor code';

  @override
  String get accountSignInPassword => 'Sign in with password';

  @override
  String get accountSignInPasskey => 'Use a passkey';

  @override
  String get accountOpenApproval => 'Open sign-in page';

  @override
  String get accountSignInFailed =>
      'Could not sign in to OxwaldPass. Check your credentials or try again.';

  @override
  String get accountSignOut => 'Sign out';

  @override
  String get accountOffline => 'Offline';

  @override
  String get accountSyncTitle => 'Listening data sync';

  @override
  String get accountSyncNow => 'Sync now';

  @override
  String get accountSyncReady =>
      'Statistics, ratings and audiobook progress are synchronized.';

  @override
  String get accountSyncFailed => 'Could not sync. Try again when online.';

  @override
  String get accountSyncKeyRequired =>
      'Use your recovery key to restore listening data on this device.';

  @override
  String get accountSyncRecoveryKey => 'Recovery key';

  @override
  String get accountSyncKeyHint =>
      'Keep this key. It unlocks your encrypted listening data on another device.';

  @override
  String get accountSyncEnable => 'Enable encrypted sync';

  @override
  String get accountSyncRestore => 'Restore with key';

  @override
  String get accountSyncWaitingForFiles =>
      'Some synced data will appear after the matching media files are scanned.';

  @override
  String get commonBack => 'Back';

  @override
  String get commonClose => 'Close';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonMore => 'More';

  @override
  String get commonSearch => 'Search';

  @override
  String get commonPlay => 'Play';

  @override
  String get commonPause => 'Pause';

  @override
  String get commonNext => 'Next';

  @override
  String commonNextWithTitle(String title) {
    return 'Next: $title';
  }

  @override
  String get commonPrevious => 'Previous';

  @override
  String get commonShuffle => 'Shuffle';

  @override
  String get commonWave => 'Wave';

  @override
  String get commonCollapse => 'Collapse';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonSettings => 'Settings';

  @override
  String get commonTrackActions => 'Track actions';

  @override
  String get commonNewForYou => 'New for you';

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
      other: '$countString tracks',
      one: '$countString track',
      zero: '$countString tracks',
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
      other: '$countString albums',
      one: '$countString album',
      zero: '$countString albums',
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
      other: '$countString folders',
      one: '$countString folder',
      zero: '$countString folders',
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
      other: '$countString files',
      one: '$countString file',
      zero: '$countString files',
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
      other: '$countString books',
      one: '$countString book',
      zero: '$countString books',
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
      other: '$countString audiobooks',
      one: '$countString audiobook',
      zero: '$countString audiobooks',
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
      other: '$countString events',
      one: '$countString event',
      zero: '$countString events',
    );
    return '$_temp0';
  }

  @override
  String commonDurationHm(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String commonDurationH(int hours) {
    return '$hours h';
  }

  @override
  String commonDurationM(int minutes) {
    return '$minutes min';
  }

  @override
  String commonDaysAgo(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString days ago',
      one: '$countString day ago',
      zero: '$countString days ago',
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
      other: '$countString minutes ago',
      one: '$countString minute ago',
      zero: '$countString minutes ago',
    );
    return '$_temp0';
  }

  @override
  String get commonYesterday => 'yesterday';

  @override
  String get commonToday => 'today';

  @override
  String get navMusic => 'Music';

  @override
  String get navBooks => 'Books';

  @override
  String get navPlaylists => 'Playlists';

  @override
  String get navDiscover => 'Discover';

  @override
  String get navMe => 'Me';

  @override
  String get navSections => 'Sections';

  @override
  String get miniPlayerOpen => 'Open player';

  @override
  String get miniPlayerNothing => 'Nothing playing';

  @override
  String get musicTitle => 'Music';

  @override
  String get musicSort => 'Sort';

  @override
  String get musicGrouping => 'Grouping';

  @override
  String get musicGroupRecommended => 'Recommended';

  @override
  String get musicGroupAll => 'All';

  @override
  String get musicGroupFolders => 'Folders';

  @override
  String get musicGroupArtists => 'Artists';

  @override
  String get musicGroupAlbums => 'Albums';

  @override
  String get musicRecGreetingMorning => 'Good morning';

  @override
  String get musicRecGreetingDay => 'Good afternoon';

  @override
  String get musicRecGreetingEvening => 'Good evening';

  @override
  String get musicRecGreetingNight => 'Good night';

  @override
  String get musicRecContextForMood => 'For your mood';

  @override
  String get musicRecHeroSubtitle => 'What should we start with?';

  @override
  String get musicRecMoodForYou => 'For you';

  @override
  String get musicRecQuickPicksTitle => 'Quick picks';

  @override
  String get musicRecQuickPicksSubtitle => 'Pick a track to start a radio';

  @override
  String get musicRecPlayAll => 'Play all';

  @override
  String get musicRecMixesTitle => 'Mixes for the moment';

  @override
  String get musicRecMixMomentTitle => 'Mix for the moment';

  @override
  String get musicRecMixMomentSubtitle => 'Matched to now & your taste';

  @override
  String get musicRecMixLongNotHeardTitle => 'Forgotten favorites';

  @override
  String get musicRecMixLongNotHeardSubtitle => 'Familiar tracks to revisit';

  @override
  String get musicRecMixFreshTitle => 'Fresh in library';

  @override
  String get musicRecMixFreshSubtitle => 'Recently added';

  @override
  String musicRecMixMoodTitle(String mood) {
    return '$mood wave';
  }

  @override
  String get musicRecMixMoodSubtitle => 'Curated by mood';

  @override
  String musicRecMixPlayLabel(String title) {
    return 'Play “$title”';
  }

  @override
  String musicSummary(String tracks, int hours) {
    return '$tracks · $hours h';
  }

  @override
  String get musicShuffle => 'Shuffle';

  @override
  String get musicWave => 'Wave';

  @override
  String get musicMoodAnalysisCharging => 'Mood analysis · while charging';

  @override
  String get musicTrackLikedSuffix => '♥';

  @override
  String get musicTrackNeverPlayed => 'never played';

  @override
  String get musicAlphabetIndex => 'Alphabet index';

  @override
  String get musicSearchHint => 'Title, artist, album, path';

  @override
  String get musicSearchClose => 'Close search';

  @override
  String get musicSearchEmpty => 'Nothing found';

  @override
  String get musicEmpty => 'No tracks here yet';

  @override
  String get musicLoadError => 'Couldn\'t load the library';

  @override
  String get musicSortSheetTitle => 'Sort and filter';

  @override
  String get musicSortSection => 'Sort by';

  @override
  String get musicSortByTitle => 'Title';

  @override
  String get musicSortByArtist => 'Artist';

  @override
  String get musicSortByDateAdded => 'Date added';

  @override
  String get musicSortByPlays => 'Plays';

  @override
  String get musicSortByDuration => 'Duration';

  @override
  String get musicSortByRating => 'Rating';

  @override
  String get musicSortAscending => 'Ascending';

  @override
  String get musicSortDescending => 'Descending';

  @override
  String get musicFilterSection => 'Show';

  @override
  String get musicFilterAll => 'All';

  @override
  String get musicFilterNeverPlayed => 'Never played';

  @override
  String get musicFilterLiked => 'Liked';

  @override
  String get musicFilterHidden => 'Hidden';

  @override
  String get musicMenuPlayNext => 'Play next';

  @override
  String get musicMenuAddToEnd => 'Add to end of queue';

  @override
  String get musicMenuAddToPlaylist => 'Add to playlist';

  @override
  String get musicMenuGoToArtist => 'Go to artist';

  @override
  String get musicMenuGoToAlbum => 'Go to album';

  @override
  String get musicMenuLike => 'Like';

  @override
  String get musicMenuUnlike => 'Remove like';

  @override
  String get musicMenuHide => 'Hide';

  @override
  String get musicMenuUnhide => 'Unhide';

  @override
  String get musicMenuDeleteFile => 'Delete file';

  @override
  String musicDeleteConfirmTitle(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $countString files?',
      one: 'Delete $countString file?',
    );
    return '$_temp0';
  }

  @override
  String get musicDeleteConfirmBody =>
      'Files will be removed from the device. This can\'t be undone.';

  @override
  String get musicSelectionActions => 'Actions on selected';

  @override
  String get foldersStorageRoot => 'Storage';

  @override
  String get foldersPlayFolder => 'Play folder';

  @override
  String get foldersShuffle => 'Shuffled';

  @override
  String foldersTracksInFolder(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'TRACKS IN FOLDER · $countString';
  }

  @override
  String get albumsViewToggle => 'View: grid or list';

  @override
  String get albumsSortByYear => 'By year';

  @override
  String get musicUnknownArtist => 'Unknown artist';

  @override
  String get musicUnknownAlbum => 'Unknown album';

  @override
  String musicArtistsCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString artists',
      one: '$countString artist',
      zero: '$countString artists',
    );
    return '$_temp0';
  }

  @override
  String get musicSortOptionName => 'By name';

  @override
  String get musicSortOptionCount => 'By track count';

  @override
  String get musicSortOptionPlays => 'By plays';

  @override
  String get musicSortOptionArtist => 'By artist';

  @override
  String musicTracksSection(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Tracks · $countString';
  }

  @override
  String get musicFoldersEmpty => 'No folders here';

  @override
  String get musicFolderPath => 'Folder path';

  @override
  String get selectionCancel => 'Cancel selection';

  @override
  String selectionCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Selected: $countString';
  }

  @override
  String get selectionSelectAll => 'Select all';

  @override
  String get selectionAll => 'All';

  @override
  String get selectionPlay => 'Play';

  @override
  String get selectionPlayNext => 'Play next';

  @override
  String get selectionPlayLast => 'Add to end';

  @override
  String get selectionTags => 'Tags';

  @override
  String get selectionAddToPlaylist => 'Add to playlist';

  @override
  String get selectionNewPlaylist => 'New playlist';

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

    return '“$playlist” already has $existingString of $totalString — add the other $restString?';
  }

  @override
  String tagEditorTitle(String tracks) {
    return 'Tags · $tracks';
  }

  @override
  String tagEditorChangedFields(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Fields changed: $countString';
  }

  @override
  String get tagEditorFromGallery => 'From gallery';

  @override
  String get tagEditorCopyFromTrack => 'Copy from track…';

  @override
  String get tagEditorRemoveCover => 'Remove cover';

  @override
  String get tagEditorArtist => 'Artist';

  @override
  String get tagEditorAlbum => 'Album';

  @override
  String get tagEditorTrackTitle => 'Title';

  @override
  String get tagEditorYear => 'Year';

  @override
  String get tagEditorGenre => 'Genre';

  @override
  String get tagEditorMixed => '‹mixed›';

  @override
  String get tagEditorNumberSequentially => 'Number sequentially';

  @override
  String get tagEditorFromFileName => 'From file name';

  @override
  String get tagEditorPreview => 'Preview';

  @override
  String tagEditorAndMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'and $countString more tracks',
      one: 'and $countString more track',
      zero: 'and $countString more tracks',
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
      other: 'Save to $countString files',
      one: 'Save to $countString file',
      zero: 'Save to $countString files',
    );
    return '$_temp0';
  }

  @override
  String get onboardingTitle => 'Let\'s find your music';

  @override
  String get onboardingSubtitle =>
      'Everything is stored and analysed only on your phone.';

  @override
  String get onboardingAudioAccess => 'Audio access';

  @override
  String get onboardingGranted => 'Granted';

  @override
  String get onboardingScanFolders => 'Folders to scan';

  @override
  String get onboardingAddFolder => '+ Folder';

  @override
  String onboardingSkipShort(int seconds) {
    return 'Don\'t treat files shorter than $seconds s as music';
  }

  @override
  String get onboardingContext => 'Context for recommendations';

  @override
  String get onboardingContextCaption =>
      'Weather, time, place — to guess the mood';

  @override
  String get onboardingLocationWeather => 'Location and weather';

  @override
  String get onboardingWorkCalendar => 'Work calendar';

  @override
  String get onboardingScanning => 'Scanning…';

  @override
  String onboardingFound(String tracks, String books) {
    return 'Found: $tracks, $books';
  }

  @override
  String get onboardingGoToMusic => 'Go to music';

  @override
  String get playerCollapse => 'Collapse';

  @override
  String get playerWaveOverline => 'WAVE';

  @override
  String playerWaveSource(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'based on $countString of your tracks',
      one: 'based on $countString of your tracks',
      zero: 'based on $countString of your tracks',
    );
    return '$_temp0';
  }

  @override
  String get playerTrackMenu => 'Track menu';

  @override
  String get playerContextEvening => 'Evening';

  @override
  String get playerContextWeekday => 'Weekday';

  @override
  String playerContextWeather(String condition, int temperature) {
    return '$condition, $temperature°';
  }

  @override
  String get playerWeatherCloudy => 'Cloudy';

  @override
  String get playerDislike => 'Dislike';

  @override
  String get playerLike => 'Like';

  @override
  String get playerShuffle => 'Shuffle';

  @override
  String get playerPrevious => 'Previous';

  @override
  String get playerPause => 'Pause';

  @override
  String get playerPlay => 'Play';

  @override
  String get playerNext => 'Next';

  @override
  String get playerRepeatAll => 'Repeat: all';

  @override
  String get playerRepeatOne => 'Repeat: one';

  @override
  String get playerRepeatOff => 'Repeat: off';

  @override
  String get playerDockSpeed => 'speed';

  @override
  String get playerDockTimer => 'timer';

  @override
  String get playerDockWave => 'wave';

  @override
  String get playerDockQueue => 'queue';

  @override
  String get playerPlayingFrom => 'PLAYING FROM';

  @override
  String get playerLongNotHeard => 'Not heard in a while';

  @override
  String get playerOpenArtist => 'Open artist';

  @override
  String get playerSeek => 'Track position';

  @override
  String get playerContextMorning => 'Morning';

  @override
  String get playerContextDay => 'Day';

  @override
  String get playerContextNight => 'Night';

  @override
  String get playerContextWeekend => 'Weekend';

  @override
  String get playerContextHoliday => 'Holiday';

  @override
  String get playerWeatherClear => 'Clear';

  @override
  String get playerWeatherRain => 'Rain';

  @override
  String get playerWeatherSnow => 'Snow';

  @override
  String get playerWeatherPartlyCloudy => 'Partly cloudy';

  @override
  String get playerWeatherFog => 'Fog';

  @override
  String get playerContextShortened => 'Short day';

  @override
  String get playerPlaceHome => 'At home';

  @override
  String get playerPlaceWork => 'At work';

  @override
  String get playerPlaceOnTheRoad => 'On the road';

  @override
  String get playerPlaceOtherCity => 'In another city';

  @override
  String get playerPlaceAbroad => 'Abroad';

  @override
  String get playerOutputHeadphones => 'Headphones';

  @override
  String get playerOutputBluetoothSpeaker => 'Speaker';

  @override
  String get playerOutputCar => 'Car';

  @override
  String get playerOutputSpeaker => 'Phone speaker';

  @override
  String playerContextWeatherSigned(String condition, String temperature) {
    return '$condition, $temperature°';
  }

  @override
  String get playerTimerActive => 'Timer is on';

  @override
  String playerTimerRemaining(String time) {
    return '$time left';
  }

  @override
  String playerTimerTracksLeft(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString tracks left',
      one: '$countString track left',
    );
    return '$_temp0';
  }

  @override
  String get playerTimerEndOfTrackActive =>
      'Stops at the end of the track or chapter';

  @override
  String get playerTimerCancel => 'Cancel';

  @override
  String playerTimerExtend(int minutes) {
    return '+$minutes min';
  }

  @override
  String playerTimerExtendLabel(int minutes) {
    return 'Extend by $minutes min';
  }

  @override
  String playerTimerHours(String value) {
    return '$value h';
  }

  @override
  String get playerTimerFadeInfo => 'The volume fades out before stopping';

  @override
  String playerDockTimerTracks(int count) {
    return '$count tr.';
  }

  @override
  String get playerDockTimerEnd => 'end';

  @override
  String get playerModesSourceNormalHint => 'Plays only what you picked.';

  @override
  String get playerModesSourceWaveHint =>
      'When the queue ends, the wave continues with similar tracks.';

  @override
  String get playerModesOrderInOrderHint =>
      'As in the album, folder or playlist.';

  @override
  String get playerModesOrderShuffleHint =>
      'Honest shuffle: every track plays once.';

  @override
  String get playerModesRepeatOffHint => 'Playback stops after the last track.';

  @override
  String get playerModesRepeatAllHint => 'The queue starts over.';

  @override
  String get playerModesRepeatOneHint => 'The current track loops.';

  @override
  String get playerModesRepeatOnePriority =>
      '“Repeat: one” beats order and source: while it is on, the current track plays.';

  @override
  String get moodDark => 'dark';

  @override
  String get moodEpic => 'epic';

  @override
  String get moodGloomy => 'gloomy';

  @override
  String get moodMelancholic => 'melancholic';

  @override
  String get moodSlow => 'slow';

  @override
  String get moodFemaleVocal => 'female vocals';

  @override
  String get queueBackToPlayer => 'Back to player';

  @override
  String get queueTitle => 'Queue';

  @override
  String get queueMore => 'More';

  @override
  String get queueWave => 'Wave';

  @override
  String get queueShuffle => 'Shuffle';

  @override
  String get queueRepeatAll => 'Repeat: all';

  @override
  String get queueRepeatOff => 'Repeat: off';

  @override
  String get queueNowPlaying => 'NOW PLAYING';

  @override
  String get queueHistory => 'Played';

  @override
  String queueAddedByYou(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'ADDED BY YOU · $countString';
  }

  @override
  String get queueCountedInWave => 'counted in wave';

  @override
  String queueWaveByTracks(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'WAVE · FROM $countString TRACKS',
      one: 'WAVE · FROM $countString TRACK',
      zero: 'WAVE · FROM $countString TRACKS',
    );
    return '$_temp0';
  }

  @override
  String queueNewShare(int percent) {
    return 'new ≈ $percent%';
  }

  @override
  String get queueDrag => 'Drag';

  @override
  String get queueDelete => 'Delete';

  @override
  String get queueLongNotPlayed => 'not played for a while';

  @override
  String get queueNewForYou => 'new for you';

  @override
  String get queueClearNext => 'Clear upcoming';

  @override
  String get queueToPlaylist => 'To playlist';

  @override
  String get queueNextLabel => 'next';

  @override
  String get queueRemove => 'Remove from queue';

  @override
  String get queueSurpriseTitle => 'Up next — a surprise';

  @override
  String queueSurpriseBody(String tracks, String source) {
    return '$tracks more from “$source” in random order. Each plays once.';
  }

  @override
  String get queueAllTracksSource => 'All tracks';

  @override
  String get queueShowOnce => 'Show once';

  @override
  String get queueReshuffle => 'Reshuffle';

  @override
  String get queueHideShuffled => 'Hide shuffled queue';

  @override
  String get queueHideShuffledCaption =>
      'The next track is hidden in the notification too';

  @override
  String queueNextFrom(String source) {
    return 'Next from: $source';
  }

  @override
  String get queueNextUp => 'Up next';

  @override
  String get queueRecommendations => 'Recommendations';

  @override
  String get queueRepeatOne => 'Repeat: one';

  @override
  String get queuePlayNext => 'Play next';

  @override
  String get queueMoveToStart => 'To start';

  @override
  String get queueMoveToEnd => 'To end';

  @override
  String get queueMoveUp => 'Move up';

  @override
  String get queueMoveDown => 'Move down';

  @override
  String get queueSimilar => 'Similar';

  @override
  String get queueSaveAsPlaylist => 'Save as playlist';

  @override
  String queueRemoved(int count) {
    return 'Removed from queue: $count';
  }

  @override
  String get queueUndo => 'Undo';

  @override
  String get queueHideAgain => 'Hide again';

  @override
  String get queueEmpty => 'The queue is empty';

  @override
  String get speedClose => 'Close';

  @override
  String get speedShort => 'Speed';

  @override
  String get speedTitle => 'Playback speed';

  @override
  String speedSlower(String step) {
    return 'Slower by $step';
  }

  @override
  String speedFaster(String step) {
    return 'Faster by $step';
  }

  @override
  String get speedNormal => 'Normal';

  @override
  String get speedKeepPitch => 'Keep pitch';

  @override
  String get speedKeepPitchCaption => 'The voice doesn\'t get higher';

  @override
  String get speedFootnote => 'Music shares one speed. Each book has its own.';

  @override
  String get timerTitle => 'Sleep timer';

  @override
  String get timerByTime => 'By time';

  @override
  String get timerByTracks => 'By tracks';

  @override
  String get timerMinutesUnit => 'min';

  @override
  String get timerEndOfTrack => 'End of track / chapter';

  @override
  String get timerStopAfterTracks => 'By tracks: stop after';

  @override
  String get timerLess => 'Less';

  @override
  String get timerMore => 'More';

  @override
  String timerFadeOut(int seconds) {
    return 'Fade out ($seconds s)';
  }

  @override
  String timerShakeExtend(int minutes) {
    return 'Shake — +$minutes min';
  }

  @override
  String get timerStart => 'Start';

  @override
  String get modesShort => 'Modes';

  @override
  String get modesTitle => 'Playback';

  @override
  String get modesSource => 'SOURCE';

  @override
  String get modesNormalQueue => 'Normal queue';

  @override
  String get modesWave => 'Wave';

  @override
  String get modesOrder => 'ORDER';

  @override
  String get modesInOrder => 'In order';

  @override
  String get modesShuffle => 'Shuffle';

  @override
  String get modesRepeat => 'REPEAT';

  @override
  String get modesRepeatOff => 'Don\'t repeat';

  @override
  String get modesRepeatAll => 'All';

  @override
  String get modesRepeatOne => 'One';

  @override
  String get modesWaveSeeds => 'The wave is built from tracks';

  @override
  String modesWaveContext(String factors) {
    return 'Takes into account: $factors.';
  }

  @override
  String modesBalance(int familiar, int fresh) {
    return 'familiar $familiar · new $fresh';
  }

  @override
  String get modesBalanceFootnote =>
      'The balance adjusts itself to what you listen to the end.';

  @override
  String get eqTitle => 'Equalizer';

  @override
  String eqProfile(String name) {
    return 'Profile: $name';
  }

  @override
  String get eqProfileHeadphones => 'Headphones';

  @override
  String get eqProfileAuto => 'Switches automatically on connect';

  @override
  String get eqPresetFlat => 'Flat';

  @override
  String get eqPresetBass => 'Bass';

  @override
  String get eqPresetVocal => 'Vocal';

  @override
  String get eqPresetRock => 'Rock';

  @override
  String get eqPresetSpeech => 'Speech';

  @override
  String get eqPresetCustom => '+ Custom';

  @override
  String eqDb(String value) {
    return '$value dB';
  }

  @override
  String eqKiloHertz(String value) {
    return '${value}k';
  }

  @override
  String get eqPreamp => 'Preamp';

  @override
  String get eqPreampCaption =>
      'Lowers the volume so the bass boost does not distort.';

  @override
  String get eqProfileCar => 'Car';

  @override
  String get eqProfileSpeaker => 'Speaker';

  @override
  String get eqProfileBluetoothSpeaker => 'Bluetooth speaker';

  @override
  String get eqProfileUnknown => 'Output';

  @override
  String get eqBooksProfile => 'Books';

  @override
  String get eqPresetElectronic => 'Electronic';

  @override
  String get eqSaveAsPreset => 'Save as preset';

  @override
  String get eqReset => 'Reset';

  @override
  String get eqPresetNameLabel => 'Preset name';

  @override
  String get eqSave => 'Save';

  @override
  String get eqRename => 'Rename';

  @override
  String get eqPresetDelete => 'Delete preset';

  @override
  String get eqPreampAuto => 'Auto';

  @override
  String get eqUnavailable => 'The equalizer is not available on this device.';

  @override
  String get eqBooksSpeech => 'Use «Speech» for books by default';

  @override
  String eqBand(String freq) {
    return '$freq Hz';
  }

  @override
  String get lyricsCollapse => 'Collapse lyrics';

  @override
  String lyricsSavedAs(String source) {
    return '$source · saved as .lrc';
  }

  @override
  String get lyricsTapHint => 'tap a line to seek';

  @override
  String get lyricsTitle => 'Lyrics';

  @override
  String get lyricsFindOnline => 'Find lyrics online';

  @override
  String get lyricsSearching => 'Searching lyrics…';

  @override
  String get lyricsNotFound => 'Lyrics not found';

  @override
  String get lyricsOffline => 'No connection';

  @override
  String get lyricsSourceEmbedded => 'Embedded in file';

  @override
  String get lyricsSourceFile => 'Saved .lrc file';

  @override
  String get lyricsOpen => 'Open lyrics';

  @override
  String get booksTitle => 'Books';

  @override
  String get booksContinue => 'CONTINUE';

  @override
  String booksChapterOf(int current, int total) {
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Chapter $current of $totalString';
  }

  @override
  String booksRemaining(String time) {
    return '$time left';
  }

  @override
  String booksRemainingAtSpeed(String time, String speed, String timeAtSpeed) {
    return '$time left · at $speed× — $timeAtSpeed';
  }

  @override
  String booksFilterListening(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Listening · $countString';
  }

  @override
  String booksFilterNotStarted(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Not started · $countString';
  }

  @override
  String booksFilterFinished(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Finished · $countString';
  }

  @override
  String booksDurationRemaining(String duration, String remaining) {
    return '$duration · $remaining left';
  }

  @override
  String booksDurationNotStarted(String duration) {
    return '$duration · not started';
  }

  @override
  String get booksHint =>
      'Found automatically: long files, the “Audiobook” tag, folders with chapters. Wrong? Long-press → “This is music”.';

  @override
  String get booksIsMusic => 'This is music';

  @override
  String get bookPlayerOverline => 'AUDIOBOOK';

  @override
  String get bookPlayerBookmarks => 'Bookmarks';

  @override
  String bookPlayerChapter(int number, String title) {
    return 'Chapter $number · “$title”';
  }

  @override
  String get bookPlayerWholeBook => 'Whole book';

  @override
  String bookPlayerRemainingAtSpeed(
    String time,
    String timeAtSpeed,
    String speed,
  ) {
    return '$time left ($timeAtSpeed at $speed×)';
  }

  @override
  String bookPlayerChapterElapsed(String time) {
    return '$time of chapter';
  }

  @override
  String get bookPlayerPrevChapter => 'Previous chapter';

  @override
  String get bookPlayerNextChapter => 'Next chapter';

  @override
  String bookPlayerBack(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Back $countString seconds',
      one: 'Back $countString second',
      zero: 'Back $countString seconds',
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
      other: 'Forward $countString seconds',
      one: 'Forward $countString second',
      zero: 'Forward $countString seconds',
    );
    return '$_temp0';
  }

  @override
  String get bookPlayerPlay => 'Play';

  @override
  String get bookPlayerDockSpeed => 'speed';

  @override
  String get bookPlayerEndOfChapter => 'end of ch.';

  @override
  String get bookPlayerDockTimer => 'timer';

  @override
  String get bookPlayerDockChapters => 'chapters';

  @override
  String get bookPlayerDockBookmark => 'bookmark';

  @override
  String get booksActions => 'Book actions';

  @override
  String get booksMarkFinished => 'Mark as finished';

  @override
  String get booksMarkNotStarted => 'Mark as not started';

  @override
  String get booksDeleteConfirmTitle => 'Delete the book?';

  @override
  String get booksDeleteConfirmBody =>
      'The book\'s files will be deleted from the phone.';

  @override
  String get booksEmpty => 'No audiobooks yet';

  @override
  String get booksEmptyFilter => 'Nothing here yet';

  @override
  String booksDurationFinished(String duration) {
    return '$duration · finished';
  }

  @override
  String get booksOpenPlayer => 'Open book player';

  @override
  String get bookPlayerChapters => 'Chapters';

  @override
  String get bookPlayerAddBookmark => 'Add bookmark';

  @override
  String get bookPlayerBookmarkNote => 'Note';

  @override
  String get bookPlayerBookmarkSave => 'Save';

  @override
  String get bookPlayerNoBookmarks => 'No bookmarks yet';

  @override
  String get bookPlayerDeleteBookmark => 'Delete bookmark';

  @override
  String get bookPlayerBookSeek => 'Position in the book';

  @override
  String get bookPlayerChapterSeek => 'Position in the chapter';

  @override
  String get bookPlayerNotFound => 'Book not found';

  @override
  String get playlistsTitle => 'Playlists';

  @override
  String get playlistsNew => 'New playlist';

  @override
  String get playlistsSmartSection => 'BUILT AUTOMATICALLY';

  @override
  String get playlistsLiked => 'Liked';

  @override
  String get playlistsThisEvening => 'For this evening';

  @override
  String get playlistsByContext => 'by context';

  @override
  String get playlistsDownloadedNotPlayed => 'Downloaded, never played';

  @override
  String get playlistsMine => 'MINE';

  @override
  String get playlistsPlay => 'Play playlist';

  @override
  String get playlistsImportM3u => 'Import M3U';

  @override
  String get playlistsExport => 'Export';

  @override
  String get playlistsRecentlyAdded => 'Recently added';

  @override
  String get playlistsFrequent => 'Often played';

  @override
  String get playlistsNeverPlayed => 'Never played';

  @override
  String get playlistsMoodSection => 'BY MOOD';

  @override
  String get playlistsMoodCalm => 'Calm';

  @override
  String get playlistsMoodEnergetic => 'Energetic';

  @override
  String get playlistsMoodSad => 'Sad';

  @override
  String get playlistsNameLabel => 'Name';

  @override
  String get playlistsCreate => 'Create';

  @override
  String get playlistsSave => 'Save';

  @override
  String get playlistsRename => 'Rename';

  @override
  String get playlistsDelete => 'Delete playlist';

  @override
  String get playlistsDeleteTitle => 'Delete playlist?';

  @override
  String playlistsDeleteBody(String name) {
    return '“$name” will be deleted. The tracks stay in your library.';
  }

  @override
  String get playlistsChangeCover => 'Change cover';

  @override
  String get playlistsExportM3u => 'Export to M3U8';

  @override
  String get playlistsSort => 'Sort';

  @override
  String get playlistsSortManual => 'Manual order';

  @override
  String get playlistsEmpty => 'No tracks in this playlist yet';

  @override
  String get playlistsNotFound => 'Playlist not found';

  @override
  String get playlistsCoverLabel => 'Playlist cover';

  @override
  String playlistsAdded(int count) {
    return 'Added: $count';
  }

  @override
  String playlistsDuplicateTitle(int existing, int total) {
    return 'Already have $existing of $total, add the rest?';
  }

  @override
  String playlistsDuplicateAllTitle(int total) {
    return 'All $total are already in the playlist. Add them again?';
  }

  @override
  String get playlistsAddRest => 'Add the rest';

  @override
  String get playlistsAddAll => 'Add all';

  @override
  String playlistsImported(String name, int added, int unresolved) {
    return 'Imported “$name”: $added, not found: $unresolved';
  }

  @override
  String playlistsExported(String path) {
    return 'Exported: $path';
  }

  @override
  String playlistsExportedMany(int count) {
    return 'Playlists exported: $count';
  }

  @override
  String get playlistsError => 'The action failed';

  @override
  String get playlistsRemovedTrack => 'Removed from the playlist';

  @override
  String get statsTitle => 'Me';

  @override
  String get statsTransfer => 'Data transfer';

  @override
  String get statsSettings => 'Settings';

  @override
  String get statsWeek => 'Week';

  @override
  String get statsMonth => 'Month';

  @override
  String get statsYear => 'Year';

  @override
  String get statsAllTime => 'All time';

  @override
  String get statsListenedLabel => 'listened';

  @override
  String statsPlaysLabel(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'plays',
      one: 'play',
      zero: 'plays',
    );
    return '$_temp0';
  }

  @override
  String get statsLibraryLabel => 'of library';

  @override
  String get statsMinutesPerDay => 'Minutes per day';

  @override
  String get statsMoodMap => 'Mood map';

  @override
  String get statsMoodEnergetic => 'energetic';

  @override
  String get statsMoodBright => 'bright';

  @override
  String get statsTopArtists => 'Top artists';

  @override
  String get statsNeverOpened => 'Never opened';

  @override
  String statsNeverOpenedCaption(String tracks, int percent) {
    return '$tracks · $percent% of library';
  }

  @override
  String get statsForgottenFavorites => 'Forgotten favourites';

  @override
  String statsForgottenCaption(String tracks, int days) {
    return '$tracks: played a lot, but > $days days ago';
  }

  @override
  String get trackStatsTitle => 'About track';

  @override
  String trackStatsPlaysLabel(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'plays',
      one: 'play',
      zero: 'plays',
    );
    return '$_temp0';
  }

  @override
  String get trackStatsTotalLabel => 'total';

  @override
  String trackStatsQuickSkipsLabel(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'quick skips',
      one: 'quick skip',
      zero: 'quick skips',
    );
    return '$_temp0';
  }

  @override
  String trackStatsFirst(String date) {
    return 'First: $date';
  }

  @override
  String trackStatsLast(String when) {
    return 'Last time: $when';
  }

  @override
  String get trackStatsByMonth => 'By month';

  @override
  String get trackStatsWhenYouListen => 'When you listen to it';

  @override
  String get trackStatsEveningNight => 'Evening, night';

  @override
  String get trackStatsCloudyRain => 'Cloudy, rain';

  @override
  String get trackStatsAutumnWinter => 'Autumn, winter';

  @override
  String get trackStatsHome => 'At home';

  @override
  String get trackStatsProfileHint =>
      'Distinct profile: the wave plays it in the evening and in bad weather.';

  @override
  String get trackStatsWaveFromTrack => 'Wave from this track';

  @override
  String get statsScreenTitle => 'Statistics';

  @override
  String get statsPreviousPeriod => 'Previous period';

  @override
  String get statsNextPeriod => 'Next period';

  @override
  String statsRange(String start, String end) {
    return '$start – $end';
  }

  @override
  String statsUniqueTracksLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'unique tracks',
      one: 'unique track',
    );
    return '$_temp0';
  }

  @override
  String get statsHoursPerMonth => 'Hours per month';

  @override
  String statsChartSemantics(
    String title,
    String total,
    String peak,
    String date,
  ) {
    return '$title: $total in total. Peak $peak on $date.';
  }

  @override
  String get statsPeriodEmpty => 'No listening in this period';

  @override
  String get statsTops => 'Top';

  @override
  String get statsTopTracksTab => 'Tracks';

  @override
  String get statsTopArtistsTab => 'Artists';

  @override
  String get statsTopAlbumsTab => 'Albums';

  @override
  String get statsTopFoldersTab => 'Folders';

  @override
  String statsTopRowSemantics(int rank, String name, String value) {
    return '$rank. $name, $value';
  }

  @override
  String get statsMoodEmpty => 'Tracks are still being analyzed';

  @override
  String statsMoodSemantics(String tracks, String area) {
    return 'Mood map: $tracks. Most time: $area.';
  }

  @override
  String get statsMoodAreaEnergeticBright => 'energetic and bright';

  @override
  String get statsMoodAreaEnergeticDark => 'energetic and dark';

  @override
  String get statsMoodAreaCalmBright => 'calm and bright';

  @override
  String get statsMoodAreaCalmDark => 'calm and dark';

  @override
  String get statsActivity => 'When you listen';

  @override
  String statsActivitySemantics(String day, int hour) {
    return 'Activity by day and hour. Most often: $day, $hour:00.';
  }

  @override
  String get statsLibraryShareTitle => 'Library listened';

  @override
  String statsLibraryShareCaption(int listened, String total) {
    return '$listened of $total';
  }

  @override
  String get statsNeverOpenedEmpty => 'You\'ve opened every track';

  @override
  String get statsForgottenEmpty => 'No forgotten favorites';

  @override
  String get statsShowMore => 'Show more';

  @override
  String statsPlayTrack(String title) {
    return 'Play “$title”';
  }

  @override
  String statsDeleteTrack(String title) {
    return 'Delete “$title”';
  }

  @override
  String statsListensCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count listens',
      one: '$count listen',
    );
    return '$_temp0';
  }

  @override
  String get statsAudiobooks => 'Audiobooks';

  @override
  String statsBooksFinishedLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'books finished',
      one: 'book finished',
    );
    return '$_temp0';
  }

  @override
  String get statsLoadError => 'Couldn\'t compute statistics';

  @override
  String get statsRetry => 'Retry';

  @override
  String get trackStatsNever => 'not yet';

  @override
  String trackStatsCompletion(int percent) {
    return 'Played to the end: $percent%';
  }

  @override
  String get trackStatsProfileStrong =>
      'Distinct profile: the wave plays it at moments like these.';

  @override
  String get trackStatsProfileWeak => 'Even profile: it plays at any time.';

  @override
  String get trackStatsContextEmpty =>
      'Not enough listens yet to tell when it plays.';

  @override
  String trackStatsContextRow(String label, int percent) {
    return '$label: $percent%';
  }

  @override
  String get trackStatsSeasonWinter => 'Winter';

  @override
  String get trackStatsSeasonSpring => 'Spring';

  @override
  String get trackStatsSeasonSummer => 'Summer';

  @override
  String get trackStatsSeasonAutumn => 'Autumn';

  @override
  String get trackStatsTempFrost => 'Frost';

  @override
  String get trackStatsTempCold => 'Cold';

  @override
  String get trackStatsTempCool => 'Cool';

  @override
  String get trackStatsTempWarm => 'Warm';

  @override
  String get trackStatsTempHot => 'Hot';

  @override
  String get trackStatsLight => 'Daylight';

  @override
  String get trackStatsDark => 'Dark';

  @override
  String get trackStatsPlaceOther => 'Elsewhere';

  @override
  String get trackStatsSimilar => 'Similar tracks';

  @override
  String get trackStatsMood => 'Mood';

  @override
  String trackStatsMoodSemantics(String area) {
    return 'Track mood: $area';
  }

  @override
  String get trackStatsNotFound => 'Track not found';

  @override
  String trackStatsSampleRate(String khz) {
    return '$khz kHz';
  }

  @override
  String trackStatsBitrate(int kbps) {
    return '$kbps kbps';
  }

  @override
  String get discoverTitle => 'Discover';

  @override
  String get discoverSubtitle =>
      'What to download — based on your library. Updated today.';

  @override
  String get discoverLegalSection => 'LEGAL TO DOWNLOAD';

  @override
  String discoverAlbumMeta(String artist, String tracks) {
    return '$artist · album · $tracks';
  }

  @override
  String discoverTrackMeta(String artist) {
    return '$artist · track';
  }

  @override
  String discoverSimilarTo(String artists) {
    return 'Similar to: $artists';
  }

  @override
  String get discoverDownload => 'Download';

  @override
  String get discoverDownloadAlbum => 'Download album';

  @override
  String get discoverFindYourself => 'FIND IT YOURSELF';

  @override
  String get discoverCopyTitle => 'Copy title';

  @override
  String discoverReasonHaveAlbums(int owned, int total) {
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$totalString albums',
      one: '$totalString album',
    );
    return 'You have $owned of $_temp0';
  }

  @override
  String discoverReasonListenedWith(String artist) {
    return 'Listened together with $artist';
  }

  @override
  String get discoverReasonNewRelease => 'New release from a favourite artist';

  @override
  String get discoverReasonEarlyAlbum => 'An early album you are missing';

  @override
  String discoverArtistPrefix(String name) {
    return 'Artist: $name';
  }

  @override
  String discoverSingleYear(String year) {
    return '(single, $year)';
  }

  @override
  String get discoverArtistsSection => 'ARTISTS';

  @override
  String get discoverRefresh => 'Refresh';

  @override
  String get discoverConsentTitle => 'Online recommendations';

  @override
  String get discoverConsentBody =>
      'To suggest new music the app will send only the names of your favourite artists and album titles to MusicBrainz, ListenBrainz, Jamendo and the Internet Archive. Files, tags, statistics and playlists stay on the phone. Answers are kept for 7 days so this tab works offline. You can turn it off at any time.';

  @override
  String get discoverConsentAllow => 'Allow';

  @override
  String get discoverConsentRevoke => 'Turn off online recommendations';

  @override
  String get discoverLoading => 'Searching based on your library…';

  @override
  String get discoverEmpty =>
      'Nothing to suggest yet. Listen to more music and the list will appear.';

  @override
  String get discoverOffline => 'Offline — showing saved data';

  @override
  String get discoverError => 'Could not build the list';

  @override
  String get discoverRetry => 'Retry';

  @override
  String get discoverCopied => 'Copied';

  @override
  String discoverCopyLine(String line) {
    return 'Download: $line';
  }

  @override
  String get discoverDownloadFailed => 'Download failed';

  @override
  String get discoverDownloaded => 'Downloaded';

  @override
  String discoverDownloadingPercent(String percent) {
    return 'Downloading, $percent';
  }

  @override
  String get transferTitle => 'Move to a new phone';

  @override
  String get transferSend => 'Send';

  @override
  String get transferReceive => 'Receive';

  @override
  String get transferWhat => 'What to transfer';

  @override
  String get transferListeningStats => 'Listening statistics';

  @override
  String get transferLikes => 'Likes and dislikes';

  @override
  String get transferPlaylistsQueue => 'Playlists and queue';

  @override
  String get transferBookProgress => 'Audiobook progress';

  @override
  String get transferMoodModel => 'Mood analysis and trained model';

  @override
  String get transferAudioFiles => 'Transfer audio files';

  @override
  String transferAudioSize(String size, int minutes) {
    return '$size GB · ~$minutes min';
  }

  @override
  String get transferQrTitle => 'QR code to connect';

  @override
  String get transferQrSubtitle => 'Scan it on the new phone';

  @override
  String get transferQrBody =>
      'Both phones on the same Wi‑Fi network. The connection is encrypted, the code is single-use.';

  @override
  String get transferSaveFile => 'Save as file (.oxbak)';

  @override
  String get transferFootnote =>
      'On the new phone tracks are matched by path, hash and tags. If the files are already there, only statistics are transferred.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsPlaybackSection => 'PLAYBACK';

  @override
  String get settingsAudioFocus => 'When another app takes audio';

  @override
  String get settingsAudioFocusCaption => 'For example, video recording';

  @override
  String get settingsAudioFocusValue => 'Keep playing, except calls';

  @override
  String get settingsGapless => 'Gapless';

  @override
  String get settingsNormalization => 'Volume normalization';

  @override
  String get settingsNormalizationAlbum => 'By album';

  @override
  String get settingsCrossfade => 'Crossfade';

  @override
  String settingsSeconds(int seconds) {
    return '$seconds s';
  }

  @override
  String get settingsSmartSection => 'SMART FEATURES';

  @override
  String get settingsMoodAnalysis => 'Mood analysis';

  @override
  String settingsMoodWaitingCharge(String progress) {
    return '$progress · waiting for charger';
  }

  @override
  String get settingsRunNow => 'Run now';

  @override
  String get settingsAnalyzeOnCharge => 'Analyse only while charging';

  @override
  String get settingsPersonalModel => 'Personal model';

  @override
  String settingsModelTrained(int count, String when) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Trained on $countString plays · $when',
      one: 'Trained on $countString play · $when',
      zero: 'Trained on $countString plays · $when',
    );
    return '$_temp0';
  }

  @override
  String get settingsExportTraining => 'Export training data for PC';

  @override
  String get settingsContextSection => 'CONTEXT';

  @override
  String get settingsWeatherLocation => 'Weather and location';

  @override
  String get settingsHomeWork => 'Home and work';

  @override
  String get settingsAutoDetected => 'Detected automatically';

  @override
  String get settingsLibrarySection => 'LIBRARY';

  @override
  String get settingsFolders => 'Folders';

  @override
  String settingsFoldersExcluded(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString excluded',
      one: '$countString excluded',
      zero: '$countString excluded',
    );
    return '$_temp0';
  }

  @override
  String get settingsRescan => 'Rescan';

  @override
  String settingsVersion(String version) {
    return 'OxwaldPlayer $version · check for updates';
  }

  @override
  String get settingsOff => 'off';

  @override
  String get settingsQueueSection => 'QUEUE';

  @override
  String get settingsTimerSection => 'SLEEP TIMER';

  @override
  String get settingsAppearanceSection => 'APPEARANCE';

  @override
  String get settingsDataSection => 'DATA';

  @override
  String get settingsAboutSection => 'ABOUT';

  @override
  String get settingsScanFolders => 'Scan folders';

  @override
  String get settingsExcludedFolders => 'Excluded folders';

  @override
  String get settingsAddFolder => 'Add folder';

  @override
  String get settingsExcludeFolder => 'Exclude folder';

  @override
  String settingsRemoveFolder(String path) {
    return 'Remove $path';
  }

  @override
  String get settingsNoFolders => 'None — music is found via MediaStore';

  @override
  String get settingsNoExcluded => 'Nothing excluded';

  @override
  String get settingsMinDuration => 'Minimum duration';

  @override
  String get settingsMinDurationCaption =>
      'Shorter files are not treated as music';

  @override
  String get settingsUseMediaStore => 'Use MediaStore';

  @override
  String get settingsUseMediaStoreCaption =>
      'Fast system index; selected folders are walked in addition';

  @override
  String get settingsRescanCaption => 'Find new and changed files';

  @override
  String get settingsScanPhaseEnumerating => 'Looking for files…';

  @override
  String get settingsScanPhaseProcessing => 'Reading tags…';

  @override
  String get settingsScanPhaseFinishing => 'Saving…';

  @override
  String settingsRescanResult(int added, int removed) {
    final intl.NumberFormat addedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String addedString = addedNumberFormat.format(added);
    final intl.NumberFormat removedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String removedString = removedNumberFormat.format(removed);

    return 'New: $addedString, removed: $removedString';
  }

  @override
  String get settingsScanFailed => 'Scan failed';

  @override
  String get settingsReadFailed => 'Could not load this setting';

  @override
  String get settingsReadRetry => 'Retry';

  @override
  String get settingsFocusPause => 'Pause';

  @override
  String get settingsFocusDuck => 'Lower volume';

  @override
  String get settingsFocusCallsNote => 'Music always pauses during calls';

  @override
  String get settingsDuckLevel => 'Lowered volume';

  @override
  String get settingsGaplessCaption => 'No pause between album tracks';

  @override
  String get settingsReplayGainOff => 'Off';

  @override
  String get settingsReplayGainTrack => 'By track';

  @override
  String get settingsSkipBack => 'Skip back';

  @override
  String get settingsSkipForward => 'Skip forward';

  @override
  String get settingsResumeRewind => 'Rewind on resume';

  @override
  String get settingsBooksCaption => 'For audiobooks and notification buttons';

  @override
  String get settingsDislikedExcluded => 'Keep disliked tracks out of shuffle';

  @override
  String get settingsSleepFade => 'Fade out';

  @override
  String get settingsSimilarity => 'Wave similarity';

  @override
  String get settingsSimilarityMood => 'by mood';

  @override
  String get settingsSimilaritySound => 'by sound';

  @override
  String settingsMoodAnalyzing(String progress) {
    return '$progress · analysing';
  }

  @override
  String get settingsOnlineReco => 'Online recommendations';

  @override
  String get settingsOnlineRecoCaption =>
      'Off: everything works offline. On: only artists and track titles are sent — no files, stats or location.';

  @override
  String get settingsOnlineRecoDialogTitle => 'Turn on online recommendations?';

  @override
  String get settingsOnlineRecoDialogBody =>
      'To suggest what to download, the app will send the artists and titles of your favourite tracks to open music catalogues. Files, listening history and location are never sent. You can turn it off at any time.';

  @override
  String get settingsAllow => 'Allow';

  @override
  String get settingsAutoLyrics => 'Fetch lyrics on Wi‑Fi';

  @override
  String get settingsAutoLyricsCaption => 'Saved as .lrc next to the track';

  @override
  String get settingsWeather => 'Weather';

  @override
  String get settingsWeatherCaption =>
      'Requested for an approximate place, no account';

  @override
  String get settingsLocation => 'Location';

  @override
  String get settingsLocationCaption =>
      'On the phone only: learns home and work. Never sent anywhere.';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsMaterialYou => 'Material You colours';

  @override
  String get settingsMaterialYouCaption => 'Accent taken from the wallpaper';

  @override
  String get settingsDynamicBackground => 'Dynamic player background';

  @override
  String get settingsDynamicBackgroundCaption => 'Colour from artwork and mood';

  @override
  String get settingsBackgroundIntensity => 'Background intensity';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLanguageSystem => 'System';

  @override
  String get settingsLanguageRu => 'Русский';

  @override
  String get settingsLanguageEn => 'English';

  @override
  String get settingsTransferCaption => 'To a new phone or as an .oxbak file';

  @override
  String get settingsCheckUpdates => 'Check for updates';

  @override
  String get settingsAppVersion => 'Version';

  @override
  String get settingsLicenses => 'Licenses';

  @override
  String get settingsLicensesCaption =>
      'Essentia — CC BY-NC-SA 4.0, Onest and Unbounded fonts — OFL 1.1';

  @override
  String get settingsComingSoon => 'Data transfer is coming soon';

  @override
  String get onboardingAllowAccess => 'Allow access';

  @override
  String get onboardingAudioAccessCaption =>
      'To find music and audiobooks on the phone';

  @override
  String get onboardingDenied => 'Not granted';

  @override
  String get onboardingOpenSettings => 'Open settings';

  @override
  String get onboardingAllFiles => 'All files';

  @override
  String get onboardingAllFilesCaption =>
      'Optional. Needed for .nomedia folders and rare formats Android does not index.';

  @override
  String get onboardingAllFilesAction => 'Open';

  @override
  String get onboardingNotifications => 'Notifications';

  @override
  String get onboardingNotificationsCaption =>
      'Player controls in the notification shade';

  @override
  String onboardingRemoveFolder(String path) {
    return 'Remove folder $path';
  }

  @override
  String get onboardingStartScan => 'Start scanning';

  @override
  String get onboardingScanDone => 'Done';

  @override
  String get onboardingSkip => 'Skip';

  @override
  String get tagEditorAlbumArtist => 'Album artist';

  @override
  String get tagEditorTrackNo => 'Track №';

  @override
  String get tagEditorDiscNo => 'Disc №';

  @override
  String get tagEditorWrite => 'Write';

  @override
  String get tagEditorPatternLabel => 'Pattern';

  @override
  String get tagEditorPatternHelp =>
      'Placeholders: %artist% %title% %album% %track% %year% %disc%. The file extension is ignored.';

  @override
  String get tagEditorPatternInvalid =>
      'Add at least one placeholder, e.g. %artist% - %title%';

  @override
  String get tagEditorApplyTemplate => 'Apply';

  @override
  String tagEditorTemplateResult(int matched, int total) {
    final intl.NumberFormat matchedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String matchedString = matchedNumberFormat.format(matched);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Matched $matchedString of $totalString files';
  }

  @override
  String get tagEditorTemplateNoMatch => 'No file name matches the pattern';

  @override
  String get tagEditorPreviewTitle => 'Changes to write';

  @override
  String get tagEditorNoChanges => 'Nothing to change';

  @override
  String get tagEditorCoverReplacedLine => 'Cover: replaced';

  @override
  String get tagEditorCoverRemovedLine => 'Cover: removed';

  @override
  String get tagEditorInvalidNumber => 'Digits only';

  @override
  String get tagEditorWriting => 'Writing tags…';

  @override
  String get tagEditorReportTitle => 'Result';

  @override
  String get tagEditorUndoneTitle => 'Edit undone';

  @override
  String tagEditorReportSummary(int ok, int failed) {
    final intl.NumberFormat okNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String okString = okNumberFormat.format(ok);
    final intl.NumberFormat failedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String failedString = failedNumberFormat.format(failed);

    return 'Written: $okString, failed: $failedString';
  }

  @override
  String get tagEditorReportFailures => 'Failed files';

  @override
  String get tagEditorDone => 'Done';

  @override
  String get tagEditorUndoLast => 'Undo last edit';

  @override
  String tagEditorUndoConfirm(String tracks, String when) {
    return 'Restore the tags of $tracks changed on $when?';
  }

  @override
  String get tagEditorRestore => 'Restore';

  @override
  String get tagEditorPickTrackTitle => 'Copy cover from track';

  @override
  String get tagEditorTrackNoCover => 'This track has no cover';

  @override
  String get tagEditorLoadError => 'Could not load the tracks';

  @override
  String get tagEditorCoverLabel => 'Cover';

  @override
  String get transferFolders => 'Audio folders';

  @override
  String get transferShowQr => 'Show QR code';

  @override
  String get transferPreparing => 'Preparing data…';

  @override
  String get transferWaiting => 'Waiting for the new phone…';

  @override
  String get transferCancel => 'Cancel';

  @override
  String get transferSending => 'Transferring';

  @override
  String get transferVerifying => 'Verifying data…';

  @override
  String get transferImporting => 'Importing data…';

  @override
  String get transferSentDone =>
      'Done. The data has been sent to the new phone.';

  @override
  String get transferSaved => 'File saved';

  @override
  String get transferShare => 'Share';

  @override
  String get transferRetry => 'Retry';

  @override
  String get transferScanHint =>
      'Point the camera at the QR code on the old phone';

  @override
  String get transferPickFile => 'Choose a file (.oxbak)';

  @override
  String get transferReceiveFootnote =>
      'Open “Send” on the old phone and scan the code. Or choose a ready .oxbak file.';

  @override
  String get transferNotFound => 'Not found';

  @override
  String get transferDone => 'Done';

  @override
  String get transferCameraDenied =>
      'No camera access. Allow it in settings or choose a file.';

  @override
  String transferAudioRestored(int count) {
    return 'Audio files copied: $count';
  }

  @override
  String transferAndMore(int count) {
    return 'and $count more';
  }

  @override
  String updateAvailableTitle(String version) {
    return 'Version $version is available — download';
  }

  @override
  String get updateDownload => 'Download';

  @override
  String updateSnackAvailable(String version) {
    return 'Version $version is available';
  }

  @override
  String get updateSnackUpToDate => 'You have the latest version';

  @override
  String get updateSnackFailed => 'Could not check for updates';

  @override
  String get meStats => 'Statistics';

  @override
  String get meEqualizer => 'Equalizer';

  @override
  String get settingsAnalysisLogTitle => 'Analysis log';

  @override
  String get settingsAnalysisLogNeverRun => 'Not run yet';

  @override
  String get settingsAnalysisLogEmpty =>
      'The log is empty. It fills in once an analysis has run.';

  @override
  String get settingsAnalysisLogCopy => 'Copy';

  @override
  String get settingsAnalysisLogCopied => 'Log copied';

  @override
  String get settingsAnalysisLogRefresh => 'Refresh';

  @override
  String get settingsAnalysisLogClear => 'Clear';

  @override
  String get settingsAnalysisLogStartFailed => 'Could not start the analysis';

  @override
  String get musicFoldersTree => 'As tree';

  @override
  String musicAnalysisOpenSettings(int done, int total) {
    final intl.NumberFormat doneNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String doneString = doneNumberFormat.format(done);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Mood analysis: $doneString of $totalString. Open settings';
  }
}
