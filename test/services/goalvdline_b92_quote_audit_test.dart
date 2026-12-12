import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_quote_lab.dart';
import 'package:smartbet_ai_new/services/goalvdline_intermarket.dart';
import 'package:smartbet_ai_new/services/goalvdline_intermarket_summary.dart';

final start=DateTime.utc(2024);
const odds=QuoteLabOdds(1.2,3,4.5);
const lab=GoalVdLineQuoteLab();
QuoteLabSample sample(int day,{int outcome=1,DateTime? knownAt,
    DateTime? quotedAt,QuoteLabOdds price=odds}) {
  final k=start.add(Duration(days:day,hours:12));
  return QuoteLabSample(id:'fixture$day',bookmaker:'A',phase:'prematch',
    kickoff:k,quotedAt:quotedAt??k.subtract(const Duration(hours:2)),
    knownAt:knownAt??k.add(const Duration(hours:3)),odds:price,outcome:outcome);
}
void main(){
  test('frozen audit reports paired skill, coverage and full baseline separately',(){
    final rows=[for(var i=0;i<240;i++)sample(i)];
    final report=lab.auditFrozen(rows,bookmaker:'A',phase:'prematch',
      freeze:start.add(const Duration(days:120)),
      asOf:start.add(const Duration(days:241)));
    expect(report.training,120);expect(report.holdout,120);
    expect(report.evaluated,120);expect(report.coverage,1);
    expect(report.adequate,isTrue);expect(report.eligibleForFurtherStudy,isTrue);
    expect(report.candidateBrier!,lessThan(report.baselineBrier!));
    expect(report.candidateLogLoss!,lessThan(report.baselineLogLoss!));
  });
  test('sparse coverage cannot qualify even if paired scores improve',(){
    final rows=[for(var i=0;i<120;i++)sample(i),
      for(var i=120;i<360;i++)sample(i,price:i<130?odds:const QuoteLabOdds(2,3.5,4))];
    final report=lab.auditFrozen(rows,bookmaker:'A',phase:'prematch',
      freeze:start.add(const Duration(days:120)),
      asOf:start.add(const Duration(days:361)));
    expect(report.holdout,240);expect(report.evaluated,10);
    expect(report.coverage,closeTo(10/240,1e-12));
    expect(report.eligibleForFurtherStudy,isFalse);
  });
  test('late conflicting revision is not visible at an earlier estimate',(){
    final rows=[for(var i=0;i<120;i++)sample(i)];
    final cutoff=start.add(const Duration(days:121));
    final r=lab.estimate(odds:odds,history:[...rows,sample(0,outcome:2,
      knownAt:cutoff.add(const Duration(days:1)))],bookmaker:'A',
      phase:'prematch',asOf:cutoff);
    expect(r.sampleSize,120);
  });
  test('duplicate outcome labels invalidate quote group',(){
    expect(IntermarketQuoteGroup(['1','1','2'],[2.5,3,2.7]).valid,isFalse);
  });
  test('cross-source comparison excludes mixed fixtures and ambiguous latest books',(){
    const service=GoalVdLineIntermarketSummary();
    final time=DateTime.utc(2025,1,1);
    IntermarketSourceSummary row(int fixture,int book,double odd,DateTime at){
      final s=IntermarketSnapshot(fixtureId:fixture,bookmakerId:book,
        bookmaker:'Book $book',updatedAt:at,pairs:{
          IntermarketMarket.bothScore:IntermarketPair(odd,2),
        });
      return IntermarketSourceSummary(s,service.analyze(s,consistent:false,
        ranges:const {}),false);
    }
    final a=row(1,1,1.8,time),b=row(1,2,1.9,time),
      conflict=row(1,1,1.7,time),wrong=row(2,2,1.9,time);
    expect(service.compareSources([a,wrong],cross:false),isEmpty);
    expect(service.compareSources([a,b,conflict],cross:false),isEmpty);
    expect(service.compareSources([a,conflict,b],cross:false),isEmpty);
    final fresh=row(1,1,1.8,time.add(const Duration(minutes:1)));
    expect(service.compareSources([a,b,conflict,fresh],cross:false),isNotEmpty);
  });
}
