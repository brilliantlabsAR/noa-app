import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/providers/home_settled_provider.dart';

void main() {
  test('not settled until Home says so', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(homeSettledProvider), isFalse);
    container.read(homeSettledProvider.notifier).markSettled();
    expect(container.read(homeSettledProvider), isTrue);
  });

  test('settles by itself when Home never draws', () {
    fakeAsync((async) {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(homeSettledProvider), isFalse);
      async.elapse(
        HomeSettledController.maxWait - const Duration(milliseconds: 1),
      );
      expect(container.read(homeSettledProvider), isFalse);
      async.elapse(const Duration(milliseconds: 2));
      expect(container.read(homeSettledProvider), isTrue);
    });
  });

  test('listeners hear the one change to settled', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final seen = <bool>[];
    container.listen<bool>(homeSettledProvider, (_, next) => seen.add(next));
    final notifier = container.read(homeSettledProvider.notifier);
    notifier.markSettled();
    notifier.markSettled();
    expect(seen, [true]);
  });
}
