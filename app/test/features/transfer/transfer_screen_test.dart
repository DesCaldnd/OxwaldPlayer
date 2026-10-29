// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/domain/transfer.dart';
import 'package:oxwald_app/features/transfer/logic/transfer_controller.dart';
import 'package:oxwald_app/features/transfer/transfer_screen.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'transfer_support.dart';

void main() {
  late FakeTransferService fake;
  ValueChanged<String>? scan;
  var scannerBuilds = 0;

  setUp(() {
    fake = FakeTransferService(
      overviewValue: const TransferOverview(
        events: 18420,
        ratings: 341,
        playlists: 7,
        books: 7,
        analyzedTracks: 4830,
        folders: ['/storage/emulated/0/Music', '/storage/emulated/0/Audiobooks'],
      ),
    );
    scan = null;
    scannerBuilds = 0;
  });

  Future<void> pump(WidgetTester tester, {double scale = 1, Widget? child}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [transferServiceProvider.overrideWithValue(fake)],
        child: MaterialApp(
          theme: buildDarkTheme(),
          locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: c!,
          ),
          home:
              child ??
              TransferScreen(
                scannerBuilder: (context, onCode) {
                  scannerBuilds++;
                  scan = onCode;
                  return const Center(key: ValueKey('scanner'), child: Text('camera'));
                },
              ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await tester.pump();
    await tester.pump();
  }

  group('send tab', () {
    testWidgets('«Что перенести» shows counters and the audio estimate', (tester) async {
      await pump(tester);
      expect(find.text('Перенос на новый телефон'), findsOneWidget);
      expect(find.text('Что перенести'), findsOneWidget);
      expect(find.text('18 420 событий'), findsOneWidget);
      expect(find.text('341'), findsOneWidget);
      expect(find.text('7 книг'), findsOneWidget);
      expect(find.text('4 830 треков'), findsOneWidget);
      expect(find.text('38,2 ГБ · ~25 мин'), findsOneWidget);
      expect(find.text('Передать аудиофайлы'), findsOneWidget);
      expect(find.text('Сохранить файлом (.oxbak)'), findsOneWidget);
      expect(find.textContaining('сопоставятся по пути'), findsOneWidget);
      // folders appear only after the audio box is ticked
      expect(find.text('Music'), findsNothing);
    });

    testWidgets('audio folders: tick, choose, estimate follows the selection', (tester) async {
      await pump(tester);
      await tapText(tester, 'Передать аудиофайлы');
      expect(find.text('Music'), findsOneWidget);
      expect(find.text('Audiobooks'), findsOneWidget);
      await tapText(tester, 'Audiobooks');
      expect(fake.estimates.last.audioFolders, ['/storage/emulated/0/Music']);
      await tapText(tester, 'Audiobooks');
      expect(fake.estimates.last.audioFolders, hasLength(2));
      await tapText(tester, 'Передать аудиофайлы');
      expect(find.text('Music'), findsNothing);
    });

    testWidgets('QR flow: preparing → QR → transferring → done', (tester) async {
      await pump(tester);
      await tapText(tester, 'Передать аудиофайлы');
      await tapText(tester, 'Показать QR-код');
      expect(fake.sends.single.includeAudio, isTrue);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.text('Отсканируйте на новом телефоне'), findsOneWidget);
      expect(find.textContaining('Соединение зашифровано, код одноразовый'), findsOneWidget);
      expect(find.text('Ждём новый телефон…'), findsOneWidget);

      fake.session!.progressController.add(
        const TransferProgress(TransferPhase.transferring, doneBytes: 25, totalBytes: 100),
      );
      await tester.pump();
      expect(find.text('Идёт передача'), findsOneWidget);
      expect(find.text('25%'), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);

      fake.session!.done.complete();
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Данные переданы'), findsOneWidget);
      await tapText(tester, 'Готово');
      expect(find.text('Показать QR-код'), findsOneWidget);
    });

    testWidgets('cancelling the QR stops the server and returns to the options', (tester) async {
      await pump(tester);
      await tapText(tester, 'Показать QR-код');
      final s = fake.session!;
      await tapText(tester, 'Отмена');
      expect(s.cancelled, isTrue);
      expect(find.text('Показать QR-код'), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);
    });

    testWidgets('the options are locked while busy', (tester) async {
      await pump(tester);
      await tapText(tester, 'Показать QR-код');
      await tapText(tester, 'Передать аудиофайлы');
      expect(find.text('Music'), findsNothing);
      await tapText(tester, 'Получить');
      expect(find.byKey(const ValueKey('scanner')), findsNothing);
    });

    testWidgets('server failure is shown with a retry', (tester) async {
      await pump(tester);
      await tapText(tester, 'Показать QR-код');
      fake.session!.done.completeError(const TransferException(TransferErrorKind.timeout, 'Время ожидания истекло'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Время ожидания истекло'), findsOneWidget);
      await tapText(tester, 'Повторить');
      expect(find.text('Показать QR-код'), findsOneWidget);
    });

    testWidgets('startSend errors: known and unknown', (tester) async {
      fake.sendError = const TransferException(TransferErrorKind.network, 'Нет подключения к Wi‑Fi');
      await pump(tester);
      await tapText(tester, 'Показать QR-код');
      expect(find.text('Нет подключения к Wi‑Fi'), findsOneWidget);
      await tapText(tester, 'Повторить');
      fake.sendError = StateError('boom');
      await tapText(tester, 'Показать QR-код');
      expect(find.textContaining('Что-то пошло не так'), findsOneWidget);
    });

    testWidgets('save as file, then share', (tester) async {
      await pump(tester);
      await tapText(tester, 'Сохранить файлом (.oxbak)');
      expect(fake.exports.single.includeAudio, isFalse);
      expect(find.text('Файл сохранён'), findsOneWidget);
      expect(find.text('/tmp/oxwald.oxbak'), findsOneWidget);
      await tapText(tester, 'Поделиться');
      expect(fake.shared, ['/tmp/oxwald.oxbak']);
      await tapText(tester, 'Готово');
      expect(find.text('Сохранить файлом (.oxbak)'), findsOneWidget);
    });

    testWidgets('save error', (tester) async {
      fake.exportError = const TransferException(TransferErrorKind.storage, 'Не удалось сохранить файл');
      await pump(tester);
      await tapText(tester, 'Сохранить файлом (.oxbak)');
      expect(find.text('Не удалось сохранить файл'), findsOneWidget);
    });

    testWidgets('leaving the screen stops a waiting sender', (tester) async {
      await pump(tester);
      await tapText(tester, 'Показать QR-код');
      final s = fake.session!;
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(s.cancelled, isTrue);
    });

    testWidgets('large text and a narrow phone do not overflow', (tester) async {
      await pump(tester, scale: 1.6);
      await tapText(tester, 'Передать аудиофайлы');
      await tapText(tester, 'Показать QR-код');
      expect(tester.takeException(), isNull);
    });
  });

  group('receive tab', () {
    Future<void> toReceive(WidgetTester tester) async {
      await pump(tester);
      await tapText(tester, 'Получить');
    }

    testWidgets('shows the scanner and the file fallback', (tester) async {
      await toReceive(tester);
      expect(find.byKey(const ValueKey('scanner')), findsOneWidget);
      expect(find.text('Наведите камеру на QR-код на старом телефоне'), findsOneWidget);
      expect(find.text('Выбрать файл (.oxbak)'), findsOneWidget);
      await tapText(tester, 'Отправить');
      expect(find.text('Что перенести'), findsOneWidget);
      expect(scannerBuilds, greaterThan(0));
    });

    testWidgets('scan → result with the unmatched list', (tester) async {
      fake.result = const TransferResult(
        matched: 4812,
        total: 4830,
        summary: 'Сопоставлено 4 812 из 4 830, 18 не найдено',
        unmatched: ['Artist — One', 'Two'],
        audioRestored: 3,
      );
      await toReceive(tester);
      scan!('{"v":1}');
      await tester.pump();
      await tester.pump();
      expect(fake.scanned, ['{"v":1}']);
      expect(find.textContaining('Сопоставлено 4 812 из 4 830, 18 не найдено'), findsOneWidget);
      expect(find.text('НЕ НАЙДЕНЫ · 2'), findsOneWidget);
      expect(find.text('Artist — One'), findsOneWidget);
      expect(find.text('Скопировано аудиофайлов: 3'), findsOneWidget);
      await tapText(tester, 'Готово');
      expect(find.byKey(const ValueKey('scanner')), findsOneWidget);
    });

    testWidgets('a long unmatched list is truncated', (tester) async {
      fake.result = TransferResult(
        matched: 0,
        total: 130,
        summary: 'Сопоставлено 0 из 130, 130 не найдено',
        unmatched: [for (var i = 0; i < 130; i++) 'Track $i'],
      );
      await toReceive(tester);
      scan!('x');
      await tester.pump();
      await tester.pump();
      expect(find.text('и ещё 30'), findsOneWidget);
      expect(find.text('Track 99'), findsOneWidget);
      expect(find.text('Track 100'), findsNothing);
    });

    testWidgets('a result with nothing unmatched has no list', (tester) async {
      fake.result = const TransferResult(matched: 2, total: 2, summary: 'Сопоставлено 2 из 2');
      await toReceive(tester);
      scan!('x');
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('НЕ НАЙДЕНЫ'), findsNothing);
    });

    testWidgets('repeated scans while busy are ignored', (tester) async {
      fake.receiveGate = Completer<TransferResult>();
      await toReceive(tester);
      scan!('a');
      await tester.pump();
      expect(find.text('Идёт передача'), findsOneWidget);
      final c = ProviderScope.containerOf(tester.element(find.byType(TransferScreen)));
      await c.read(transferControllerProvider.notifier).onScanned('b');
      expect(fake.scanned, ['a']);
      fake.receiveGate!.complete(fake.result);
      await tester.pump();
      await tester.pump();
    });

    testWidgets('cancel while downloading returns to the scanner', (tester) async {
      fake.receiveGate = Completer<TransferResult>();
      await toReceive(tester);
      scan!('a');
      await tester.pump();
      await tapText(tester, 'Отмена');
      await tester.pump();
      expect(find.byKey(const ValueKey('scanner')), findsOneWidget);
    });

    testWidgets('receive errors', (tester) async {
      fake.receiveError = const TransferException(TransferErrorKind.certificate, 'Сертификат не совпадает');
      await toReceive(tester);
      scan!('a');
      await tester.pump();
      await tester.pump();
      expect(find.text('Сертификат не совпадает'), findsOneWidget);
      await tapText(tester, 'Повторить');
      expect(find.byKey(const ValueKey('scanner')), findsOneWidget);
    });

    testWidgets('pick a file: cancelled picker does nothing, a file is imported', (tester) async {
      await toReceive(tester);
      await tapText(tester, 'Выбрать файл (.oxbak)');
      expect(fake.imported, isEmpty);
      expect(find.byKey(const ValueKey('scanner')), findsOneWidget);
      fake.pickResult = '/sdcard/Download/a.oxbak';
      await tapText(tester, 'Выбрать файл (.oxbak)');
      expect(fake.imported, ['/sdcard/Download/a.oxbak']);
      expect(find.textContaining('Сопоставлено 3 из 4'), findsOneWidget);
    });

    testWidgets('import error', (tester) async {
      fake.pickResult = '/a.oxbak';
      fake.receiveError = const TransferException(TransferErrorKind.corrupt, 'Файл повреждён');
      await toReceive(tester);
      await tapText(tester, 'Выбрать файл (.oxbak)');
      expect(find.text('Файл повреждён'), findsOneWidget);
    });
  });
}
