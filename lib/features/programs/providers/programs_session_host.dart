import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/programs/providers/pending_programs_provider.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'programs_session_host.g.dart';

final _log = Logger('ProgramsSessionHost');

/// Keeps program catalog + pending-request FCM bridge active while signed in.
///
/// Gates on [AppState.isLoggedIn]; child providers assume [ApiClient] auth.
@Riverpod(keepAlive: true)
void programsSessionHost(Ref ref) {
  final isLoggedIn = ref.watch(
    appStateManagerProvider.select((s) => s.isLoggedIn),
  );
  if (!isLoggedIn) {
    return;
  }

  ref.watch(pendingProgramsBridgeProvider);
  ref.watch(programsCatalogLoaderProvider);

  _log.fine('Programs session host active');
}
