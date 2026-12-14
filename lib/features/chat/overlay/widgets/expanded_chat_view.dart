import 'package:material_ui/material_ui.dart';

/// Wrapper for expanded chat content with proper padding and layout.
class ExpandedChatView extends StatelessWidget {
  final Widget child;

  const ExpandedChatView({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.only(
          left: 12.0,
          right: 12.0,
          top: 0,
          // List padding clears the talk bar so messages can scroll behind it.
          bottom: 8.0,
        ),
        child: Column(
          children: [
            Expanded(child: child),
            // Input is rendered by NavigationShell as a persistent bottom rail.
          ],
        ),
      ),
    );
  }
}

/// Clips content to start below the header, same as MiniApp page content
/// sitting under [PageLayout.headerHeight]. Messages never cover the NOA logo
/// or header close button; they disappear at the header line.
class HeaderClipper extends CustomClipper<Path> {
  final double headerHeight;

  HeaderClipper({required this.headerHeight});

  @override
  Path getClip(Size size) {
    final path = Path();
    path.moveTo(0, headerHeight);
    path.lineTo(size.width, headerHeight);
    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant HeaderClipper oldClipper) =>
      oldClipper.headerHeight != headerHeight;
}
