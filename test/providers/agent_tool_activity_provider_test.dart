import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/providers/agent_tool_activity_provider.dart';

void main() {
  ProviderContainer makeContainer() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    return container;
  }

  AgentToolActivity activity(ProviderContainer c) =>
      c.read(agentToolActivityProvider.notifier);

  String? label(ProviderContainer c) => c.read(agentToolActivityProvider);

  test('reportAwaitingReply shows thinking label', () {
    final c = makeContainer();
    activity(c).reportAwaitingReply();
    expect(label(c), AgentToolActivity.awaitingReplyLabel);
  });

  test('tool_activity overrides thinking; end keeps thinking', () {
    final c = makeContainer();
    activity(c).reportAwaitingReply();
    activity(c).reportFromEvent({'tool': 'search_memory'});
    expect(label(c), 'Checking memory…');

    activity(c).reportFromEvent({'tool': 'search_memory', 'status': 'done'});
    expect(label(c), AgentToolActivity.awaitingReplyLabel);
  });

  test('clear drops thinking and tool labels', () {
    final c = makeContainer();
    activity(c).reportAwaitingReply();
    activity(c).reportFromEvent({'tool': 'web_search'});
    activity(c).clear();
    expect(label(c), isNull);
  });

  test('tool safety timeout falls back to thinking when awaiting', () {
    fakeAsync((async) {
      final c = makeContainer();
      activity(c).reportAwaitingReply();
      activity(c).reportFromEvent({'tool': 'search_memory'});
      expect(label(c), 'Checking memory…');

      async.elapse(const Duration(seconds: 12));
      expect(label(c), AgentToolActivity.awaitingReplyLabel);
    });
  });
}
