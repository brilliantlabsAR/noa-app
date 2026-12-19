import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('GameModeGate');

/// Shown when the player starts something game-side with game features off.
const gameModeOffMessage = 'Game features are off';

/// True when game features are on (profile `gameMode`), so the caller may
/// start an encounter, a PvP challenge or any other game action. When off,
/// a toast says so and offers to turn them back on, and the caller starts
/// nothing: a game action that ran anyway would count against the player's
/// usage.
///
/// [read] is `ref.read`: a [Ref] or a [WidgetRef] both fit.
bool ensureGameModeForFeature(
  T Function<T>(ProviderListenable<T> provider) read,
) {
  if (read(appStateManagerProvider).gameMode) {
    return true;
  }
  _log.info('Game action skipped: game features off');
  final manager = read(appStateManagerProvider.notifier);
  LocalNotification.showInfo(
    gameModeOffMessage,
    actionLabel: 'Turn on',
    onTap: () {
      unawaited(manager.setGameMode(true));
    },
  );
  return false;
}
