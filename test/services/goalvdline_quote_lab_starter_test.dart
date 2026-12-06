import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_quote_lab.dart';
import 'package:smartbet_ai_new/services/goalvdline_quote_lab_starter.dart';

void main(){
  const lab=GoalVdLineQuoteLab();
  test('bundled attributed archive contains actual eligible data, not mock rows',(){
    final rows=lab.parseCsv(File(GoalVdLineQuoteLabStarter.asset).readAsStringSync(),
      bookmaker:GoalVdLineQuoteLabStarter.bookmaker,phase:'prematch');
    expect(rows.length,GoalVdLineQuoteLabStarter.rows);
    expect(rows.map((r)=>r.kickoff.toUtc().toIso8601String().substring(0,10)).toSet().length,
      GoalVdLineQuoteLabStarter.days);
    expect(rows.every((r)=>r.valid&&r.id.startsWith('tipsaudit:')),isTrue);
    final asOf=DateTime.utc(2026,12,6,23);
    final result=lab.estimate(odds:const QuoteLabOdds(2,3.5,4),history:rows,
      bookmaker:GoalVdLineQuoteLabStarter.bookmaker,phase:'prematch',asOf:asOf);
    expect(result.sampleSize,268);
    expect(result.days,49);
    expect(result.frequency![0],closeTo(122/268,1e-10));
    expect(result.frequency![1],closeTo(77/268,1e-10));
    expect(result.frequency![2],closeTo(69/268,1e-10));
    final unusual=lab.estimate(odds:const QuoteLabOdds(1.2,3,4.5),history:rows,
      bookmaker:GoalVdLineQuoteLabStarter.bookmaker,phase:'prematch',asOf:asOf);
    expect(unusual.sampleSize,0);
    expect(unusual.candidate,isNull);
    final report=lab.validate(rows,bookmaker:GoalVdLineQuoteLabStarter.bookmaker,
      phase:'prematch',asOf:asOf);
    expect(report.eligible,524);
    expect(report.evaluated,252);
    expect(report.days,12);
    expect(report.adequate,isFalse);
    expect(report.candidateBrier!,greaterThan(report.baselineBrier!));
  });
}
