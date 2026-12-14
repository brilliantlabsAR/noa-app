import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Home tab host — map, avatar, and bubble live in [NavigationShell].
///
/// PageView keep-alive placeholder; Local ↔ Global is map zoom on this tab.
class RetroHomePage extends ConsumerStatefulWidget {
  const RetroHomePage({super.key});

  @override
  ConsumerState<RetroHomePage> createState() => _RetroHomePageState();
}

class _RetroHomePageState extends ConsumerState<RetroHomePage>
    with AutomaticKeepAliveClientMixin {
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return const SizedBox.shrink();
  }

  @override
  bool get wantKeepAlive => true;
}
