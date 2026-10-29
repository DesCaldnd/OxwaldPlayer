import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/analysis/analysis_models.dart';
import 'package:oxwald_app/integration/analysis/analysis_runner.dart' show AnalyzerDiagnostics;
import 'package:oxwald_app/integration/analysis/analysis_scheduler.dart' show analysisNotice;
import 'package:oxwald_app/integration/analysis/background_entry.dart';
import 'package:oxwald_app/integration/analysis/paths.dart';
import 'package:oxwald_app/integration/analysis/production_environment.dart';
import 'package:oxwald_app/integration/analysis/progress_notifier.dart';
import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:workmanager/workmanager.dart';

import 'analysis_fakes.dart';

class FakePathProvider extends PathProviderPlatform with MockPlatformInterfaceMixin {
  FakePathProvider(this.dir);
  final String dir;

  @override
  Future<String?> getApplicationDocumentsPath() async => dir;
}

class RecordingNotifier implements ProgressNotifier {
  final updates = <(int, int)>[];
  var cleared = 0;
  final indeterminates = <String>[];

  @override
  Future<void> indeterminate(String text) async => indeterminates.add(text);

  @override
  Future<void> update(int done, int total) async => updates.add((done, total));

  @override
  Future<void> clear() async => cleared++;
}

class ProgressWorkmanager extends WorkmanagerPlatform {
  final reported = <Map<String, dynamic>>[];

  @override
  Future<void> reportProgress(Map<String, dynamic> progress) async => reported.add(progress);
}

