import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_four_engine_study.dart';
import 'package:smartbet_ai_new/services/goalvdline_engine_candidate_calibration.dart';

void main(){
  final start=DateTime.utc(2024);
  GoalVdLineFourEngineObservation row(int i,{bool hit=true,DateTime? known}){
    final k=start.add(Duration(days:i));
    return GoalVdLineFourEngineObservation(GoalVdLineFourEngineSnapshot(
      fixtureId:i+1,country:'Italia',league:'Serie A',market:'1X',
      kickoff:k,recordedAt:k.subtract(const Duration(hours:2)),
      probabilities:const [.6,.7,.8,.75],simulatorSource:'smartBet'),
      hit,known??k.add(const Duration(hours:3)));
  }
  const service=GoalVdLineEngineCandidateCalibration();
  final asOf=start.add(const Duration(days:400));
  test('paired temporal test learns bounded per-engine correction',(){
    final rows=[for(var i=0;i<200;i++)row(i)];
    final report=service.evaluate(rows,asOf:asOf).single;
    expect(report.training,140);
    expect(report.validation,60);
    expect(report.enough,isTrue);
    expect(report.adjustments!.every((p)=>p>0 && p<=.08),isTrue);
    for(var i=0;i<4;i++)expect(report.candidateBrier![i],lessThan(report.baselineBrier![i]));
  });
  test('future-known outcomes and duplicate fixtures do not qualify',(){
    final rows=[for(var i=0;i<200;i++)row(i,known:asOf.add(const Duration(days:1)))];
    expect(service.evaluate(rows,asOf:asOf),isEmpty);
    final thin=[for(var i=0;i<40;i++)row(i)];
    expect(service.evaluate([...thin,...thin,...thin],asOf:asOf).single.enough,isFalse);
  });
  test('heldout outcomes cannot change training correction',(){
    final a=[for(var i=0;i<200;i++)row(i)];
    final b=[for(var i=0;i<200;i++)row(i,hit:i<140)];
    final aa=service.evaluate(a,asOf:asOf).single;
    final bb=service.evaluate(b,asOf:asOf).single;
    expect(aa.adjustments,bb.adjustments);
    expect(bb.candidateBrier![0],greaterThan(bb.baselineBrier![0]));
  });
}
