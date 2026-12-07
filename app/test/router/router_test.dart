import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/app.dart';
import 'package:oxwald_app/router/app_router.dart';
import 'package:oxwald_app/state/now_playing.dart';
import 'package:oxwald_app/features/player/player_screen.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';
import 'package:oxwald_design/oxwald_design.dart';

import 'package:oxwald_app/features/player/background/mood_providers.dart';

import '../features/player/player_test_utils.dart' show StaticMoodSettings;
import '../helpers.dart';

class _Counter extends StatefulWidget {
  const _Counter(this.name);
  final String name;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int count = 0;
  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(onPressed: () => setState(() => count++), child: Text('${widget.name}:$count')),
  );
}

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  Map<AppTab, WidgetBuilder> tabBuilders = const {},
  Locale locale = const Locale('ru'),
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      // The animated mood background never settles; tests use the static gradient.
      moodBackgroundSettingsProvider.overrideWith(StaticMoodSettings.new),
      appRouterProvider.overrideWith((ref) {
        final r = buildAppRouter(tabBuilders: tabBuilders);
        ref.onDispose(r.dispose);
        return r;
      }),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: OxwaldApp(locale: locale),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('placeholder tabs show their titles; nav switches tabs', (tester) async {
    await _pump(tester);
    // Title + nav label.
    expect(find.text('Музыка'), findsNWidgets(2));
    await tester.tap(find.text('Книги'));
    await tester.pumpAndSettle();
    expect(find.text('Книги'), findsNWidgets(2));
    for (final label in ['Плейлисты', 'Обзор', 'Я']) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      expect(find.text(label), findsNWidgets(2));
    }
  });

  testWidgets('English locale labels', (tester) async {
    await _pump(tester, locale: const Locale('en'));
    expect(find.text('Music'), findsNWidgets(2));
    expect(find.text('Discover'), findsOneWidget);
  });

  testWidgets('expanded navigation changes branches through the shared shell', (tester) async {
    await _pump(
      tester,
      size: const Size(1200, 900),
      tabBuilders: {AppTab.music: (_) => const Text('music-body'), AppTab.books: (_) => const Text('books-body')},
    );
    expect(tester.widget<OxwaldScaffold>(find.byType(OxwaldScaffold)).selectedIndex, AppTab.music.index);
    await tester.tap(find.text('Книги'));
    await tester.pumpAndSettle();
    expect(find.text('books-body'), findsOneWidget);
    expect(tester.widget<OxwaldScaffold>(find.byType(OxwaldScaffold)).selectedIndex, AppTab.books.index);
  });

  testWidgets('switching tabs keeps per-tab state', (tester) async {
    await _pump(
      tester,
      tabBuilders: {AppTab.music: (_) => const _Counter('music'), AppTab.books: (_) => const _Counter('books')},
    );
    await tester.tap(find.text('music:0'));
    await tester.pump();
    await tester.tap(find.text('music:1'));
    await tester.pump();
    expect(find.text('music:2'), findsOneWidget);

    await tester.tap(find.text('Книги'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('books:0'));
    await tester.pump();
    expect(find.text('books:1'), findsOneWidget);

    await tester.tap(find.text('Музыка'));
    await tester.pumpAndSettle();
    expect(find.text('music:2'), findsOneWidget);
    // Re-tapping the active tab keeps it (pops to root, same state).
    await tester.tap(find.text('Музыка'));
    await tester.pumpAndSettle();
    expect(find.text('music:2'), findsOneWidget);
    await tester.tap(find.text('Книги'));
    await tester.pumpAndSettle();
    expect(find.text('books:1'), findsOneWidget);
  });

  testWidgets('mini player appears, toggles, opens and closes the player', (tester) async {
    final container = await _pump(tester);
    expect(find.byType(MiniPlayer), findsNothing);
    container
        .read(nowPlayingProvider.notifier)
        .show(const MiniPlayerViewModel(title: 'Пепел над городом', isPlaying: true));
    await tester.pumpAndSettle();
    expect(find.byType(MiniPlayer), findsOneWidget);
    final shell = tester.widget<OxwaldScaffold>(find.byType(OxwaldScaffold));
    expect(find.descendant(of: find.byWidget(shell.bottomOverlay!), matching: find.byType(MiniPlayer)), findsOneWidget);

    await tester.tap(findIconButton('Пауза'));
    await tester.pump();
    expect(container.read(nowPlayingProvider)!.isPlaying, isFalse);
    await tester.tap(findIconButton('Следующий'));
    await tester.pump();

    await tester.tap(find.text('Пепел над городом'));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    await tester.tap(findIconButton('Свернуть'));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsNothing);

    await tester.drag(find.text('Пепел над городом'), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    await tester.tap(findIconButton('Свернуть'));
    await tester.pumpAndSettle();

    container.read(nowPlayingProvider.notifier).clear();
    await tester.pumpAndSettle();
    expect(find.byType(MiniPlayer), findsNothing);
  });

  testWidgets('player placeholder without track', (tester) async {
    final container = await _pump(tester);
    container.read(appRouterProvider).push(AppRoutes.player);
    await tester.pumpAndSettle();
    expect(find.text('Ничего не играет'), findsOneWidget);
  });

  testWidgets('a directly opened player can collapse to the Music tab', (tester) async {
    final container = await _pump(tester);
    final router = container.read(appRouterProvider);
    router.go(AppRoutes.player);
    await tester.pumpAndSettle();
    expect(router.canPop(), isFalse);

    await tester.tap(findIconButton('Свернуть'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, AppTab.music.path);
    expect(find.byType(PlayerScreen), findsNothing);
  });

  test('now playing notifier ignores toggle without track', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(nowPlayingProvider.notifier).togglePlayPause();
    expect(c.read(nowPlayingProvider), isNull);
  });

  test('default router provider starts on music', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final router = c.read(appRouterProvider);
    expect(router.routeInformationProvider.value.uri.path, AppTab.music.path);
  });
}
