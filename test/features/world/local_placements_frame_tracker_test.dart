import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/utils/local_placements_frame_tracker.dart';

void main() {
  group('LocalPlacementsFrameTracker', () {
    test('npc frame + empty frame marks humans stale', () {
      final tracker = LocalPlacementsFrameTracker()..begin('req-1');
      final first = tracker.record('req-1', npcCount: 3, humanCount: 0);
      expect(first.any, isFalse);
      expect(tracker.isComplete, isFalse);

      final second = tracker.record('req-1', npcCount: 0, humanCount: 0);
      expect(second.npcs, isFalse);
      expect(second.humans, isTrue);
      expect(tracker.isComplete, isTrue);
    });

    test('two empty frames mark both categories stale', () {
      final tracker = LocalPlacementsFrameTracker()..begin('req-1');
      tracker.record('req-1', npcCount: 0, humanCount: 0);
      final second = tracker.record('req-1', npcCount: 0, humanCount: 0);
      expect(second.npcs, isTrue);
      expect(second.humans, isTrue);
    });

    test('npc then human frame marks nothing stale', () {
      final tracker = LocalPlacementsFrameTracker()..begin('req-1');
      tracker.record('req-1', npcCount: 0, humanCount: 2);
      final second = tracker.record('req-1', npcCount: 1, humanCount: 0);
      expect(second.any, isFalse);
      expect(tracker.isComplete, isTrue);
    });

    test('ignores frames for another or missing request id', () {
      final tracker = LocalPlacementsFrameTracker()..begin('req-1');
      expect(tracker.record(null, npcCount: 0, humanCount: 0).any, isFalse);
      expect(tracker.record('', npcCount: 0, humanCount: 0).any, isFalse);
      expect(tracker.record('req-9', npcCount: 0, humanCount: 0).any, isFalse);
      expect(tracker.isComplete, isFalse);
    });

    test('finalize after one empty frame reports incomplete, not stale', () {
      // Cold start: HTTP enqueue before WS auth — the NPC frame was lost and
      // only the empty nearby frame arrived. Cached NPCs must survive.
      final tracker = LocalPlacementsFrameTracker()..begin('req-1');
      tracker.record('req-1', npcCount: 0, humanCount: 0);
      expect(tracker.finalize('req-1'), isTrue);
      expect(tracker.isComplete, isTrue);
      expect(tracker.record('req-1', npcCount: 3, humanCount: 0).any, isFalse);
    });

    test('finalize with no frames reports incomplete', () {
      final tracker = LocalPlacementsFrameTracker()..begin('req-1');
      expect(tracker.finalize('req-1'), isTrue);
    });

    test('finalize after a complete reply or for another id is a no-op', () {
      final tracker = LocalPlacementsFrameTracker()..begin('req-1');
      tracker.record('req-1', npcCount: 1, humanCount: 0);
      tracker.record('req-1', npcCount: 0, humanCount: 1);
      expect(tracker.finalize('req-1'), isFalse);
      expect(tracker.finalize('req-9'), isFalse);
    });

    test('third frame after completion is ignored', () {
      final tracker = LocalPlacementsFrameTracker()..begin('req-1');
      tracker.record('req-1', npcCount: 1, humanCount: 0);
      tracker.record('req-1', npcCount: 0, humanCount: 0);
      final third = tracker.record('req-1', npcCount: 0, humanCount: 0);
      expect(third.any, isFalse);
    });

    test('begin resets state for a new request', () {
      final tracker = LocalPlacementsFrameTracker()..begin('req-1');
      tracker.record('req-1', npcCount: 1, humanCount: 0);
      tracker.begin('req-2');
      expect(tracker.record('req-1', npcCount: 0, humanCount: 0).any, isFalse);
      tracker.record('req-2', npcCount: 0, humanCount: 1);
      final done = tracker.record('req-2', npcCount: 0, humanCount: 0);
      expect(done.npcs, isTrue);
      expect(done.humans, isFalse);
    });
  });
}
