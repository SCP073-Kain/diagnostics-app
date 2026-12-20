import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/services/updater/channel_switch.dart';
import 'package:phone_intake_flutter/services/updater/update_service.dart';

/// The invariant of the channel switch: a rollback-needed channel must never
/// resolve to a plain switch that would attempt an install Android rejects.
void main() {
  ChannelStatus status(ChannelMove move, {String? version, int? code}) =>
      ChannelStatus(
        channel: UpdateChannel.stable,
        move: move,
        candidateVersion: version == null ? null : AppVersion.tryParse(version),
        candidateBuildNumber: code,
      );

  test('an update channel switches right away', () {
    expect(
      planChannelSwitch(status(ChannelMove.updateAvailable, version: '1.1.6')),
      SwitchAction.switchOnly,
    );
  });

  test('an up-to-date channel switches right away', () {
    expect(
      planChannelSwitch(
        status(ChannelMove.alreadyNewest, version: '1.2.0-beta.2'),
      ),
      SwitchAction.switchOnly,
    );
  });

  test('a rollback-needed channel goes through the wizard', () {
    expect(
      planChannelSwitch(
        status(ChannelMove.rollbackNeeded, version: '1.1.5', code: 10),
      ),
      SwitchAction.wizard,
    );
  });
}
