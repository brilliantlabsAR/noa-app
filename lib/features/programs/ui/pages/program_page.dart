import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/library/ui/pages/library_page.dart';

/// Dedicated Programs page that mirrors the Library experience.
/// Now that Library/Store tabs are unified under the Apps page,
/// this simply delegates to LibraryPage.
class ProgramPage extends ConsumerWidget {
  final Function(int)? onNavigateToPage;

  const ProgramPage({super.key, this.onNavigateToPage});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LibraryPage(onNavigateToPage: onNavigateToPage);
  }
}
