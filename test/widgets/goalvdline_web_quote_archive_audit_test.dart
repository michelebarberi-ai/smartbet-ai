import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_quote_lab.dart';
import 'package:smartbet_ai_new/services/goalvdline_quote_lab_starter.dart';

/// W31A: read-only audit of the already tracked B91 archive.
/// TipsAudit / Pinnacle, CC BY 4.0 as declared by the publisher:
/// https://tipsaudit.com/data . Transformed subset, not the complete feed.
/// No raw rows or individual estimates are printed or copied to the web bundle.
void main(){
  test('W31A B91 starter archive structure and chronological holdout',(){
    const lab=GoalVdLineQuoteLab();
    final csv=File(GoalVdLineQuoteLabStarter.asset).readAsStringSync();
    final rows=lab.parseCsv(csv,bookmaker:GoalVdLineQuoteLabStarter.bookmaker,
      phase:GoalVdLineQuoteLabStarter.phase);
    expect(rows.length,GoalVdLineQuoteLabStarter.rows);
    expect(rows.length,2588);
    expect(rows.map((r)=>r.id).toSet().length,2588);
    expect(rows.map((r)=>r.kickoff.toUtc().toIso8601String().substring(0,10)).toSet().length,69);
    expect(rows.first.kickoff,DateTime.utc(2026,7,3,12));
    expect(rows.last.kickoff,DateTime.utc(2026,11,27,14,20));
    expect(rows.every((r)=>r.valid&&r.quotedAt.isUtc&&r.kickoff.isUtc&&r.knownAt.isUtc),isTrue);
    final asOf=DateTime.utc(2026,12,11);
    final result=lab.validate(rows,bookmaker:GoalVdLineQuoteLabStarter.bookmaker,
      phase:GoalVdLineQuoteLabStarter.phase,asOf:asOf);
    expect(result.eligible,greaterThan(0));
    expect(result.evaluated,inInclusiveRange(0,result.eligible));
    expect(result.days,inInclusiveRange(0,69));
    if(result.evaluated==0){
      expect(result.baselineBrier,isNull);
      expect(result.candidateBrier,isNull);
    }else{
      expect(result.baselineBrier,inInclusiveRange(0.0,2.0));
      expect(result.candidateBrier,inInclusiveRange(0.0,2.0));
    }
    // A passing test is structural evidence, NOT evidence of predictive advantage.
    // Log aggregate metrics only; adequacy remains the original B91 criterion.
    print('W31A archival holdout: evaluated=${result.evaluated}, '
      'eligible=${result.eligible}, days=${result.days}, '
      'baselineBrier=${result.baselineBrier}, candidateBrier=${result.candidateBrier}, '
      'adequate=${result.adequate}');
  });
}
