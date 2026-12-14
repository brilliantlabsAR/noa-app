import 'package:noa/providers/quota_provider.dart';

/// Voice input gate: wake word, chat to the assistant, agent photo frames.
/// The daily quota is used up (resets UTC midnight) and this is not a BYOK
/// session, whose assistant model runs on the user's own key.
///
/// Browse / Settings stay allowed. Plan state is the server's business —
/// the app only ever sees and shows the quota.
bool isClientQuotaBlocked({required QuotaState quota}) {
  return quota.shouldBlockClientInputs;
}

/// Gate for features we pay for whatever the voice key: NPC create, story,
/// cloud AI steps in programs. BYOK does not exempt these.
bool isOverDailyQuota({required QuotaState quota}) {
  return quota.isOverDailyLimit;
}
