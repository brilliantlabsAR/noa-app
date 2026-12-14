import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/utils/mini_app_halo_result_pref.dart';

/// "Display on Halo" switch for one mini-app (see [MiniAppHaloResultPref]):
/// shows the app's result on the glasses when it has no display step.
class ProgramHaloResultTile extends StatefulWidget {
  const ProgramHaloResultTile({super.key, required this.programId});

  final String programId;

  @override
  State<ProgramHaloResultTile> createState() => _ProgramHaloResultTileState();
}

class _ProgramHaloResultTileState extends State<ProgramHaloResultTile> {
  late bool _on = MiniAppHaloResultPref.isOn(widget.programId);

  @override
  Widget build(BuildContext context) {
    // Own Material: the sheet's coloured Container would otherwise hide the
    // tile's ink (debug assertion on every rebuild).
    return Material(
      type: MaterialType.transparency,
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          'Display on Halo',
          style: AppTypography.body(context, fontSize: 12),
        ),
        subtitle: Text(
          'Automatically show app results on your glasses.',
          style: AppTypography.body(context, fontSize: 10),
        ),
        value: _on,
        onChanged: (value) {
          setState(() => _on = value);
          MiniAppHaloResultPref.setOn(widget.programId, value);
        },
      ),
    );
  }
}
