/// The last index from [lo] to [hi] (default the last index) at which
/// [sorted], in ascending order, is at most [x]; `lo - 1` when none is.
///
/// Over a line's cumulative arc lengths this is the segment holding an arc
/// length, and one past it the first vertex beyond it.
int lastIndexAtOrBelow(List<double> sorted, double x, {int lo = 0, int? hi}) {
  var low = lo - 1;
  var high = hi ?? sorted.length - 1;
  while (low < high) {
    final mid = (low + high + 1) >> 1;
    if (sorted[mid] <= x) {
      low = mid;
    } else {
      high = mid - 1;
    }
  }
  return low;
}
