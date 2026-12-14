// ignore_for_file: depend_on_referenced_packages, discarded_futures

import "package:fake_async/fake_async.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_test/flutter_test.dart";
import "package:noa/providers/agent_speaking_provider.dart";

void main() {
  group("AgentSpeaking defer cloud speaking (VAS lifecycle)", () {
    test("ignores cloud speaking while deferral is active", () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(agentSpeakingProvider.notifier);
      expect(container.read(agentSpeakingProvider), isFalse);

      notifier.beginDeferCloudSpeaking();
      notifier.setState(true);
      expect(container.read(agentSpeakingProvider), isFalse);

      notifier.endDeferCloudSpeaking();
      notifier.setState(true);
      expect(container.read(agentSpeakingProvider), isTrue);
    });

    test("local TTS clears deferral and owns speaking state", () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(agentSpeakingProvider.notifier);
      notifier.beginDeferCloudSpeaking();
      notifier.setLocalTtsState(true);

      expect(container.read(agentSpeakingProvider), isTrue);
      notifier.setState(false);
      expect(container.read(agentSpeakingProvider), isTrue);

      notifier.setLocalTtsState(false);
      expect(container.read(agentSpeakingProvider), isFalse);
    });

    test("reset clears deferral and speaking state", () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(agentSpeakingProvider.notifier);
      notifier.beginDeferCloudSpeaking();
      notifier.setLocalTtsState(true);
      notifier.reset();

      expect(container.read(agentSpeakingProvider), isFalse);
      notifier.setState(true);
      expect(container.read(agentSpeakingProvider), isTrue);
    });
  });

  group("AgentSpeaking Halo PCM latch", () {
    test("listening drain then leftover PCM does not stay speaking", () {
      fakeAsync((async) {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final notifier = container.read(agentSpeakingProvider.notifier);
        notifier.setState(true);
        notifier.onPcmReceived();
        async.flushMicrotasks();
        expect(container.read(agentSpeakingProvider), isTrue);

        notifier.setState(false, tailOnEnd: true);
        expect(container.read(agentSpeakingProvider), isTrue);

        notifier.onPcmReceived();
        async.flushMicrotasks();
        expect(container.read(agentSpeakingProvider), isTrue);

        async.elapse(const Duration(milliseconds: 600));
        expect(container.read(agentSpeakingProvider), isFalse);

        notifier.onPcmReceived();
        async.flushMicrotasks();
        expect(container.read(agentSpeakingProvider), isFalse);
      });
    });

    test("listening without a PCM tail clears speaking immediately", () {
      fakeAsync((async) {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final notifier = container.read(agentSpeakingProvider.notifier);
        notifier.setState(true);
        notifier.setState(false);
        expect(container.read(agentSpeakingProvider), isFalse);

        notifier.onPcmReceived();
        async.flushMicrotasks();
        expect(container.read(agentSpeakingProvider), isFalse);
      });
    });
  });
}
