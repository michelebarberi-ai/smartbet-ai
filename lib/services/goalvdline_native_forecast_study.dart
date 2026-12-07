import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/match_model.dart';
import 'smartbet_analysis_history_store.dart';
import 'smartbet_analysis_market_settlement.dart';
import 'smartbet_market_probability_service.dart';

/// Separate research archive: never write native probabilities into official
/// selections or the central outbox. First observation wins per engine and market.
class GoalVdLineNativeForecast {
  static const schema = 'B85_NATIVE_FT_V1';
  final SmartBetAnalysisEngine engine;
  final int fixtureId;
  final String country, league, market, provenance;
  final DateTime kickoff, recordedAt;
  final double probability;
  const GoalVdLineNativeForecast({required this.engine,required this.fixtureId,
    required this.country,required this.league,required this.market,
    required this.provenance,required this.kickoff,required this.recordedAt,
    required this.probability});
  String get key => '${engine.name}|$fixtureId|$market';
  bool get valid => fixtureId>0 && country.trim().isNotEmpty &&
    league.trim().isNotEmpty && provenance.trim().isNotEmpty &&
    recordedAt.isBefore(kickoff) && probability.isFinite &&
    probability>=0 && probability<=1 &&
    (const {'1','X','2','1X','X2','12','GOAL','NO GOAL',
      'OVER 1.5','UNDER 1.5','OVER 2.5','UNDER 2.5'}.contains(market) ||
      (provenance.startsWith('B86_EXT_') &&
       SmartBetMarketProbabilityService.extendedMarkets.contains(market) &&
       SmartBetAnalysisMarketSettlement.evaluate(market:market,homeGoals:0,awayGoals:0)
         != SmartBetAnalysisSettlement.unsupported));
  Map<String,dynamic> toJson()=>{'schema':schema,'engine':engine.name,
    'fixture':fixtureId,'country':country,'league':league,'market':market,
    'provenance':provenance,'kickoff':kickoff.toUtc().toIso8601String(),
    'recordedAt':recordedAt.toUtc().toIso8601String(),'p':probability};
  factory GoalVdLineNativeForecast.fromJson(Map<String,dynamic> j){
    if(j['schema']!=schema) throw const FormatException('Unknown research schema');
    return GoalVdLineNativeForecast(
      engine:SmartBetAnalysisEngine.values.byName(j['engine'] as String),
      fixtureId:j['fixture'] as int,country:j['country'] as String,
      league:j['league'] as String,market:j['market'] as String,
      provenance:j['provenance'] as String,
      kickoff:DateTime.parse(j['kickoff'] as String).toUtc(),
      recordedAt:DateTime.parse(j['recordedAt'] as String).toUtc(),
      probability:(j['p'] as num).toDouble());
  }
}

class GoalVdLineNativeSegment {
  final SmartBetAnalysisEngine engine;
  final String country,league,market,provenance;
  final int settled,training,validation,trainingDays,validationDays;
  final double mean,frequency,brier;
  final double? correction,baselineTestBrier,candidateTestBrier;
  const GoalVdLineNativeSegment({required this.engine,required this.country,
    required this.league,required this.market,required this.provenance,
    required this.settled,required this.training,required this.validation,
    required this.trainingDays,required this.validationDays,required this.mean,
    required this.frequency,required this.brier,this.correction,
    this.baselineTestBrier,this.candidateTestBrier});
}

class GoalVdLineNativeForecastStudy {
  GoalVdLineNativeForecastStudy();
  static final instance=GoalVdLineNativeForecastStudy();
  static const storageKey='goalvdline_b85_native_forecasts_v1';
  static const maxRows=60000;
  Future<void> _tail=Future<void>.value();
  List<GoalVdLineNativeForecast> _decode(SharedPreferences prefs){
    final raw=prefs.getString(storageKey);
    if(raw==null)return [];
    final seen=<String>{};
    final rows=(jsonDecode(raw) as List).map((j)=>
      GoalVdLineNativeForecast.fromJson(Map<String,dynamic>.from(j as Map))).toList();
    if(rows.length>maxRows || rows.any((r)=>!r.valid || !seen.add(r.key))){
      throw const FormatException('Archivio nativo non valido');
    }
    return rows;
  }
  Future<List<GoalVdLineNativeForecast>> read() async {
    await _tail;
    return List.unmodifiable(_decode(await SharedPreferences.getInstance()));
  }
  Future<void> capture({required MatchModel match,required DateTime recordedAt,
    required Map<SmartBetAnalysisEngine,Map<String,double>> distributions,
    required Map<SmartBetAnalysisEngine,String> provenance}) {
    final work=_tail.then((_)async{
      final kickoff=DateTime.tryParse(match.date)?.toUtc();
      if(kickoff==null || !recordedAt.isBefore(kickoff))return;
      final status=match.statusShort.trim().toUpperCase();
      if(status.isNotEmpty && status!='NS')return;
      final prefs=await SharedPreferences.getInstance();
      final rows={for(final r in _decode(prefs))r.key:r};
      final before=rows.length;
      for(final engine in distributions.entries){
        for(final e in engine.value.entries){
          final r=GoalVdLineNativeForecast(engine:engine.key,
            fixtureId:match.fixtureId,country:match.country,league:match.league,
            market:normalizeAnalysisMarket(e.key),provenance:provenance[engine.key]??'',
            kickoff:kickoff,recordedAt:recordedAt.toUtc(),probability:e.value);
          if(r.valid)rows.putIfAbsent(r.key,()=>r);
        }
      }
      if(rows.length>maxRows)throw StateError('Archivio nativo pieno');
      if(rows.length!=before && !await prefs.setString(storageKey,
        jsonEncode(rows.values.map((r)=>r.toJson()).toList()))){
        throw StateError('Archivio nativo non salvato');
      }
    });
    _tail=work.then<void>((_){},onError:(Object _,StackTrace __){});
    return work;
  }

