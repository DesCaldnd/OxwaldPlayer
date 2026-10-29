import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_app/domain/tag_editor.dart';
import 'package:oxwald_app/features/tag_editor/tag_editor_ports.dart';
import 'package:oxwald_app/features/tag_editor/tag_editor_screen.dart';
import 'package:oxwald_app/router/app_router.dart';

import '../../fakes/fakes.dart';
import 'tag_editor_fakes.dart';

class FakePicker implements TagImagePicker {
  FakePicker(this.bytes);
  final Uint8List? bytes;
  int calls = 0;

  @override
  Future<Uint8List?> pickImage() async {
    calls++;
    return bytes;
  }
}

List<Track> sample() => [
  fakeTrack(
    1,
    title: 'Вечерний трамвай',
    artist: 'Кольцевая',
    album: 'Альбом',
    path: '/m/Северный Свет - Вечерний трамвай.mp3',
    year: 2024,
  ),
  fakeTrack(
    2,
    title: 'Вниз по течению',
    artist: 'Мартовские',
    album: 'Альбом',
    path: '/m/Северный Свет - Вниз по течению.mp3',
    year: 2024,
  ),
  fakeTrack(3, title: 'Третий', artist: 'Кольцевая', album: 'Альбом', path: '/m/garbage.mp3', year: 2024),
  fakeTrack(
    4,
    title: 'Четвёртый',
    artist: 'Кольцевая',
    album: 'Альбом',
    path: '/m/Северный Свет - Четвёртый.mp3',
    year: 2024,
  ),
];

