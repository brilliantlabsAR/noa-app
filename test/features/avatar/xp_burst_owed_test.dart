import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/state/app_state.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/avatar/providers/xp_burst_provider.dart';

/// Game features on (the default), without the real manager's storage.
class _GameOnState extends AppStateManager {
  @override
  AppState build() => const AppState();
}

class _GameOffState extends AppStateManager {
  @override
  AppState build() => const AppState(gameMode: false);
}

void main() {
  late ProviderContainer c;
  late XpBurstController xp;

  setUp(() {
    c = ProviderContainer(
      overrides: [appStateManagerProvider.overrideWith(_GameOnState.new)],
    );
    xp = c.read(xpBurstProvider.notifier);
  });
  tearDown(() => c.dispose());

  test('game features off: no coin, nothing owed', () {
    final off = ProviderContainer(
      overrides: [appStateManagerProvider.overrideWith(_GameOffState.new)],
    );
    addTearDown(off.dispose);
    final offXp = off.read(xpBurstProvider.notifier);

    offXp.markOwed(XpBurstSource.npc);
    offXp.trigger(source: XpBurstSource.conversation);
    offXp.flushOwed();

    expect(offXp.owed, isNull);
    expect(off.read(xpBurstProvider).isPending, isFalse);
  });

  test('owed burst shows when the close path never raised one', () {
    xp.markOwed(XpBurstSource.npc);
    expect(c.read(xpBurstProvider).isPending, isFalse);

    xp.flushOwed();
    final burst = c.read(xpBurstProvider);
    expect(burst.isPending, isTrue);
    expect(burst.source, XpBurstSource.npc);
    expect(xp.owed, isNull);
  });

  test('normal close path pays the debt: no second burst', () {
    xp.markOwed(XpBurstSource.npc);
    xp.trigger(source: XpBurstSource.npc);
    expect(c.read(xpBurstProvider).token, 1);
    expect(xp.owed, isNull);

    xp.flushOwed();
    expect(c.read(xpBurstProvider).token, 1);
  });

  test('flush with nothing owed does nothing', () {
    xp.flushOwed();
    expect(c.read(xpBurstProvider).isPending, isFalse);
  });

  test('restamp keeps the same burst but makes it fresh', () async {
    xp.trigger(source: XpBurstSource.miniapp);
    final before = c.read(xpBurstProvider);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    xp.restampPending();
    final after = c.read(xpBurstProvider);
    expect(after.token, before.token);
    expect(after.text, before.text);
    expect(after.createdAtMs, greaterThan(before.createdAtMs));
  });

  test('restamp with nothing pending does nothing', () {
    xp.restampPending();
    expect(c.read(xpBurstProvider).isPending, isFalse);
  });
  test('npc burst right after a conversation burst is not swallowed', () {
    xp.trigger(source: XpBurstSource.conversation);
    xp.trigger(source: XpBurstSource.npc);
    final burst = c.read(xpBurstProvider);
    expect(burst.source, XpBurstSource.npc);
    expect(burst.token, 2);
  });

  test('same-kind duplicate inside the cooldown is still skipped', () {
    xp.trigger(source: XpBurstSource.npc);
    xp.trigger(source: XpBurstSource.npc);
    expect(c.read(xpBurstProvider).token, 1);
  });

  test('conversation burst right after an npc burst is still skipped', () {
    xp.trigger(source: XpBurstSource.npc);
    xp.trigger(source: XpBurstSource.conversation);
    expect(c.read(xpBurstProvider).source, XpBurstSource.npc);
  });

  test('a burst after clear never reuses a handled token', () {
    xp.trigger(source: XpBurstSource.conversation);
    final first = c.read(xpBurstProvider).token;
    xp.clear();
    xp.trigger(source: XpBurstSource.npc);
    expect(c.read(xpBurstProvider).token, isNot(first));
    expect(c.read(xpBurstProvider).isPending, isTrue);
  });
}
