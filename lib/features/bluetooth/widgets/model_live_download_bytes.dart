import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/utils/format_download_bytes.dart';
import 'package:noa/widgets/download_bytes_pair.dart';

class ModelLiveDownloadBytes extends ConsumerWidget {
  const ModelLiveDownloadBytes({
    super.key,
    required this.modelId,
    this.leading = ' · ',
  });

  final ModelId modelId;
  final String leading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(
      modelRegistryProvider.select((registry) {
        final status = registry[modelId];
        return (got: status?.downloadedBytes, total: status?.totalBytes);
      }),
    );
    final got = bytes.got;
    final total = bytes.total;
    if (got == null || total == null || total <= 0) {
      return const SizedBox.shrink();
    }

    final style = AppTypography.statLabel(context).copyWith(
      fontSize: AppTypography.captionSize,
      color: AppColors.primary,
      height: 1.35,
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (leading.isNotEmpty) Text(leading, style: style),
        DownloadBytesPair(
          downloadedLabel: formatDownloadBytes(got),
          totalLabel: formatDownloadBytes(total),
          style: style,
        ),
      ],
    );
  }
}
