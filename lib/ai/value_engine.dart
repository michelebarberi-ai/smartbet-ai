/// Separate price arithmetic. It must never feed sporting probabilities,
/// confidence, learning, risk or candidate selection.
class PriceDiagnostic {
  final double quotedDecimal, breakEvenProbability, probabilityDifference;
  final double theoreticalNetPerUnit;
  const PriceDiagnostic({required this.quotedDecimal,
    required this.breakEvenProbability, required this.probabilityDifference,
    required this.theoreticalNetPerUnit});
  bool get allowedForLiveSelection => false;
}

class ValueEngine {
  const ValueEngine();

  /// Binary, no-push events only; arithmetic conditional on the supplied
  /// probability being accurate. Not a measured return or recommendation.
  PriceDiagnostic? compare({
    required double sportingProbability, required double decimalOdd,
  }) {
    if (!sportingProbability.isFinite || sportingProbability < 0 ||
        sportingProbability > 1 || !decimalOdd.isFinite || decimalOdd <= 1) {
      return null;
    }
    final threshold = 1 / decimalOdd;
    return PriceDiagnostic(quotedDecimal: decimalOdd,
      breakEvenProbability: threshold,
      probabilityDifference: sportingProbability - threshold,
      theoreticalNetPerUnit: sportingProbability * decimalOdd - 1);
  }
}
