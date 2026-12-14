import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/legal_urls.dart';
import 'package:noa/features/login/theme/login_theme.dart';
import 'package:url_launcher/url_launcher.dart';

class LegalCheckbox extends StatelessWidget {
  final bool accepted;
  final ValueChanged<bool> onChanged;

  const LegalCheckbox({
    super.key,
    required this.accepted,
    required this.onChanged,
  });

  static const String _privacyPolicyUrl = LegalUrls.privacyPolicy;
  static const String _termsOfServiceUrl = LegalUrls.termsOfService;

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = Colors.black.withValues(alpha: 0.87);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 20,
          height: 20,
          child: Checkbox(
            value: accepted,
            onChanged: (value) => onChanged(value ?? false),
            activeColor: const Color(0xFF4eaef9),
            checkColor: Colors.black,
            side: BorderSide(
              color: Colors.black.withValues(alpha: 0.54),
              width: 1.5,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: RichText(
            text: TextSpan(
              style: LoginTheme.legalText(context)
                  .copyWith(color: textColor, fontSize: 11, height: 1.4),
              children: [
                const TextSpan(text: 'I agree to the '),
                TextSpan(
                  text: 'Privacy Policy',
                  style: LoginTheme.linkAccent(context),
                  recognizer: TapGestureRecognizer()
                    ..onTap = () => _openUrl(_privacyPolicyUrl),
                ),
                const TextSpan(text: ' and '),
                TextSpan(
                  text: 'Terms of Service',
                  style: LoginTheme.linkAccent(context),
                  recognizer: TapGestureRecognizer()
                    ..onTap = () => _openUrl(_termsOfServiceUrl),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
