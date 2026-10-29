import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'settings_dao.g.dart';

/// Simple string key/value store with typed helpers.
@DriftAccessor(tables: [Settings])
class SettingsDao extends DatabaseAccessor<OxwaldDatabase>
    with _$SettingsDaoMixin {
  SettingsDao(super.attachedDatabase);

  Future<String?> getString(String key) async => (await (select(
    settings,
  )..where((s) => s.key.equals(key))).getSingleOrNull())?.value;

  Stream<String?> watchString(String key) => (select(
    settings,
  )..where((s) => s.key.equals(key))).watchSingleOrNull().map((r) => r?.value);

  Future<void> setString(String key, String value) => into(
    settings,
  ).insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: value));

  Future<void> remove(String key) =>
      (delete(settings)..where((s) => s.key.equals(key))).go();

  /// All settings (for export/debug).
  Future<Map<String, String>> all() async => {
    for (final r in await select(settings).get()) r.key: r.value,
  };

  /// Returns [fallback] when missing or not `true`/`false`.
  Future<bool?> getBool(String key, {bool? fallback}) async =>
      switch (await getString(key)) {
        'true' => true,
        'false' => false,
        _ => fallback,
      };

  Future<void> setBool(String key, bool value) => setString(key, '$value');

  Future<int?> getInt(String key, {int? fallback}) async =>
      int.tryParse(await getString(key) ?? '') ?? fallback;

  Future<void> setInt(String key, int value) => setString(key, '$value');

  Future<double?> getDouble(String key, {double? fallback}) async =>
      double.tryParse(await getString(key) ?? '') ?? fallback;

  Future<void> setDouble(String key, double value) => setString(key, '$value');
}
