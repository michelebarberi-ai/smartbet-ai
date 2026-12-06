import 'dart:convert';
import 'dart:math' as math;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/analysis_result.dart';
import '../models/match_model.dart';
import 'smartbet_analysis_history_store.dart';
import 'smartbet_analysis_market_settlement.dart';

class GoalVdLineExactScoreEstimate {
  final int homeGoals,awayGoals;
  final double probability;
  const GoalVdLineExactScoreEstimate({required this.homeGoals,
    required this.awayGoals,required this.probability});
  String get label=>'$homeGoals-$awayGoals';
}

/// Versioned parametric distribution. The recorded lambdas reconstruct
/// every original score probability without pretending that a finite grid
/// contains all possible scores. No historical outcomes enter this model.
class GoalVdLineExactScoreModel {
  static const version='B85_INDEPENDENT_POISSON_V1';
  final double home,away;
  final String source;
  const GoalVdLineExactScoreModel(this.home,this.away,this.source);
  bool get valid=>home.isFinite && away.isFinite && home>0 && away>0 &&
    home<=12 && away<=12 && const ['xg','fallback'].contains(source);
  factory GoalVdLineExactScoreModel.fromAnalysis(AnalysisResult a){
    final direct=GoalVdLineExactScoreModel(a.expectedHomeGoals,a.expectedAwayGoals,'xg');
    if(direct.valid)return direct;
    var total=2.45;
    final o25=a.over25Probability/100.0,o15=a.over15Probability/100.0;
    if(o25>=.70){total+=.65;}else if(o25>=.58){total+=.35;}else if(o25<=.38){total-=.35;}
    if(o15>=.80){total+=.20;}else if(o15<=.55){total-=.20;}
    total=total.clamp(1.2,4.5).toDouble();
    final divisor=math.max(1.0,a.homeProbability+a.awayProbability.toDouble());
    final decisiveness=(1-a.drawProbability/100.0).clamp(.45,.90).toDouble();
    final share=(.5+(a.homeProbability/divisor-.5)*decisiveness).clamp(.27,.73).toDouble();
    return GoalVdLineExactScoreModel(total*share,total*(1-share),'fallback');
  }
  static double _pmf(double lambda,int n){
    if(n<0)return 0;
    var p=math.exp(-lambda);
    for(var i=1;i<=n;i++){p*=lambda/i;}
    return p;
  }
  double probability(int h,int a)=>valid?_pmf(home,h)*_pmf(away,a):0;
  List<GoalVdLineExactScoreEstimate> topThree(){
    if(!valid)return [];
    final rows=<GoalVdLineExactScoreEstimate>[
      for(var h=0;h<=24;h++)for(var a=0;a<=24;a++)
        GoalVdLineExactScoreEstimate(homeGoals:h,awayGoals:a,probability:probability(h,a))];
    rows.sort((a,b){
      final c=b.probability.compareTo(a.probability);
      if(c!=0)return c;
      final h=a.homeGoals.compareTo(b.homeGoals);
      return h!=0?h:a.awayGoals.compareTo(b.awayGoals);
    });
    return rows.take(3).toList(growable:false);
  }
}

