import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/month_recap/models/month_recap.dart';
import 'package:noa/features/month_recap/services/month_recap_repository.dart';
import 'package:noa/features/month_recap/utils/month_recap_share_card.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

final _log = Logger('MonthRecap');

/// The newest recap for its row in the Play hub (null before the first; a
/// failed read is no row).
final monthRecapLatestProvider = FutureProvider.autoDispose<MonthRecap?>((
  ref,
) async {
  try {
    return await ref.watch(monthRecapRepositoryProvider).fetchLatest();
  } catch (e) {
    _log.fine('month recap read failed: $e');
    return null;
  }
});

/// How the recap is told in the shared overlay: the story read aloud, the
/// counts under it, and Share for the card.
NpcTalk monthRecapTalk(MonthRecap recap, {VoidCallback? onShare}) {
  return NpcTalk(
    id: 'month_recap:${recap.recapId}',
    speaker: NpcTalkSpeaker(
      name: recap.avatarName ?? 'Noa',
      imageUrl: recap.avatarUrl,
      cacheKey: recap.avatarUrl == null ? null : 'month_recap:${recap.recapId}',
    ),
    header: recap.title,
    message: recap.story,
    points: recap.stats.lines,
    lineFade: true,
    actions: [
      if (onShare != null)
        NpcTalkAction(label: 'Share', primary: true, onTap: onShare),
    ],
    doneLabel: 'Got it',
  );
}

/// Opens "Your month in Noa" from its push or the Play hub row.
class MonthRecapNotifier extends Notifier<void> {
  bool _sharing = false;

  @override
  void build() {}

  /// Push tap: the push carries only ids, so read the newest recap.
  Future<void> openFromTap() async {
    final MonthRecap? recap;
    try {
      recap = await ref.read(monthRecapRepositoryProvider).fetchLatest();
    } catch (e) {
      _log.info('month recap read failed: $e');
      LocalNotification.showError("Couldn't open your month.");
      return;
    }
    if (!ref.mounted) {
      return;
    }
    if (recap == null) {
      LocalNotification.showInfo('Your month in Noa comes on the 1st.');
      return;
    }
    open(recap);
  }

  void open(MonthRecap recap) {
    ref
        .read(npcTalkProvider.notifier)
        .open(monthRecapTalk(recap, onShare: () => unawaited(_share(recap))));
  }

  /// Draws the card and opens the system share sheet with it.
  Future<void> _share(MonthRecap recap) async {
    if (_sharing) {
      return;
    }
    _sharing = true;
    try {
      final bytes = await MonthRecapShareCard.render(recap);
      if (bytes == null) {
        throw StateError('no card bytes');
      }
      final dir = await getTemporaryDirectory();
      final name = 'noa_month_${recap.month ?? recap.recapId}.png';
      final path = '${dir.path}/$name';
      await File(path).writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path, mimeType: 'image/png', name: name)],
          text: recap.title,
          // iPad anchors the share sheet; without one it throws.
          sharePositionOrigin: _screenCentre(),
        ),
      );
    } catch (e) {
      _log.warning('month recap share failed: $e');
      LocalNotification.showError("Couldn't share your month.");
    } finally {
      _sharing = false;
    }
  }
}

/// A small box in the middle of the screen, in logical pixels.
Rect? _screenCentre() {
  final views = WidgetsBinding.instance.platformDispatcher.views;
  if (views.isEmpty) {
    return null;
  }
  final view = views.first;
  final size = view.physicalSize / view.devicePixelRatio;
  if (size.isEmpty) {
    return null;
  }
  return Rect.fromCenter(center: size.center(Offset.zero), width: 1, height: 1);
}

final monthRecapProvider = NotifierProvider<MonthRecapNotifier, void>(
  MonthRecapNotifier.new,
);
