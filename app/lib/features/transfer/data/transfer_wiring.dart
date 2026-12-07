// Platform glue (file picker, share sheet, path_provider): exercised on a device, not in host tests.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_infra/oxwald_infra.dart' show AppSettings;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../domain/providers.dart';
import '../../../domain/transfer.dart';
import '../../settings/settings_ports.dart' show appVersionProvider, scanControllerProvider;
import 'transfer_service.dart';

/// `Download/OxwaldPlayer` of the primary shared storage.
const downloadExportDir = '/storage/emulated/0/Download/OxwaldPlayer';

/// Flushes the latest playback position before taking the archive snapshot.
final beforeTransferExportProvider = Provider<Future<void> Function()?>((ref) => null);

Future<String?> pickOxbakFile() async => (await FilePicker.pickFile())?.path;

Future<void> shareOxbakFile(String path) async {
  await SharePlus.instance.share(ShareParams(files: [XFile(path)], subject: 'OxwaldPlayer'));
}

/// The production [TransferService].
TransferService buildTransferService(Ref ref) {
  final settings = ref.watch(appSettingsProvider);
  return DbTransferService(
    db: settings.db,
    tempDir: getTemporaryDirectory,
    exportDirs: [
      downloadExportDir,
      // Fallback when scoped storage refuses the public folder.
      '${Directory.systemTemp.path}/OxwaldPlayer',
    ],
    scanRoots: () async => [...await settings.get(AppSettings.scanRoots)],
    pickFile: pickOxbakFile,
    share: shareOxbakFile,
    audioRestoreRoot: '${ref.watch(discoverMusicRootProvider)}/OxwaldPlayer/Transferred',
    beforeExport: ref.watch(beforeTransferExportProvider),
    afterAudioRestore: () async {
      try {
        await ref.read(scanControllerProvider).rescan();
      } on Object {
        // No scan wiring (tests): matching proceeds with what is already indexed.
      }
    },
    appVersion: ref.watch(appVersionProvider),
  );
}
