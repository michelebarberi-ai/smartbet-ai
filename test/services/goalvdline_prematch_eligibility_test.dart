import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_prematch_eligibility.dart';

void main() {
  test('B85 only future pre-match fixtures are eligible', () {
    final now = DateTime.parse('2026-12-06T17:39:00+01:00');
    bool eligible(String status, String time) =>
        GoalVdLinePrematchEligibility.allowsStatus(status, time, now: now);
    expect(eligible('NS', '2026-12-06T20:00:00+01:00'), isTrue);
    expect(eligible('', '2026-12-06T20:00:00+01:00'), isTrue);
    expect(eligible('NS', '2026-12-06T09:30:00+01:00'), isFalse);
    expect(eligible('NS', '2026-12-06T17:39:00+01:00'), isFalse);
    expect(eligible('NS', 'invalid'), isFalse);
    for (final status in ['FT', '1H', 'HT', '2H', 'LIVE', 'AET', 'PEN', 'PST', 'CANC', 'ABD', 'TBD']) {
      expect(eligible(status, '2026-12-06T20:00:00+01:00'), isFalse,
          reason: status);
    }
    expect(eligible('NS', '2026-12-06T16:40:00Z'), isTrue);
  });
}
