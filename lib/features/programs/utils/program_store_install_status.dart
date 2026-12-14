import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

/// Install/ownership status for a store listing relative to the user's library.
enum ProgramStoreInstallStatus {
  none,
  installing,
  owned,
  downloaded,
  updateAvailable,
}

class ProgramStoreInstallInfo {
  const ProgramStoreInstallInfo({required this.status, this.installedCopy});

  final ProgramStoreInstallStatus status;
  final Program? installedCopy;

  String? get label => switch (status) {
    ProgramStoreInstallStatus.installing => 'Installing…',
    ProgramStoreInstallStatus.owned => 'Owned',
    ProgramStoreInstallStatus.downloaded => 'Downloaded',
    ProgramStoreInstallStatus.updateAvailable => 'Update available',
    ProgramStoreInstallStatus.none => null,
  };

  IconData? get icon => switch (status) {
    ProgramStoreInstallStatus.installing => Icons.downloading,
    ProgramStoreInstallStatus.owned => Icons.verified,
    ProgramStoreInstallStatus.downloaded => Icons.check_circle_outline,
    ProgramStoreInstallStatus.updateAvailable =>
      Icons.system_update_alt_rounded,
    ProgramStoreInstallStatus.none => null,
  };

  Color statusColor(BuildContext context) => switch (status) {
    ProgramStoreInstallStatus.installing => AppColors.iconGrey,
    ProgramStoreInstallStatus.owned => AppColors.iconPink,
    ProgramStoreInstallStatus.downloaded => ProgramTheme.success,
    ProgramStoreInstallStatus.updateAvailable => AppColors.primary,
    ProgramStoreInstallStatus.none => AppColors.iconGrey,
  };
}

ProgramStoreInstallInfo resolveProgramStoreInstallInfo({
  required Program storeProgram,
  required Iterable<Program> libraryPrograms,
  required bool isInstalling,
}) {
  if (isInstalling) {
    return const ProgramStoreInstallInfo(
      status: ProgramStoreInstallStatus.installing,
    );
  }

  final isOwned = libraryPrograms.any(
    (p) => p.id == storeProgram.id && p.published && p.forkedFromId == null,
  );
  if (isOwned) {
    return const ProgramStoreInstallInfo(
      status: ProgramStoreInstallStatus.owned,
    );
  }

  final installedCopy = libraryPrograms
      .where((p) => p.forkedFromId == storeProgram.id)
      .firstOrNull;
  if (installedCopy != null) {
    final installedV = installedCopy.forkedFromVersion ?? installedCopy.version;
    final hasUpdate = storeProgram.version != installedV;
    return ProgramStoreInstallInfo(
      status: hasUpdate
          ? ProgramStoreInstallStatus.updateAvailable
          : ProgramStoreInstallStatus.downloaded,
      installedCopy: installedCopy,
    );
  }

  return const ProgramStoreInstallInfo(status: ProgramStoreInstallStatus.none);
}