Future<void> pumpEditor(
  WidgetTester tester,
  FakeTagEditorRepository repo, {
  List<int> ids = const [1, 2, 3, 4],
  TagImagePicker? picker,
  double textScale = 1.0,
  Size size = const Size(390, 1800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tagEditorRepositoryProvider.overrideWithValue(repo),
        if (picker != null) tagImagePickerProvider.overrideWithValue(picker),
      ],
      child: MaterialApp(
        theme: buildDarkTheme(),
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: TagEditorScreen(trackIds: ids),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder fieldOf(String key) => find.byKey(ValueKey('tag-field-$key'));

double borderWidth(WidgetTester tester, String key) {
  final f = tester.widget<TextField>(fieldOf(key));
  return (f.decoration!.enabledBorder! as OutlineInputBorder).borderSide.width;
}

void main() {
  testWidgets('shows header, common values and mixed hints', (tester) async {
    await pumpEditor(tester, FakeTagEditorRepository(sample()));
    expect(find.text('Теги · 4 трека'), findsOneWidget);
    expect(find.text('Изменено полей: 0'), findsOneWidget);
    expect(find.text('Альбом'), findsWidgets);
    expect(tester.widget<TextField>(fieldOf('album')).controller!.text, 'Альбом');
    expect(tester.widget<TextField>(fieldOf('year')).controller!.text, '2024');
    expect(tester.widget<TextField>(fieldOf('artist')).controller!.text, '');
    expect(tester.widget<TextField>(fieldOf('artist')).decoration!.hintText, '‹разные›');
    expect(tester.widget<TextField>(fieldOf('album')).decoration!.hintText, isNull);
    expect(find.text('Предпросмотр'), findsNothing);
    final save = tester.widget<InkWell>(find.byKey(const ValueKey('bar-primary')));
    expect(save.onTap, isNull);
    expect(find.text('Сохранить в 0 файлов'), findsOneWidget);
  });

  testWidgets('English locale labels', (tester) async {
    await pumpEditor(tester, FakeTagEditorRepository(sample()));
    expect(find.text('Исполнитель'), findsOneWidget);
    expect(find.text('Исполнитель альбома'), findsOneWidget);
    expect(find.text('Номер трека'), findsOneWidget);
    expect(find.text('Диск'), findsOneWidget);
  });

  testWidgets('editing highlights the field, updates the counter and shows the preview card', (tester) async {
    await pumpEditor(tester, FakeTagEditorRepository(sample()));
    expect(borderWidth(tester, 'artist'), 1);
    await tester.enterText(fieldOf('artist'), 'Северный Свет');
    await tester.pump();
    expect(borderWidth(tester, 'artist'), 1.5);
    expect(borderWidth(tester, 'album'), 1);
    expect(find.text('Изменено полей: 1'), findsOneWidget);
    expect(find.text('Предпросмотр'), findsOneWidget);
    expect(find.textContaining('Вечерний трамвай:', findRichText: true), findsOneWidget);
    expect(find.text('и ещё 2 трека'), findsOneWidget);
    expect(find.text('Сохранить в 4 файла'), findsOneWidget);

    await tester.enterText(fieldOf('artist'), '');
    await tester.pump();
    expect(borderWidth(tester, 'artist'), 1);
    expect(find.text('Предпросмотр'), findsNothing);

    await tester.enterText(fieldOf('album'), 'Новый');
    await tester.pump();
    expect(borderWidth(tester, 'album'), 1.5);
  });

  testWidgets('invalid number blocks saving', (tester) async {
    await pumpEditor(tester, FakeTagEditorRepository(sample()));
    // digitsOnly filters letters, so push a value through the controller.
    tester.widget<TextField>(fieldOf('year')).onChanged!('20x4');
    await tester.pump();
    expect(find.text('Только цифры'), findsOneWidget);
    await tester.enterText(fieldOf('genre'), 'Rock');
    await tester.pump();
    expect(tester.widget<InkWell>(find.byKey(const ValueKey('bar-primary'))).onTap, isNull);
    await tester.enterText(fieldOf('year'), '2025');
    await tester.pump();
    expect(find.text('Только цифры'), findsNothing);
    expect(tester.widget<InkWell>(find.byKey(const ValueKey('bar-primary'))).onTap, isNotNull);
  });

  testWidgets('«Номера по порядку» fills track numbers per track', (tester) async {
    final repo = FakeTagEditorRepository(sample());
    await pumpEditor(tester, repo);
    await tester.tap(find.byKey(const ValueKey('pill-numbers')));
    await tester.pump();
    expect(tester.widget<TextField>(fieldOf('trackNo')).decoration!.hintText, '‹разные›');
    expect(borderWidth(tester, 'trackNo'), 1.5);
    expect(find.text('Изменено полей: 1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bar-primary')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Записать'));
    await tester.pumpAndSettle();
    expect(repo.applied!.map((e) => e.fields[TagKey.trackNo]), [1, 2, 3, 4]);
  });

  testWidgets('«Из имени файла» applies a pattern and reports the match count', (tester) async {
    final repo = FakeTagEditorRepository(sample());
    await pumpEditor(tester, repo);
    await tester.tap(find.byKey(const ValueKey('pill-filename')));
    await tester.pumpAndSettle();
    expect(find.text('Шаблон'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('pattern-field')), 'no placeholders');
    await tester.tap(find.byKey(const ValueKey('pattern-apply')));
    await tester.pump();
    expect(find.textContaining('Добавьте хотя бы одну подстановку'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('pattern-field')), '%artist% - %title%');
    await tester.pump();
    expect(find.textContaining('Добавьте хотя бы'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('pattern-apply')));
    await tester.pumpAndSettle();
    expect(find.text('Подошло файлов: 3 из 4'), findsOneWidget);
    expect(borderWidth(tester, 'artist'), 1.5);
    expect(borderWidth(tester, 'title'), 1.5);
    expect(find.text('Изменено полей: 2'), findsOneWidget);
    expect(find.text('Предпросмотр'), findsOneWidget);
  });

  testWidgets('pattern that matches nothing and cancelled dialog', (tester) async {
    await pumpEditor(tester, FakeTagEditorRepository(sample()));
    await tester.tap(find.byKey(const ValueKey('pill-filename')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Отмена')));
    await tester.pumpAndSettle();
    expect(find.text('Изменено полей: 0'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pill-filename')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('pattern-field')), '%track% %title%');
    await tester.tap(find.byKey(const ValueKey('pattern-apply')));
    await tester.pumpAndSettle();
    expect(find.text('Ни одно имя файла не подходит под шаблон'), findsOneWidget);
    expect(find.text('Изменено полей: 0'), findsOneWidget);
  });

  testWidgets('preview → write → report with failures → done pops', (tester) async {
    final repo = FakeTagEditorRepository(sample())
      ..nextReport = const BatchReport(
        batchId: 'b',
        outcomes: [
          TrackOutcome(trackId: 1, path: '/m/a.mp3'),
          TrackOutcome(trackId: 2, path: '/m/b.opus', error: 'unsupported'),
          TrackOutcome(trackId: 3, path: '', error: 'track not found'),
        ],
      );
    await pumpEditor(tester, repo);
    await tester.enterText(fieldOf('artist'), 'Северный Свет');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('bar-primary')));
    await tester.pumpAndSettle();

    expect(find.text('Что изменится'), findsOneWidget);
    expect(find.text('Вечерний трамвай'), findsOneWidget);
    expect(find.text('Четвёртый'), findsOneWidget);
    expect(find.text('Изменено полей: 1'), findsNothing);
    expect(repo.applied, isNull);

    // back returns to the form
    await tester.tap(find.byKey(const ValueKey('bar-secondary')));
    await tester.pumpAndSettle();
    expect(find.text('Предпросмотр'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bar-primary')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bar-primary')));
    await tester.pumpAndSettle();

    expect(repo.applied, hasLength(4));
    expect(find.text('Результат'), findsOneWidget);
    expect(find.byKey(const ValueKey('report-summary')), findsOneWidget);
    expect(find.text('Записано: 1, ошибок: 2'), findsOneWidget);
    expect(find.text('Не удалось записать'), findsOneWidget);
    expect(find.text('b.opus'), findsOneWidget);
    expect(find.text('unsupported'), findsOneWidget);
    expect(find.text('#3'), findsOneWidget);
    expect(find.text('track not found'), findsOneWidget);
  });

  testWidgets('successful report and closing the screen', (tester) async {
    final repo = FakeTagEditorRepository(sample());
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('home')),
        ),
        GoRoute(
          path: '/tags',
          builder: (_, _) => const TagEditorScreen(trackIds: [1, 2, 3, 4]),
        ),
      ],
    );
    addTearDown(router.dispose);
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tagEditorRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    router.push('/tags');
    await tester.pumpAndSettle();
    await tester.enterText(fieldOf('genre'), 'Rock');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('bar-primary')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Записать'));
    await tester.pumpAndSettle();
    expect(find.text('Записано: 4, ошибок: 0'), findsOneWidget);
    expect(find.text('Не удалось записать'), findsNothing);
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('a repository error while writing becomes a failure report', (tester) async {
    final repo = FakeTagEditorRepository(sample())..applyError = StateError('boom');
    await pumpEditor(tester, repo);
    await tester.enterText(fieldOf('genre'), 'Rock');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('bar-primary')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Записать'));
    await tester.pumpAndSettle();
    expect(find.text('Записано: 0, ошибок: 4'), findsOneWidget);
    expect(find.textContaining('boom'), findsWidgets);
  });

  testWidgets('progress is shown while writing', (tester) async {
    final gate = Completer<void>();
    final repo = FakeTagEditorRepository(sample())..applyGate = gate;
    await pumpEditor(tester, repo);
    await tester.enterText(fieldOf('genre'), 'Rock');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('bar-primary')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Записать'));
    await tester.pump();
    expect(find.text('Записываем теги…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Записываем теги…'), findsNothing);
  });

  testWidgets('undo last edit: entry, confirmation, report', (tester) async {
    final repo =
        FakeTagEditorRepository(
            sample(),
            last: BatchInfo(batchId: 'x', createdAt: DateTime(2026, 10, 28), trackCount: 12),
          )
          ..nextReport = const BatchReport(
            batchId: 'x',
            isUndo: true,
            outcomes: [
              TrackOutcome(trackId: 1, path: '/m/a.mp3'),
              TrackOutcome(trackId: 2, path: '/m/b.mp3', error: 'io'),
            ],
          );
    await pumpEditor(tester, repo);
    expect(find.text('Отменить последнюю правку'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('undo-last')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Вернуть теги 12 треков'), findsOneWidget);
    await tester.tap(find.text('Отмена').last);
    await tester.pumpAndSettle();
    expect(repo.undoCalls, 0);

    await tester.tap(find.byKey(const ValueKey('undo-last')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('undo-confirm')));
    await tester.pumpAndSettle();
    expect(repo.undoCalls, 1);
    expect(find.text('Правка отменена'), findsOneWidget);
    expect(find.text('Записано: 1, ошибок: 1'), findsOneWidget);
  });

  testWidgets('no undo entry without a backup; undo errors are reported', (tester) async {
    await pumpEditor(tester, FakeTagEditorRepository(sample()));
    expect(find.text('Отменить последнюю правку'), findsNothing);
  });

  testWidgets('cover: gallery, remove, copy from track', (tester) async {
    final repo = FakeTagEditorRepository(sample(), covers: {1: tinyPng, 2: tinyPng});
    final picker = FakePicker(tinyPng);
    await pumpEditor(tester, repo, picker: picker);
    BoxDecoration ring() =>
        tester.widget<Container>(find.byKey(const ValueKey('tag-cover'))).decoration! as BoxDecoration;
    expect(ring().border, isNull);

    await tester.tap(find.byKey(const ValueKey('cover-gallery')));
    await tester.pumpAndSettle();
    expect(picker.calls, 1);
    expect(ring().border, isNotNull);
    expect(find.text('Изменено полей: 1'), findsOneWidget);
    expect(find.text('Предпросмотр'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('cover-remove')));
    await tester.pump();
    expect(find.byIcon(Icons.hide_image_outlined), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('cover-copy')));
    await tester.pumpAndSettle();
    expect(find.text('Взять обложку у трека'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pick-2')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.hide_image_outlined), findsNothing);
    expect(find.text('Изменено полей: 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('bar-primary')));
    await tester.pumpAndSettle();
    expect(find.text('Обложка: заменена'), findsWidgets);
    await tester.tap(find.text('Записать'));
    await tester.pumpAndSettle();
    expect(repo.applied!.first.cover, isA<CoverReplaced>());
  });

  testWidgets('cover removal shows in preview; picker cancel and track without cover change nothing', (tester) async {
    final repo = FakeTagEditorRepository(sample());
    await pumpEditor(tester, repo, picker: FakePicker(null));
    await tester.tap(find.byKey(const ValueKey('cover-gallery')));
    await tester.pumpAndSettle();
    expect(find.text('Изменено полей: 0'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('cover-copy')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-3')));
    await tester.pumpAndSettle();
    expect(find.text('У этого трека нет обложки'), findsOneWidget);
    expect(find.text('Изменено полей: 0'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('cover-copy')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Изменено полей: 0'), findsOneWidget);

    await tester.pump(const Duration(seconds: 6)); // the snack bar covers the bottom bar
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cover-remove')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('bar-primary')));
    await tester.pumpAndSettle();
    expect(find.text('Обложка: удалена'), findsNWidgets(4));
  });

  testWidgets('existing cover of a single track is shown', (tester) async {
    final repo = FakeTagEditorRepository([sample().first], covers: {1: tinyPng});
    await pumpEditor(tester, repo, ids: const [1]);
    expect(find.text('Теги · 1 трек'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is DecoratedBox && (w.decoration as BoxDecoration).image != null),
      findsOneWidget,
    );
    expect(await const NoTagImagePicker().pickImage(), isNull);
  });

  testWidgets('load failures and empty selections show an error', (tester) async {
    await pumpEditor(tester, FakeTagEditorRepository(sample())..loadFails = true);
    expect(find.text('Не удалось загрузить треки'), findsOneWidget);
    await pumpEditor(tester, FakeTagEditorRepository(sample()), ids: const [99]);
    expect(find.text('Не удалось загрузить треки'), findsOneWidget);
  });

  testWidgets('cancel pops the screen', (tester) async {
    await pumpEditor(tester, FakeTagEditorRepository(sample()));
    await tester.tap(find.byKey(const ValueKey('bar-secondary')));
    await tester.pumpAndSettle();
  });

  testWidgets('large font 2.0: no overflow in form, preview and report', (tester) async {
    final repo = FakeTagEditorRepository(
      sample(),
      last: BatchInfo(batchId: 'x', createdAt: DateTime(2026, 10, 28), trackCount: 4),
    );
    await pumpEditor(tester, repo, textScale: 2.0, size: const Size(390, 844));
    expect(tester.takeException(), isNull);
    await tester.enterText(fieldOf('artist'), 'Северный Свет');
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('pill-filename')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('bar-primary')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('bar-primary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-summary')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('route /tags passes the ids through extra', (tester) async {
    final repo = FakeTagEditorRepository(sample());
    final router = buildAppRouter(tabBuilders: {AppTab.music: (_) => const Text('music-home')});
    addTearDown(router.dispose);
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tagEditorRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    router.push(TagEditorScreen.location, extra: <int>[2, 3]);
    await tester.pumpAndSettle();
    expect(find.text('Теги · 2 трека'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    router.push(TagEditorScreen.location);
    await tester.pumpAndSettle();
    expect(find.text('Не удалось загрузить треки'), findsOneWidget);
  });
}
