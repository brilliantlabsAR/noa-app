import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/app_log.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppLog appLog;

  setUp(() {
    AppLog.install();
    appLog = AppLog();
  });

  test('install is idempotent and leaves root at INFO in debug tests', () {
    AppLog.install();
    AppLog.install();
    expect(kDebugMode, isTrue);
    expect(Logger.root.level, Level.INFO);
  });

  test('caps bluetooth buffer at maxCharsPerBucket', () {
    final bluetooth = Logger('Bluetooth');
    final chunk = 'x' * 2000;
    for (var i = 0; i < 20; i++) {
      bluetooth.info(chunk);
    }
    expect(
      appLog.bluetooth.length,
      lessThanOrEqualTo(AppLog.maxCharsPerBucket),
    );
    expect(appLog.bluetooth, isNotEmpty);
  });

  test('routes MiniApp records into the app bucket', () {
    Logger('MiniApp').info('run start');
    expect(appLog.app, contains('MiniApp'));
    expect(appLog.app, contains('run start'));
  });
}
