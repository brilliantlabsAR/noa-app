import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/providers/router_provider.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/features/home/widgets/home_notification_stack.dart';

/// Navigates to the home/avatar tab before genesis hatch UI (overlay is home-centric).
Future<void> navigateToHomeForGenesisEntry(Ref ref) async {
  ref.read(goRouterProvider).go(RouteConstants.avatar);
  ref.read(notificationStackExpandedProvider.notifier).collapse();
}
