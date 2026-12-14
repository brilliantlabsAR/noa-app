/// Serial VLM caption queue helpers.
///
/// The in-flight frame stays at index 0 while `_processing` is true (eviction
/// drops index 1). Completed work must dequeue by object identity so a
/// field-value collision cannot drop the wrong head — or silently leave a
/// finished frame in place to be captioned again.
abstract final class VlmCaptionQueue {
  /// Removes [frame] only when it is the identical head of [queue].
  ///
  /// Returns `true` when the head was dequeued.
  static bool removeCompletedFrame<T>(List<T> queue, T frame) {
    if (queue.isEmpty) {
      return false;
    }
    if (identical(frame, queue.first)) {
      queue.removeAt(0);
      return true;
    }
    return false;
  }
}
