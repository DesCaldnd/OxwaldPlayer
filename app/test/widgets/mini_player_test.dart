import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

import '../helpers.dart';

const _vm = MiniPlayerViewModel(
  title: 'Пепел над городом',
  subtitle: 'Северный Свет · Новое для вас',
  isPlaying: true,
  progress: 0.4,
  nextTitle: 'Высота',
);

void main() {
  testWidgets('renders title/subtitle, 64 high, progress', (tester) async {
    await pumpApp(
      tester,
      const Align(
        alignment: Alignment.bottomCenter,
        child: MiniPlayer(viewModel: _vm),
      ),
    );
    expect(find.text('Пепел над городом'), findsOneWidget);
    expect(find.text('Северный Свет · Новое для вас'), findsOneWidget);
    expect(
      tester.getSize(find.byType(MiniPlayer)).height,
      AppSizes.miniPlayerHeight,
    );
    final bar = tester.widget<FractionallySizedBox>(
      find.byKey(const ValueKey('miniPlayerProgress')),
    );
    expect(bar.widthFactor, 0.4);
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
  });

  testWidgets('callbacks: tap, play/pause, next', (tester) async {
    var taps = 0, plays = 0, nexts = 0;
    await pumpApp(
      tester,
      Align(
        alignment: Alignment.bottomCenter,
        child: MiniPlayer(
          viewModel: _vm,
          onTap: () => taps++,
          onPlayPause: () => plays++,
          onNext: () => nexts++,
        ),
      ),
    );
    await tester.tap(find.text('Пепел над городом'));
    await tester.tap(findIconButton('Пауза'));
    await tester.tap(findIconButton('Следующий: Высота'));
    expect((taps, plays, nexts), (1, 1, 1));
  });

  testWidgets('swipe up expands, swipe down does not', (tester) async {
    var expands = 0;
    await pumpApp(
      tester,
      Align(
        alignment: Alignment.bottomCenter,
        child: MiniPlayer(viewModel: _vm, onExpand: () => expands++),
      ),
    );
    await tester.drag(find.text('Пепел над городом'), const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(expands, 1);
    await tester.drag(find.text('Пепел над городом'), const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(expands, 1);
    await tester.fling(
      find.text('Пепел над городом'),
      const Offset(0, -30),
      1000,
    );
    await tester.pumpAndSettle();
    expect(expands, 2);
  });

  testWidgets('paused state and hidden next track', (tester) async {
    final handle = tester.ensureSemantics();
    const vm = MiniPlayerViewModel(
      title: 'T',
      nextTitle: 'Secret',
      hideNextTrack: true,
      progress: 3,
    );
    await pumpApp(
      tester,
      const Align(
        alignment: Alignment.bottomCenter,
        child: MiniPlayer(viewModel: vm),
      ),
    );
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    expect(findIconButton('Играть'), findsOneWidget);
    expect(findIconButton('Следующий'), findsOneWidget);
    expect(find.textContaining('Secret'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Secret')), findsNothing);
    final bar = tester.widget<FractionallySizedBox>(
      find.byKey(const ValueKey('miniPlayerProgress')),
    );
    expect(bar.widthFactor, 1.0);
    handle.dispose();
  });

  test('view model equality and copyWith', () {
    final copy = _vm.copyWith(isPlaying: false);
    expect(copy.isPlaying, isFalse);
    expect(copy.title, _vm.title);
    expect(copy.copyWith(isPlaying: true), _vm);
    expect(copy.copyWith(isPlaying: true).hashCode, _vm.hashCode);
    expect(_vm.copyWith(progress: 0.9) == _vm, isFalse);
  });
}
