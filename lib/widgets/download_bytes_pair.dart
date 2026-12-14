import 'package:material_ui/material_ui.dart';

class DownloadBytesPair extends StatelessWidget {
  const DownloadBytesPair({
    super.key,
    required this.downloadedLabel,
    required this.totalLabel,
    required this.style,
    this.separator = ' / ',
  });

  final String downloadedLabel;
  final String totalLabel;
  final TextStyle style;
  final String separator;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(downloadedLabel, style: style),
        Text(separator, style: style),
        Text(totalLabel, style: style),
      ],
    );
  }
}
