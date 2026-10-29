import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

import '../settings/settings_format.dart' show storageRoot;

/// Storage / notification permissions used by onboarding (bound to [StoragePermissions]).
abstract interface class PermissionsPort {
  Future<StoragePermissionStatus> status();
  Future<StoragePermissionStatus> request({bool notifications = false});
  Future<bool> openManageAllFilesSettings();
  Future<bool> openAppSettings();
}

/// [PermissionsPort] over the platform channel.
class PlatformPermissionsPort implements PermissionsPort {
  PlatformPermissionsPort([StoragePermissions? permissions]) : _p = permissions ?? StoragePermissions();

  final StoragePermissions _p;

  @override
  Future<StoragePermissionStatus> status() => _p.status();

  @override
  Future<StoragePermissionStatus> request({bool notifications = false}) => _p.request(notifications: notifications);

  @override
  Future<bool> openManageAllFilesSettings() => _p.openManageAllFilesSettings();

  @override
  Future<bool> openAppSettings() => _p.openAppSettings();
}

final permissionsPortProvider = Provider<PermissionsPort>((ref) => PlatformPermissionsPort());

/// Set once onboarding is finished or skipped (not part of [AppSettings.all]).
final onboardingDoneSetting = Setting<bool>(
  'app.onboarding_done',
  false,
  (raw) => switch (raw) {
    'true' => true,
    'false' => false,
    _ => null,
  },
  (v) => '$v',
);

/// First launch: onboarding has not been finished yet.
Future<bool> needsOnboarding(AppSettings settings) async => !await settings.get(onboardingDoneSetting);

/// Folders suggested on the folder step.
const List<String> defaultScanFolders = ['$storageRoot/Music', '$storageRoot/Download', '$storageRoot/Telegram'];
