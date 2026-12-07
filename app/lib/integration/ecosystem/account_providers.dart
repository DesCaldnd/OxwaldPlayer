import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'pass_account.dart';
import 'player_sync.dart';

/// The production bootstrap requires an account. Isolated feature hosts omit it.
final playerAccountProvider = Provider<PlayerAccount?>((ref) => null);

final playerSyncProvider = Provider<PlayerSyncController?>((ref) => null);
