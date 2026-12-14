import 'update_service.dart';

/// What to do after the user picked a channel.
enum SwitchAction { stay, switchOnly, wizard }

/// Pure decision for the channel-switch UI.
///
/// The invariant it encodes: a channel whose newest build is older than the
/// installed one ([ChannelMove.rollbackNeeded]) never leads to an install
/// attempt — the UI explains the situation and may offer the manual wizard,
/// because Android would reject the downgrade anyway.
SwitchAction planChannelSwitch(ChannelStatus status) => switch (status.move) {
  ChannelMove.updateAvailable => SwitchAction.switchOnly,
  ChannelMove.alreadyNewest => SwitchAction.switchOnly,
  ChannelMove.rollbackNeeded => SwitchAction.wizard,
};
