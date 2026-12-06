import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_goal_catalog.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_markets_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_observation_store.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_temporal_validation.dart';

void main(){
  test('learned half shares change joint HTFT but preserve partition and FT marginal',(){
    final names=GoalVdLineExtraGoalCatalog.comboTempi.take(9).toList();
    final a=GoalVdLineExtraGoalCatalog.scenarios(home:1.8,away:1.1,markets:names);
    final b=GoalVdLineExtraGoalCatalog.scenarios(home:1.8,away:1.1,markets:names,
      homeFirstHalfShare:.7,awayFirstHalfShare:.3);
    expect(b.values.fold<double>(0,(sum,p)=>sum+p!),closeTo(100,1e-7));
    expect(b['HTFT 1/1'],greaterThan(a['HTFT 1/1']!));
    for(final end in ['1','X','2']){
      double sum(Map<String,double?> p)=>p.entries.where((e)=>e.key.endsWith('/'+end))
        .fold<double>(0,(s,e)=>s+e.value!);
      expect(sum(a),closeTo(sum(b),1e-7));
    }
  });
  test('only period-dependent markets are eligible for empirical half versions',(){
    expect(GoalVdLineExtraMarketsService.supportsHalfResearch('HTFT X/1'),isTrue);
    expect(GoalVdLineExtraMarketsService.supportsHalfResearch('MULTIGOL 1T 1-3'),isTrue);
    expect(GoalVdLineExtraMarketsService.supportsHalfResearch('MULTIGOL CASA 1-3'),isFalse);
    expect(GoalVdLineExtraMarketsService.supportsHalfResearch('PRIMO GOL FT CASA'),isFalse);
    final k=DateTime.utc(2026,12,8);
    final row=GoalVdLineExtraObservation(fixtureId:9,leagueId:135,league:'Serie A',country:'Italia',
      market:'HTFT X/1',probability:.3,kickoff:k,recordedAt:k.subtract(const Duration(hours:2)),
      version:GoalVdLineExtraObservation.teamHalfVersion);
    expect(row.valid,isTrue);
    expect(GoalVdLineExtraObservation.fromJson(row.toJson())?.version,row.version);
  });
  test('invalid period shares do not generate forecasts',(){
    final p=GoalVdLineExtraGoalCatalog.scenarios(home:1.8,away:1.1,
      markets:['HTFT X/1'],homeFirstHalfShare:double.nan);
    expect(p['HTFT X/1'],isNull);
  });
}
