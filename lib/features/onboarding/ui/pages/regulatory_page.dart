import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/widgets/top_title_bar.dart';

Widget _regulationEntry(BuildContext context, String country, Widget body) {
  return Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(country, style: AppTypography.body(context))),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [body],
          ),
        ),
      ],
    ),
  );
}

class RegulatoryPage extends ConsumerWidget {
  const RegulatoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subHeadingStyle = AppTypography.sectionTitle(
      context,
      fontSize: 14,
    ).copyWith(color: AppColors.textSecondary(context));

    return Scaffold(
      backgroundColor: AppColors.surfaceCardLight,
      appBar: topTitleBar(context, 'REGULATORY'),
      body: Padding(
        padding: const EdgeInsets.only(left: 42, right: 42),
        child: SingleChildScrollView(
          child: Column(
            children: [
              Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Expanded(
                        child: Text(
                          AppTypography.structuralLabel('Country'),
                          style: subHeadingStyle,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          AppTypography.structuralLabel('Label'),
                          style: subHeadingStyle,
                        ),
                      ),
                    ],
                  ),
                  _regulationEntry(
                    context,
                    'United States',
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'FCC ID: 2BFWB-F1',
                            style: AppTypography.body(context),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Image.asset('assets/images/fcc_icon.png'),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'This device complies with Part 15 of the FCC Rules. Operation is subject to the following two conditions: (1) This device may not cause harmful interference, and (2) This device must accept any interference received, including interference that may cause undesired operation.',
                            style: AppTypography.body(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _regulationEntry(
                    context,
                    'Europe / \nUnited Kingdom',
                    Image.asset('assets/images/eu_reg_icons.png'),
                  ),
                  _regulationEntry(
                    context,
                    'Japan',
                    Image.asset('assets/images/telec_icon.png'),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 40, bottom: 40),
                child: Text(
                  'Brilliant Labs Pte Ltd\n68 Circular Road #02-01\n049422 Singapore',
                  style: AppTypography.body(context),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
