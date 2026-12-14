import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/noa_env_constants.dart';

void main() {
  // Tests run as the dev flavour (no appFlavor).
  test('URLs come from the flavour file keys', () {
    dotenv.loadFromString(
      envString:
          'API_BASE_URL=https://api.example\n'
          'MINIAPP_SHARE_BASE_URL=https://apps.example/\n',
    );
    expect(NoaEnvConstants.apiBaseUrl, 'https://api.example/');
    expect(NoaEnvConstants.miniappShareBaseUrl, 'https://apps.example');
  });

  test('older DEV_ keys in .env still work until the flavour file exists', () {
    dotenv.loadFromString(
      envString:
          'DEV_API_BASE_URL=https://old-dev.example\n'
          'MINIAPP_SHARE_DEV_BASE_URL=https://old-apps.example\n',
    );
    expect(NoaEnvConstants.apiBaseUrl, 'https://old-dev.example/');
    expect(NoaEnvConstants.miniappShareBaseUrl, 'https://old-apps.example');
  });
}