  /// Verified full-time scores only, known before the assessment. Distinct
  /// provenance for the simulator and Meta prevents pooling different inputs.
  List<GoalVdLineNativeSegment> evaluate({
    required Iterable<GoalVdLineNativeForecast> forecasts,
    required Iterable<SmartBetAnalysisRecord> outcomes,required DateTime asOf}){
    final scores=<int,SmartBetAnalysisRecord>{};
    final conflicts=<int>{};
    for(final r in outcomes){
      final h=r.actualHomeGoals,a=r.actualAwayGoals,k=r.outcomeKnownBy;
      if(!r.prospectiveEligible || h==null || a==null || h<0 || a<0 ||
        k==null || !k.isAfter(r.matchDate) || !k.isBefore(asOf) ||
        !r.firstSeenAt.isBefore(r.matchDate) || r.asianSettlement!=null)continue;
      final s=SmartBetAnalysisMarketSettlement.evaluate(market:r.market,homeGoals:h,awayGoals:a);
      if(!((s==SmartBetAnalysisSettlement.correct && r.status==SmartBetAnalysisStatus.correct) ||
        (s==SmartBetAnalysisSettlement.wrong && r.status==SmartBetAnalysisStatus.wrong)))continue;
      final old=scores[r.fixtureId];
      if(old!=null && (old.actualHomeGoals!=h || old.actualAwayGoals!=a ||
        old.matchDate!=r.matchDate || old.league.trim()!=r.league.trim() ||
        old.country.trim()!=r.country.trim()))conflicts.add(r.fixtureId);
      if(old==null || k.isBefore(old.outcomeKnownBy!))scores[r.fixtureId]=r;
    }
    final groups=<(SmartBetAnalysisEngine,String,String,String,String),
      List<(GoalVdLineNativeForecast,bool,DateTime)>>{};
    final seen=<String>{};
    for(final f in forecasts){
      final r=scores[f.fixtureId];
      if(!f.valid || r==null || conflicts.contains(f.fixtureId) ||
        f.kickoff!=r.matchDate || f.country.trim()!=r.country.trim() ||
        f.league.trim()!=r.league.trim() || !seen.add(f.key))continue;
      final outcome=SmartBetAnalysisMarketSettlement.evaluate(market:f.market,
        homeGoals:r.actualHomeGoals!,awayGoals:r.actualAwayGoals!);
      if(outcome==SmartBetAnalysisSettlement.unsupported)continue;
      (groups[(f.engine,f.country,f.league,f.market,f.provenance)]??=[])
        .add((f,outcome==SmartBetAnalysisSettlement.correct,r.outcomeKnownBy!));
    }
    final reports=<GoalVdLineNativeSegment>[];
    String day(DateTime d)=>d.toUtc().toIso8601String().substring(0,10);
    for(final e in groups.entries){
      final rows=e.value..sort((a,b)=>a.$1.kickoff.compareTo(b.$1.kickoff));
      final cutoff=rows[(rows.length*.7).floor()].$1.kickoff;
      final test=rows.where((r)=>!r.$1.kickoff.isBefore(cutoff)).toList();
      final first=test.map((r)=>r.$1.recordedAt).reduce((a,b)=>a.isBefore(b)?a:b);
      final train=rows.where((r)=>r.$1.kickoff.isBefore(cutoff) && r.$3.isBefore(first)).toList();
      final td=train.map((r)=>day(r.$1.kickoff)).toSet().length,
        vd=test.map((r)=>day(r.$1.kickoff)).toSet().length;
      double? correction,base,candidate;
      if(train.length>=100 && td>=30 && test.length>=50 && vd>=15){
        final gap=train.fold<double>(0,(sum,r)=>sum+(r.$2?1.0:0.0)-r.$1.probability);
        correction=(gap/(train.length+100)).clamp(-.08,.08).toDouble();
        double error((GoalVdLineNativeForecast,bool,DateTime) r,double delta){
          final p=(r.$1.probability+delta).clamp(0.0,1.0).toDouble();
          final d=p-(r.$2?1.0:0.0);return d*d;
        }
        base=test.fold<double>(0,(s,r)=>s+error(r,0))/test.length;
        candidate=test.fold<double>(0,(s,r)=>s+error(r,correction!))/test.length;
      }
      final n=rows.length;
      reports.add(GoalVdLineNativeSegment(engine:e.key.$1,country:e.key.$2,
        league:e.key.$3,market:e.key.$4,provenance:e.key.$5,
        settled:n,training:train.length,validation:test.length,trainingDays:td,
        validationDays:vd,mean:rows.fold<double>(0,(s,r)=>s+r.$1.probability)/n,
        frequency:rows.where((r)=>r.$2).length/n,
        brier:rows.fold<double>(0,(s,r){
          final d=r.$1.probability-(r.$2?1.0:0.0);return s+d*d;})/n,
        correction:correction,baselineTestBrier:base,candidateTestBrier:candidate));
    }
    return reports..sort((a,b)=>b.settled.compareTo(a.settled));
  }
}
