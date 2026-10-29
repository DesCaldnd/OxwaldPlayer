// drift is a dependency of oxwald_data (same pub workspace); only the test imports it directly.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/discover.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/discover/discover_controller.dart';
import 'package:oxwald_app/features/discover/discover_screen.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

import '../../helpers.dart';

class FakeConsent implements DiscoverConsentStore {
  FakeConsent(this.value);

  bool value;
  final writes = <bool>[];

  @override
  Future<bool> read() async => value;

  @override
  Future<void> write(bool v) async {
    value = v;
    writes.add(v);
  }
}

class FakeDiscoverRepository implements DiscoverRepository {
  FakeDiscoverRepository(this.feed);

  DiscoverFeed feed;
  Object? loadError;
  Completer<void>? loadGate;
  final loads = <bool>[];
  final downloads = <String>[];
  Object? downloadError;
  Completer<void>? downloadGate;
  void Function(double)? progressSink;

  @override
  bool get jamendoEnabled => true;

  @override
  Future<DiscoverFeed> load({bool refresh = false}) async {
    loads.add(refresh);
    if (loadGate != null) await loadGate!.future;
    if (loadError != null) throw loadError!;
    return feed;
  }

  @override
  Future<List<String>> download(DiscoverItem item, {void Function(double fraction)? onProgress}) async {
    downloads.add(item.id);
    progressSink = onProgress;
    onProgress?.call(0.6);
    if (downloadGate != null) await downloadGate!.future;
    if (downloadError != null) throw downloadError!;
    return ['/m/x.mp3'];
  }
}

DiscoverLicense _cc(String path) => DiscoverLicense.fromUrl('https://creativecommons.org/licenses/$path/')!;

final _album = DiscoverItem(
  id: 'jamendo:a1',
  kind: DiscoverKind.album,
  title: 'Береговая линия',
  artist: 'Солёный Ветер',
  album: 'Береговая линия',
  coverUrl: 'https://img.example/cover.jpg',
  reason: const DiscoverReason(DiscoverReasonKind.similarTo, names: ['Тихий Порт', 'Серый Шёлк']),
  source: DiscoverSource.jamendo,
  license: _cc('by-sa/3.0'),
  files: [for (var i = 1; i <= 9; i++) RemoteAudio(url: Uri.parse('https://dl/$i'), title: 't$i', trackNo: i)],
);

final _track = DiscoverItem(
  id: 'ia:polyn',
  kind: DiscoverKind.track,
  title: 'Тёмный лес, светлый дым',
  artist: 'Нетлейбл «Полынь»',
  reason: const DiscoverReason(DiscoverReasonKind.listenedWith, names: ['Северный Свет']),
  source: DiscoverSource.internetArchive,
  license: _cc('by-nc/4.0'),
  files: [RemoteAudio(url: Uri.parse('https://dl/p'), title: 'p')],
  isSingle: true,
);

const _missing = DiscoverItem(
  id: 'mb:1',
  kind: DiscoverKind.album,
  title: 'Окалина',
  artist: 'Железный Сад',
  year: 2020,
  reason: DiscoverReason(DiscoverReasonKind.haveAlbums, owned: 2, total: 3),
  source: DiscoverSource.musicBrainz,
);
const _single = DiscoverItem(
  id: 'mb:2',
  kind: DiscoverKind.album,
  title: 'Пыль',
  artist: 'Серый Шёлк',
  year: 2025,
  isSingle: true,
  reason: DiscoverReason(DiscoverReasonKind.newRelease),
  source: DiscoverSource.musicBrainz,
);
const _artist = DiscoverItem(
  id: 'lb:1',
  kind: DiscoverKind.artist,
  title: 'Дальние Огни',
  artist: 'Дальние Огни',
  reason: DiscoverReason(DiscoverReasonKind.listenedWith, names: ['Северный Свет']),
  source: DiscoverSource.listenBrainz,
);

DiscoverFeed _feed({bool offline = false}) => DiscoverFeed(
  tracks: [_album, _track],
  albums: const [_missing, _single],
  artists: const [_artist],
  generatedAt: DateTime(2026, 10, 29),
  offline: offline,
);

Future<ProviderContainer> _pump(
  WidgetTester tester,
  FakeDiscoverRepository repo,
  FakeConsent consent, {
  double textScale = 1.0,
  Locale locale = const Locale('ru'),
}) async {
  late ProviderContainer container;
  await pumpApp(
    tester,
    ProviderScope(
      overrides: [
        discoverRepositoryProvider.overrideWithValue(repo),
        discoverConsentStoreProvider.overrideWithValue(consent),
      ],
      child: Consumer(
        builder: (context, ref, _) {
          container = ProviderScope.containerOf(context);
          return const DiscoverScreen();
        },
      ),
    ),
    textScale: textScale,
    locale: locale,
    wrapInScaffold: false,
  );
  await tester.pump();
  await tester.pump();
  return container;
}

