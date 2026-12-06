import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_quote_lab.dart';

void main() {
  const lab=GoalVdLineQuoteLab();
  const odds=QuoteLabOdds(1.20,3.00,4.50);
  final start=DateTime.utc(2024);
  QuoteLabSample row(int i,{int outcome=1,String bookmaker='A',String phase='prematch'}) {
    final k=start.add(Duration(days:i));
    return QuoteLabSample(id:'fixture'+i.toString(),bookmaker:bookmaker,phase:phase,
      kickoff:k,quotedAt:k.subtract(const Duration(hours:2)),
      knownAt:k.add(const Duration(hours:3)),odds:odds,outcome:outcome);
  }
  test('normalization and high margin are correctly separated',(){
    expect(odds.margin,closeTo(0.3888888889,1e-8));
    expect(odds.baseline,[closeTo(.6,1e-8),closeTo(.24,1e-8),closeTo(.16,1e-8)]);
    expect(const QuoteLabOdds(1,3,4).valid,isFalse);
  });
  test('historical sample is strictly past, source-specific and deduplicated',(){
    final rows=[for(var i=0;i<120;i++)row(i,outcome:i<54?0:i<110?1:2)];
    final e=lab.estimate(odds:odds,history:[...rows,rows.first,row(500),row(121,bookmaker:'B')],
      bookmaker:'A',phase:'prematch',asOf:start.add(const Duration(days:150)));
    expect(e.sampleSize,120);
    expect(e.mostFrequent,1);
    expect(e.candidate!.reduce((a,b)=>a+b),closeTo(1,1e-9));
    final thin=lab.estimate(odds:odds,history:[...rows.take(99),rows.first],
      bookmaker:'A',phase:'prematch',asOf:start.add(const Duration(days:150)));
    expect(thin.candidate,isNull);
    final conflict=lab.estimate(odds:odds,history:[...rows,row(0,outcome:2)],
      bookmaker:'A',phase:'prematch',asOf:start.add(const Duration(days:150)));
    expect(conflict.sampleSize,119);
  });
  test('fixed temporal holdout compares matched Brier without leakage',(){
    final rows=[for(var i=0;i<600;i++)row(i)];
    final report=lab.validate(rows,bookmaker:'A',phase:'prematch',
      asOf:start.add(const Duration(days:700)));
    expect(report.evaluated,120);
    expect(report.adequate,isTrue);
    expect(report.candidateBrier!,lessThan(report.baselineBrier!));
  });
  test('CSV rejects post-kickoff quote snapshots',(){
    expect(()=>lab.parseCsv(
      'id,kickoff,quoted_at,known_at,1,X,2,result\n'
      'a,2025-01-01T10:00:00Z,2025-01-01T11:00:00Z,2025-01-01T13:00:00Z,1.2,3,4.5,X',
      bookmaker:'A',phase:'prematch'),throwsFormatException);
  });
}