class GoalVdLineExactScoreSnapshot {
  final int fixtureId;
  final String country,league;
  final DateTime kickoff,recordedAt;
  final GoalVdLineExactScoreModel model;
  const GoalVdLineExactScoreSnapshot({required this.fixtureId,required this.country,
    required this.league,required this.kickoff,required this.recordedAt,required this.model});
  bool get valid=>fixtureId>0 && country.trim().isNotEmpty && league.trim().isNotEmpty &&
    recordedAt.isBefore(kickoff) && model.valid;
  Map<String,dynamic> toJson()=>{'version':GoalVdLineExactScoreModel.version,
    'fixture':fixtureId,'country':country,'league':league,
    'kickoff':kickoff.toUtc().toIso8601String(),'at':recordedAt.toUtc().toIso8601String(),
    'h':model.home,'a':model.away,'source':model.source};
  factory GoalVdLineExactScoreSnapshot.fromJson(Map<String,dynamic> j){
    if(j['version']!=GoalVdLineExactScoreModel.version)throw const FormatException('Unknown exact score model');
    return GoalVdLineExactScoreSnapshot(fixtureId:j['fixture'] as int,
      country:j['country'] as String,league:j['league'] as String,
      kickoff:DateTime.parse(j['kickoff'] as String).toUtc(),
      recordedAt:DateTime.parse(j['at'] as String).toUtc(),
      model:GoalVdLineExactScoreModel((j['h'] as num).toDouble(),(j['a'] as num).toDouble(),j['source'] as String));
  }
}
class GoalVdLineExactScoreReport {
  final String country,league,source;
  final int fixtures,topOne,topThree;
  final double expectedTopOne,expectedTopThree,logLoss;
  const GoalVdLineExactScoreReport(this.country,this.league,this.source,
    this.fixtures,this.topOne,this.topThree,this.expectedTopOne,this.expectedTopThree,this.logLoss);
}
class GoalVdLineExactScoreStudy {
  static final instance=GoalVdLineExactScoreStudy();
  static const storageKey='goalvdline_b85_exact_score_v1';
  Future<void> _tail=Future<void>.value();
  List<GoalVdLineExactScoreSnapshot> _decode(SharedPreferences prefs){
    final raw=prefs.getString(storageKey);
    if(raw==null)return [];
    final rows=(jsonDecode(raw) as List).map((j)=>GoalVdLineExactScoreSnapshot.fromJson(
      Map<String,dynamic>.from(j as Map))).toList();
    final seen=<int>{};
    if(rows.any((r)=>!r.valid||!seen.add(r.fixtureId)))throw const FormatException('Invalid exact score archive');
    return rows;
  }
  Future<List<GoalVdLineExactScoreSnapshot>> read() async{
    await _tail;
    return List.unmodifiable(_decode(await SharedPreferences.getInstance()));
  }
  Future<void> capture(MatchModel match,AnalysisResult analysis,{required DateTime recordedAt}){
    final work=_tail.then((_)async{
      final kickoff=DateTime.tryParse(match.date)?.toUtc();
      final status=match.statusShort.trim().toUpperCase();
      if(kickoff==null || (status.isNotEmpty&&status!='NS') || analysis.smartScore<=0)return;
      final row=GoalVdLineExactScoreSnapshot(fixtureId:match.fixtureId,
        country:match.country,league:match.league,kickoff:kickoff,
        recordedAt:recordedAt.toUtc(),model:GoalVdLineExactScoreModel.fromAnalysis(analysis));
      if(!row.valid)return;
      final prefs=await SharedPreferences.getInstance();
      final rows=_decode(prefs);
      if(rows.any((r)=>r.fixtureId==row.fixtureId))return;
      if(rows.length>=10000)throw StateError('Archivio risultati esatti pieno');
      rows.add(row);
      if(!await prefs.setString(storageKey,jsonEncode(rows.map((r)=>r.toJson()).toList()))){
        throw StateError('Archivio risultati esatti non salvato');
      }
    });
    _tail=work.then<void>((_){},onError:(Object _,StackTrace __){});
    return work;
  }
  List<GoalVdLineExactScoreReport> evaluate({required Iterable<GoalVdLineExactScoreSnapshot> snapshots,
    required Iterable<SmartBetAnalysisRecord> outcomes,required DateTime asOf}){
    final index=<int,List<SmartBetAnalysisRecord>>{};
    for(final r in outcomes){
      final h=r.actualHomeGoals,a=r.actualAwayGoals,k=r.outcomeKnownBy;
      if(!r.prospectiveEligible || h==null||a==null||h<0||a<0||k==null||
        !k.isAfter(r.matchDate)||!k.isBefore(asOf)||r.asianSettlement!=null)continue;
      final settled=SmartBetAnalysisMarketSettlement.evaluate(market:r.market,homeGoals:h,awayGoals:a);
      if((settled==SmartBetAnalysisSettlement.correct&&r.status==SmartBetAnalysisStatus.correct)||
        (settled==SmartBetAnalysisSettlement.wrong&&r.status==SmartBetAnalysisStatus.wrong)){
        (index[r.fixtureId]??=[]).add(r);
      }
    }
    final groups=<(String,String,String),List<(GoalVdLineExactScoreSnapshot,int,int)>>{};
    final seen=<int>{};
    for(final s in snapshots){
      if(!s.valid||!seen.add(s.fixtureId))continue;
      final matching=(index[s.fixtureId]??[]).where((r)=>r.matchDate==s.kickoff &&
        r.country.trim()==s.country.trim()&&r.league.trim()==s.league.trim()).toList();
      final scores=matching.map((r)=>(r.actualHomeGoals!,r.actualAwayGoals!)).toSet();
      if(scores.length!=1)continue;
      final score=scores.single;
      (groups[(s.country,s.league,s.model.source)]??=[]).add((s,score.$1,score.$2));
    }
    final reports=<GoalVdLineExactScoreReport>[];
    for(final e in groups.entries){
      var one=0,three=0;
      var p1=0.0,p3=0.0,loss=0.0;
      for(final r in e.value){
        final model=r.$1.model,top=model.topThree();
        bool hit(GoalVdLineExactScoreEstimate p)=>p.homeGoals==r.$2&&p.awayGoals==r.$3;
        if(hit(top.first))one++;
        if(top.any(hit))three++;
        p1+=top.first.probability;
        p3+=top.fold<double>(0,(sum,p)=>sum+p.probability);
        loss-=math.log(math.max(1e-15,model.probability(r.$2,r.$3)));
      }
      final n=e.value.length;
      reports.add(GoalVdLineExactScoreReport(e.key.$1,e.key.$2,e.key.$3,n,one,three,p1/n,p3/n,loss/n));
    }
    return reports..sort((a,b)=>b.fixtures.compareTo(a.fixtures));
  }
}