final modelsPresent = File('assets/models/manifest.json').existsSync();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('model version', () {
    test('moodModelVer equals MoodEmbedder.modelVer for the shipped manifest', () async {
      final manifest = await loadModelManifest();
      final embedder = MoodEmbedder(decoder: _NoDecoder(), inference: _NoInference(), manifest: manifest);
      expect(moodModelVer(manifest), embedder.modelVer);
      expect(moodModelVer(manifest), startsWith('mood1-'));
      expect(moodModelVer(manifest, avHead: 'arousal_valence_emomusic'), isNot(moodModelVer(manifest)));
    }, skip: modelsPresent ? false : 'run tool/fetch_models.sh');

    test('every model file of the manifest is bundled as a Flutter asset', () async {
      final manifest = await loadModelManifest();
      for (final m in [...manifest.backbones, ...manifest.heads]) {
        final data = await rootBundle.load('$kModelsAssetDir${m.file}');
        expect(data.lengthInBytes, greaterThan(1000), reason: m.file);
      }
    }, skip: modelsPresent ? false : 'run tool/fetch_models.sh');
  });

  group('ProductionTaskEnvironment', () {
    late Directory dir;
    late PathProviderPlatform originalPaths;
    late RecordingNotifier notifier;
    late ProgressWorkmanager wm;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('oxw_env');
      originalPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = FakePathProvider(dir.path);
      notifier = RecordingNotifier();
      Workmanager(); // installs the platform implementation, then we replace it
      wm = ProgressWorkmanager();
      WorkmanagerPlatform.instance = wm;
    });
    tearDown(() async {
      PathProviderPlatform.instance = originalPaths;
      await dir.delete(recursive: true);
    });

    test('opens <documents>/oxwald.sqlite with WAL and a busy timeout', () async {
      final db = await ProductionTaskEnvironment(notifier: notifier).openDatabase();
      addTearDown(db.close);
      final mode = await db.customSelect('PRAGMA journal_mode').getSingle();
      expect(mode.data.values.single, 'wal');
      final timeout = await db.customSelect('PRAGMA busy_timeout').getSingle();
      expect(timeout.data.values.single, 10000);
      await addTracks(db, 1);
      expect(await db.tracksDao.all(), hasLength(1));
      expect(File('${dir.path}/$kDatabaseFileName').existsSync(), isTrue);
    });

    test('progress goes to WorkManager and, while analysing, to the notification', () async {
      final env = ProductionTaskEnvironment(notifier: notifier);
      await env.reportProgress(const AnalysisRunProgress(done: 3120, total: 4830));
      await env.reportProgress(const AnalysisRunProgress(done: 3121, total: 4830, phase: AnalysisPhase.indexing));
      await env.reportProgress(const AnalysisRunProgress(done: 4830, total: 4830, phase: AnalysisPhase.fittingStyle));
      await env.reportProgress(const AnalysisRunProgress(done: 4830, total: 4830, phase: AnalysisPhase.done));
      expect(wm.reported, hasLength(4));
      expect(wm.reported.first['done'], 3120);
      expect(notifier.updates, [(3120, 4830), (3121, 4830)]);
      await env.finished();
      expect(notifier.cleared, 1);
    });

    test('the notification is indeterminate until the total is known, then determinate', () async {
      final env = ProductionTaskEnvironment(notifier: notifier);
      await env.reportProgress(const AnalysisRunProgress(done: 0, total: 0));
      await env.reportProgress(const AnalysisRunProgress(done: 0, total: 600));
      await env.reportProgress(const AnalysisRunProgress(done: 10, total: 600, phase: AnalysisPhase.fittingStyle));
      expect(notifier.indeterminates, hasLength(2));
      expect(notifier.updates, [(0, 600)]);
    });

    test('a failing WorkManager progress call still updates the notification', () async {
      WorkmanagerPlatform.instance = _FailingProgressWorkmanager();
      final env = ProductionTaskEnvironment(notifier: notifier);
      await expectLater(env.reportProgress(const AnalysisRunProgress(done: 1, total: 5)), throwsStateError);
      expect(notifier.updates, [(1, 5)]);
    });

    test('a failing notification does not fail the progress report', () async {
      final env = ProductionTaskEnvironment(notifier: _ThrowingNotifier());
      await env.reportProgress(const AnalysisRunProgress(done: 1, total: 5));
      expect(wm.reported, hasLength(1));
    });

    test('log and clock', () {
      final env = ProductionTaskEnvironment(notifier: notifier);
      final lines = <String>[];
      final old = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => lines.add(m ?? '');
      addTearDown(() => debugPrint = old);
      env.log('hello');
      expect(lines, ['hello']);
      expect(env.nowMs(), closeTo(DateTime.now().millisecondsSinceEpoch, 2000));
    });

    test('creates the mood analyzer from the bundled manifest', () async {
      final analyzer = await ProductionTaskEnvironment(notifier: notifier).createAnalyzer();
      expect(analyzer.modelVer, startsWith('mood1-'));
      expect((analyzer as AnalyzerDiagnostics).describe(), allOf(contains('EP: no models'), contains('mel:')));
    }, skip: modelsPresent ? false : 'run tool/fetch_models.sh');

    test('the WorkManager entry point registers the task handler without throwing', () async {
      callbackDispatcher();
    });
  });

  group('LocalProgressNotifier', () {
    final calls = <MethodCall>[];
    late TargetPlatform? oldOverride;

    setUp(() {
      calls.clear();
      oldOverride = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        (call) async {
          calls.add(call);
          return call.method == 'initialize' ? true : null;
        },
      );
    });
    tearDown(() {
      debugDefaultTargetPlatformOverride = oldOverride;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        null,
      );
    });

    test('shows «3 120 / 4 830» with a determinate progress bar on the foreground notification id', () async {
      final n = LocalProgressNotifier();
      await n.update(3120, 4830);
      await n.update(3121, 4830);
      expect(calls.where((c) => c.method == 'initialize'), hasLength(1));
      final show = calls.where((c) => c.method == 'show').toList();
      expect(show, hasLength(2));
      final args = Map<String, dynamic>.from(show.first.arguments as Map);
      expect(args['id'], analysisNotice.id);
      expect(args['title'], 'Анализ настроения');
      expect(args['body'], '3 120 / 4 830');
      final platform = Map<String, dynamic>.from(args['platformSpecifics'] as Map);
      expect(platform['showProgress'], isTrue);
      expect(platform['maxProgress'], 4830);
      expect(platform['progress'], 3120);
      expect(platform['ongoing'], isTrue);
    });

    test('indeterminate shows a bar without a value', () async {
      await LocalProgressNotifier().indeterminate('Загрузка моделей…');
      final args = Map<String, dynamic>.from(calls.last.arguments as Map);
      expect(args['body'], 'Загрузка моделей…');
      final platform = Map<String, dynamic>.from(args['platformSpecifics'] as Map);
      expect(platform['indeterminate'], isTrue);
      expect(platform['showProgress'], isTrue);
    });

    test('a failed initialisation is retried by the next update', () async {
      var fail = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        (call) async {
          calls.add(call);
          if (call.method == 'initialize' && fail) throw PlatformException(code: 'x');
          return call.method == 'initialize' ? true : null;
        },
      );
      final n = LocalProgressNotifier();
      await expectLater(n.update(1, 2), throwsA(isA<PlatformException>()));
      fail = false;
      await n.update(1, 2);
      expect(calls.where((c) => c.method == 'initialize'), hasLength(2));
    });

    test('an empty library still gives a valid bar; clear cancels the notification', () async {
      final n = LocalProgressNotifier();
      await n.update(0, 0);
      final platform = Map<String, dynamic>.from(
        Map<String, dynamic>.from(calls.last.arguments as Map)['platformSpecifics'] as Map,
      );
      expect(platform['maxProgress'], 1);
      await n.clear();
      expect(calls.last.method, 'cancel');
    });
  });
}

class _FailingProgressWorkmanager extends WorkmanagerPlatform {
  @override
  Future<void> reportProgress(Map<String, dynamic> progress) async => throw StateError('no worker');
}

class _ThrowingNotifier implements ProgressNotifier {
  @override
  Future<void> update(int done, int total) async => throw StateError('no notification permission');
  @override
  Future<void> indeterminate(String text) async => throw StateError('no notification permission');
  @override
  Future<void> clear() async {}
}

class _NoDecoder implements PcmDecoderPort {
  @override
  Future<DecodedPcm> decode(String path, {required int startMs, required int durationMs}) => throw UnimplementedError();
}

class _NoInference implements InferencePort {
  @override
  Future<void> load(ModelSpec model) async {}
  @override
  Future<Map<String, Tensor>> run(String modelId, Map<String, Tensor> inputs, {List<String>? outputs}) =>
      throw UnimplementedError();
  @override
  Future<void> close() async {}
}
