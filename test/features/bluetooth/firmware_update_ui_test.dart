import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/bluetooth/widgets/firmware_update_ui.dart';

void main() {
  test('replaces generic In progress with a single uploading status', () {
    expect(
      FirmwareUpdateUi.statusFor('In progress', failed: false),
      FirmwareUpdateUi.uploadingStatus,
    );
    expect(
      FirmwareUpdateUi.displayPhase(null),
      FirmwareUpdateUi.uploadingStatus,
    );
    expect(
      FirmwareUpdateUi.displayPhase('in progress'),
      FirmwareUpdateUi.uploadingStatus,
    );
  });

  test('keeps concrete mcumgr phase text', () {
    expect(
      FirmwareUpdateUi.displayPhase('Uploading firmware…'),
      FirmwareUpdateUi.uploadingStatus,
    );
    expect(
      FirmwareUpdateUi.isCompletePhase('Firmware update complete!'),
      isTrue,
    );
  });
}
