import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/app.dart';
import 'package:oxwald_app/state/now_playing.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

import '../helpers.dart';

/// Large-font accessibility: key widgets must not overflow at 1.5×–2.0×.
void main() {
  for (final scale in [1.5, 2.0]) {
    testWidgets('widgets do not overflow at ${scale}x', (tester) async {
      await pumpApp(
        tester,
        textScale: scale,
        size: const Size(360, 1600),
        SingleChildScrollView(
          child: Column(
            children: [
              TabRootHeader(
                title: 'Плейлисты',
                subtitle:
                    'Что скачать — по вашей библиотеке. Обновлено сегодня.',
                actions: [
                  AppIconButton(
                    icon: Icons.add,
                    semanticLabel: 'Новый плейлист',
                    onPressed: () {},
                  ),
                ],
              ),
              SegmentChips(
                labels: const ['Все', 'Папки', 'Исполнители', 'Альбомы'],
                selectedIndex: 0,
                onSelected: (_) {},
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SectionHeader(
                  title: 'Добавлено вами · 2',
                  note: 'учтено в волне',
                  noteAccent: true,
                ),
              ),
              const TrackTile(
                title: 'Очень длинное название трека для проверки',
                subtitle: 'Полночный Экспресс · 3:20 · не играл',
                isPlaying: true,
              ),
              const TrackTile(
                title: 'Выход есть',
                subtitle: 'Полночный Экспресс · 3:20',
                selectionMode: true,
                selected: true,
                compact: true,
              ),
              const TrackTile(
                title: 'Высота',
                subtitle: 'Северный Свет',
                highlighted: true,
                isPlaying: true,
                trailing: TrackTileTrailing.dragHandle,
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SettingGroup(
                  title: 'Воспроизведение',
                  children: [
                    SettingRow(
                      title: 'Когда другое приложение берёт звук',
                      caption: 'Например, запись видео',
                      value: 'Играть, кроме звонков',
                      valueAccent: true,
                      showChevron: true,
                    ),
                    SwitchRow(
                      title: 'Анализировать только на зарядке',
                      caption: 'Следующий трек не виден и в уведомлении',
                      value: true,
                      onChanged: null,
                    ),
                  ],
                ),
              ),
              const Wrap(
                spacing: 8,
                children: [
                  AppPill(label: 'Повтор: все', icon: Icons.repeat),
                  AppBadge(label: 'Новое для вас'),
                ],
              ),
              const MiniPlayer(
                viewModel: MiniPlayerViewModel(
                  title: 'Пепел над городом',
                  subtitle: 'Северный Свет · Новое для вас',
                  isPlaying: true,
                  progress: 0.5,
                ),
              ),
              const AppBottomSheet(
                title: 'Скорость воспроизведения',
                child: Text(
                  'Для музыки — общая скорость. У каждой книги — своя.',
                ),
              ),
              AppBottomNav(
                items: const [
                  AppNavItem(icon: Icons.music_note, label: 'Музыка'),
                  AppNavItem(icon: Icons.menu_book, label: 'Книги'),
                  AppNavItem(icon: Icons.queue_music, label: 'Плейлисты'),
                  AppNavItem(icon: Icons.explore, label: 'Обзор'),
                  AppNavItem(icon: Icons.bar_chart, label: 'Я'),
                ],
                currentIndex: 0,
                onSelected: (_) {},
              ),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      // Rows grow instead of clipping.
      expect(
        tester.getSize(find.byType(TrackTile).first).height,
        greaterThan(60),
      );
    });

    testWidgets('app shell with mini player does not overflow at ${scale}x', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(nowPlayingProvider.notifier)
          .show(
            const MiniPlayerViewModel(
              title: 'Пепел над городом',
              subtitle: 'Северный Свет · Новое для вас',
            ),
          );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 740),
              textScaler: TextScaler.linear(scale),
            ),
            child: const OxwaldApp(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(MiniPlayer), findsOneWidget);
    });
  }
}
