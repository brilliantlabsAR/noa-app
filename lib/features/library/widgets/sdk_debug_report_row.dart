import 'dart:io';

import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/noa_env_constants.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qlip_sdk/qlip_sdk.dart';
import 'package:share_plus/share_plus.dart';

final _log = Logger('SdkDebugReportRow');

/// Dev Tools: shares TheStage SDK's own debug report (device, chip, loaded
/// models, recent SDK events and log lines) as a text file, for bug reports
/// to TheStage. The SDK records inputs as shapes only, never text.
class SdkDebugReportRow extends StatefulWidget {
  const SdkDebugReportRow({super.key});

  @override
  State<SdkDebugReportRow> createState() => _SdkDebugReportRowState();
}

class _SdkDebugReportRowState extends State<SdkDebugReportRow> {
  bool _busy = false;

  Future<void> _share() async {
    setState(() {
      _busy = true;
    });
    try {
      final info = await PackageInfo.fromPlatform();
      final report = await QlipSdk.debugReport(
        appHeader:
            'Noa ${info.version} (${info.buildNumber}) '
            '${NoaEnvConstants.flavor} ${Platform.operatingSystem}',
      );
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
        ':',
        '-',
      );
      final file = File('${dir.path}/noa_sdk_report_$stamp.txt');
      await file.writeAsString(report);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
    } catch (e) {
      _log.warning('SDK debug report failed: $e');
      if (mounted) {
        showToast(
          'SDK debug report failed',
          context,
          kind: AppToastKind.warning,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('TheStage SDK debug report', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            'Device, chip, loaded models and recent SDK events, for bug '
            'reports to TheStage. No transcripts or text.',
            style: theme.textTheme.bodySmall,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _busy ? null : _share,
              child: Text(_busy ? 'Building report…' : 'Share SDK report'),
            ),
          ),
        ],
      ),
    );
  }
}
