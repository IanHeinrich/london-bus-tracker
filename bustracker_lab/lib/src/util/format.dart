/// [x] without a trailing `.0` when it is whole, such as `50` or `0.02`.
String compactNumber(double x) =>
    x == x.roundToDouble() ? x.toStringAsFixed(0) : x.toString();