void main() {
  group('consent gate', () {
    testWidgets('nothing is requested until the user allows; the text says what is sent', (tester) async {
      final repo = FakeDiscoverRepository(_feed());
      final consent = FakeConsent(false);
      await _pump(tester, repo, consent);
      expect(find.text('Обзор'), findsOneWidget);
      expect(find.byKey(const ValueKey('discover-consent')), findsOneWidget);
      expect(find.textContaining('только имена ваших любимых исполнителей и названия альбомов'), findsOneWidget);
      expect(find.text('МОЖНО СКАЧАТЬ ЛЕГАЛЬНО'), findsNothing);
      expect(find.byTooltip('Обновить'), findsNothing);
      expect(repo.loads, isEmpty);

      await tester.tap(find.byKey(const ValueKey('discover-consent-allow')));
      await tester.pump();
      await tester.pump();
      expect(consent.writes, [true]);
      expect(repo.loads, [false]);
      expect(find.byKey(const ValueKey('discover-consent')), findsNothing);
      expect(find.text('МОЖНО СКАЧАТЬ ЛЕГАЛЬНО'), findsOneWidget);
    });

    testWidgets('revoking returns to the gate and forgets the feed', (tester) async {
      final repo = FakeDiscoverRepository(_feed());
      final consent = FakeConsent(true);
      await _pump(tester, repo, consent);
      expect(find.text('МОЖНО СКАЧАТЬ ЛЕГАЛЬНО'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('discover-revoke')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const ValueKey('discover-revoke')));
      await tester.pump();
      await tester.pump();
      expect(consent.writes, [false]);
      expect(find.byKey(const ValueKey('discover-consent')), findsOneWidget);
      expect(find.text('МОЖНО СКАЧАТЬ ЛЕГАЛЬНО'), findsNothing);
    });

    testWidgets('consent is read before showing anything (spinner)', (tester) async {
      final repo = FakeDiscoverRepository(_feed());
      await pumpApp(
        tester,
        ProviderScope(
          overrides: [
            discoverRepositoryProvider.overrideWithValue(repo),
            discoverConsentStoreProvider.overrideWithValue(_SlowConsent()),
          ],
          child: const DiscoverScreen(),
        ),
        wrapInScaffold: false,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byKey(const ValueKey('discover-consent')), findsNothing);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump();
      expect(find.byKey(const ValueKey('discover-consent')), findsOneWidget);
    });
  });

  group('sections', () {
    testWidgets('three blocks with cards, reasons, sources and licences', (tester) async {
      final repo = FakeDiscoverRepository(_feed());
      await _pump(tester, repo, FakeConsent(true));
      expect(find.text('Что скачать — по вашей библиотеке. Обновлено сегодня.'), findsOneWidget);
      expect(find.text('МОЖНО СКАЧАТЬ ЛЕГАЛЬНО'), findsOneWidget);
      expect(find.text('Береговая линия'), findsOneWidget);
      expect(find.text('Солёный Ветер · альбом · 9 треков'), findsOneWidget);
      expect(find.text('Похоже на Тихий Порт и Серый Шёлк'), findsOneWidget);
      expect(find.text('Jamendo · CC BY-SA'), findsOneWidget);
      expect(find.text('Нетлейбл «Полынь» · трек'), findsOneWidget);
      expect(find.text('Слушают вместе с Северный Свет'), findsWidgets);
      expect(find.text('Internet Archive · CC BY-NC'), findsOneWidget);
      expect(find.byKey(const ValueKey('download-jamendo:a1')), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Исполнитель: Дальние Огни'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('НАЙДИТЕ САМИ'), findsOneWidget);
      expect(find.text('Железный Сад — «Окалина» (2020)'), findsOneWidget);
      expect(find.text('У вас 2 из 3 альбомов'), findsOneWidget);
      expect(find.text('Серый Шёлк — «Пыль» (сингл, 2025)'), findsOneWidget);
      expect(find.text('Новый релиз любимого исполнителя'), findsOneWidget);
      expect(find.text('ИСПОЛНИТЕЛИ'), findsOneWidget);
      expect(find.text('Исполнитель: Дальние Огни'), findsOneWidget);
    });

    testWidgets('English strings', (tester) async {
      await _pump(tester, FakeDiscoverRepository(_feed()), FakeConsent(true), locale: const Locale('en'));
      expect(find.text('Similar to Тихий Порт and Серый Шёлк'), findsOneWidget);
      expect(find.text('LEGAL TO DOWNLOAD'), findsOneWidget);
    });

    testWidgets('loading, error with retry, empty and offline states', (tester) async {
      final repo = FakeDiscoverRepository(_feed())
        ..loadGate = Completer<void>()
        ..loadError = StateError('boom');
      await _pump(tester, repo, FakeConsent(true));
      expect(find.text('Ищем по вашей библиотеке…'), findsOneWidget);
      repo.loadGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(find.text('Не удалось собрать список'), findsOneWidget);

      repo
        ..loadGate = null
        ..loadError = null
        ..feed = const DiscoverFeed(offline: true);
      await tester.tap(find.text('Повторить'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Пока нечего предложить. Послушайте больше музыки — и список появится.'), findsOneWidget);
      expect(find.byKey(const ValueKey('discover-offline')), findsOneWidget);
    });

    testWidgets('offline: the cached feed is shown with a note', (tester) async {
      final repo = FakeDiscoverRepository(_feed(offline: true));
      await _pump(tester, repo, FakeConsent(true));
      expect(find.text('Нет сети — показано из сохранённых данных'), findsOneWidget);
      expect(find.text('Береговая линия'), findsOneWidget);
    });

    testWidgets('refresh asks the repository to refresh', (tester) async {
      final repo = FakeDiscoverRepository(_feed());
      await _pump(tester, repo, FakeConsent(true));
      await tester.tap(findIconButton('Обновить'));
      await tester.pump();
      await tester.pump();
      expect(repo.loads, [false, true]);
    });
  });

  group('download flow', () {
    testWidgets('progress, then done; the card keeps its place', (tester) async {
      final repo = FakeDiscoverRepository(_feed())..downloadGate = Completer<void>();
      final c = await _pump(tester, repo, FakeConsent(true));
      await tester.tap(find.byKey(const ValueKey('download-jamendo:a1')));
      await tester.pump();
      expect(repo.downloads, ['jamendo:a1']);
      expect(find.text('60%'), findsOneWidget);
      expect(find.byKey(const ValueKey('progress-jamendo:a1')), findsOneWidget);
      expect(find.byKey(const ValueKey('download-jamendo:a1')), findsNothing);
      expect(c.read(discoverControllerProvider).downloads['jamendo:a1']?.phase, DownloadPhase.running);

      // a second tap while running is ignored
      await c.read(discoverControllerProvider.notifier).download(_album);
      expect(repo.downloads, hasLength(1));

      repo.downloadGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byKey(const ValueKey('progress-jamendo:a1')), findsNothing);
      expect(c.read(discoverControllerProvider).downloads['jamendo:a1']?.phase, DownloadPhase.done);
    });

    testWidgets('failure shows a message and allows a retry', (tester) async {
      final repo = FakeDiscoverRepository(_feed())..downloadError = const DiscoverException('x');
      await _pump(tester, repo, FakeConsent(true));
      await tester.tap(find.byKey(const ValueKey('download-ia:polyn')));
      await tester.pump();
      await tester.pump();
      expect(find.text('Не удалось скачать'), findsOneWidget);
      repo.downloadError = null;
      await tester.tap(find.byKey(const ValueKey('download-ia:polyn')));
      await tester.pump();
      await tester.pump();
      expect(repo.downloads, ['ia:polyn', 'ia:polyn']);
      expect(find.text('Не удалось скачать'), findsNothing);
    });

    testWidgets('text-only items cannot be downloaded', (tester) async {
      final repo = FakeDiscoverRepository(_feed());
      final c = await _pump(tester, repo, FakeConsent(true));
      await c.read(discoverControllerProvider.notifier).download(_missing);
      expect(repo.downloads, isEmpty);
    });
  });

  group('copy flow', () {
    final copied = <String>[];

    setUp(() {
      copied.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
          return null;
        },
      );
    });
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    testWidgets('«Скопировать название» puts «Скачать: исполнитель — альбом (год)» on the clipboard', (tester) async {
      await _pump(tester, FakeDiscoverRepository(_feed()), FakeConsent(true));
      final copy = find.byKey(const ValueKey('copy-mb:1'));
      await tester.scrollUntilVisible(copy, 300, scrollable: find.byType(Scrollable).first);
      expect(find.bySemanticsLabel('Скопировать название'), findsWidgets);
      await tester.tap(copy);
      await tester.pump();
      expect(copied, ['Скачать: Железный Сад — «Окалина» (2020)']);
      expect(find.text('Скопировано'), findsOneWidget);

      final art = find.byKey(const ValueKey('copy-lb:1'));
      await tester.scrollUntilVisible(art, 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(art);
      await tester.pump();
      expect(copied.last, 'Скачать: Исполнитель: Дальние Огни');
    });
  });

  testWidgets('large font 2.0 lays out without overflow', (tester) async {
    await _pump(tester, FakeDiscoverRepository(_feed(offline: true)), FakeConsent(true), textScale: 2.0);
    final scrollable = find.byType(Scrollable).first;
    for (final f in [find.text('Исполнитель: Дальние Огни'), find.byKey(const ValueKey('discover-revoke'))]) {
      await tester.scrollUntilVisible(f, 300, scrollable: scrollable);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('large font 2.0 on the consent gate', (tester) async {
    await _pump(tester, FakeDiscoverRepository(_feed()), FakeConsent(false), textScale: 2.0);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('discover-consent-allow')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });

  test('SettingsConsentStore reads and writes AppSettings.onlineRecommendations (default off)', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = OxwaldDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = SettingsConsentStore(AppSettings(db));
    expect(await store.read(), isFalse);
    await store.write(true);
    expect(await store.read(), isTrue);
    await store.write(false);
    expect(await store.read(), isFalse);
  });
}

class _SlowConsent implements DiscoverConsentStore {
  @override
  Future<bool> read() => Future<bool>.delayed(const Duration(milliseconds: 10), () => false);

  @override
  Future<void> write(bool value) async {}
}
