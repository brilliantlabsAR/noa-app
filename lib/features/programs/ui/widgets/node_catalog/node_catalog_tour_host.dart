import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/programs/ui/widgets/node_catalog/node_catalog_tour_sheet.dart';

/// Invisible host on the MiniApps page: when the page tour reaches
/// [PostTabInviteFlow.miniNodesIntro] (right after the MiniApps coach), shows
/// the building-blocks sheet once; closing it moves the tour on to the swipe
/// back Home.
class NodeCatalogTourHost extends ConsumerStatefulWidget {
  const NodeCatalogTourHost({super.key});

  @override
  ConsumerState<NodeCatalogTourHost> createState() =>
      _NodeCatalogTourHostState();
}

class _NodeCatalogTourHostState extends ConsumerState<NodeCatalogTourHost> {
  static final _log = Logger('NodeCatalogTourHost');

  /// Lets the MiniApps coach card finish closing first.
  static const Duration _settle = Duration(milliseconds: 350);

  bool _open = false;

  void _maybeShow() {
    if (!mounted || _open) {
      return;
    }
    if (ref.read(postTabWalkthroughProvider).flow !=
        PostTabInviteFlow.miniNodesIntro) {
      return;
    }
    _open = true;
    unawaited(_show());
  }

  Future<void> _show() async {
    await Future<void>.delayed(_settle);
    if (!mounted ||
        ref.read(postTabWalkthroughProvider).flow !=
            PostTabInviteFlow.miniNodesIntro) {
      _open = false;
      return;
    }
    // Held across the sheet: the tour must move on even if this page
    // rebuilt underneath it.
    final tour = ref.read(postTabWalkthroughProvider.notifier);
    _log.info('[TOUR] mini_nodes_intro shown');
    await showNodeCatalogTourSheet(context);
    _log.info('[TOUR] mini_nodes_intro closed');
    _open = false;
    tour.beginReturnHomeSwipe();
  }

  @override
  Widget build(BuildContext context) {
    final flow = ref.watch(postTabWalkthroughProvider.select((w) => w.flow));
    if (flow == PostTabInviteFlow.miniNodesIntro) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShow());
    }
    return const SizedBox.shrink();
  }
}
