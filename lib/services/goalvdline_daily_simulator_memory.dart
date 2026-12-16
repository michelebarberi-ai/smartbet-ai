import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../ai/goalvdline_autonomous_simulator.dart';
import '../models/match_model.dart';
import 'goalvdline_b92_fixture_evidence.dart';
import 'smartbet_analysis_market_settlement.dart';

/// Separate cohort: only completed runs of the dedicated B93 daily screen.
/// The B92 shadow ledger and all other engines retain their original records.
enum DailySimulatorCaptureStatus {
  recorded, alreadyRecorded, expired, conflict, capacityReached, unavailable, notEnabled,
}

const _markets = {'1','X','2','1X','X2','12','GOAL','NO GOAL',
  'OVER 1.5','UNDER 1.5','OVER 2.5','UNDER 2.5'};

bool _validProbability(double n) => n.isFinite && n >= 0 && n <= 1;
bool _validDistribution(Map<String,double> values) => values.isNotEmpty &&
  values.keys.every((key) => RegExp(r'^\d+-\d+$').hasMatch(key)) &&
  values.values.every(_validProbability) &&
  (values.values.fold<double>(0,(a,b)=>a+b)-1).abs() < 1e-8;

Map<String,double> _decodeProbabilities(dynamic raw) =>
  (raw as Map<String,dynamic>).map((key,value)=>MapEntry(key,(value as num).toDouble()));

String _mode(Map<String,double> values) {
  final entries = values.entries.toList()..sort((a,b) {
    final n = b.value.compareTo(a.value);
    return n != 0 ? n : a.key.compareTo(b.key);
  });
  return entries.first.key;
}

/// Immutable pre-kickoff snapshot. The full score distributions are retained,
/// not just the highest-probability score, so later scoring is reproducible.
class DailySimulatorForecast {
  final int fixtureId, leagueId, homeId, awayId, simulations;
  final int homeMatches, awayMatches, competitionMatches;
  final String country, league, homeTeam, awayTeam, modelVersion, parameterVersion;
  final DateTime kickoff, asOf, recordedAt;
  final Map<String,double> probabilities, exactScores, halftimeScores;
  final double meanHomeGoals, meanAwayGoals;

  DailySimulatorForecast({
    required this.fixtureId, required this.leagueId, required this.homeId,
    required this.awayId, required this.simulations, required this.homeMatches,
    required this.awayMatches, required this.competitionMatches,
    required this.country, required this.league, required this.homeTeam,
    required this.awayTeam, required this.modelVersion, required this.parameterVersion,
    required this.kickoff, required this.asOf, required this.recordedAt,
    required Map<String,double> probabilities, required Map<String,double> exactScores,
    required Map<String,double> halftimeScores,
    required this.meanHomeGoals, required this.meanAwayGoals,
  }) : probabilities=Map.unmodifiable(probabilities),
       exactScores=Map.unmodifiable(exactScores),
       halftimeScores=Map.unmodifiable(halftimeScores) {
    if (fixtureId<=0 || leagueId<=0 || homeId<=0 || awayId<=0 || homeId==awayId ||
        [country,league,homeTeam,awayTeam,modelVersion,parameterVersion]
          .any((v)=>v.trim().isEmpty) ||
        simulations!=20000 || homeMatches<5 || awayMatches<5 ||
        competitionMatches<20 || homeMatches>competitionMatches || awayMatches>competitionMatches ||
        !kickoff.isUtc || !asOf.isUtc || !recordedAt.isUtc || asOf.isAfter(recordedAt) ||
        !recordedAt.isBefore(kickoff) ||
        probabilities.length!=_markets.length || !_markets.every(probabilities.containsKey) ||
        !probabilities.values.every(_validProbability) ||
        !_validDistribution(exactScores) || !_validDistribution(halftimeScores) ||
        !meanHomeGoals.isFinite || !meanAwayGoals.isFinite ||
        meanHomeGoals<0 || meanAwayGoals<0) {
      throw const FormatException('Invalid daily simulation forecast');
    }
    if ((probabilities['1']!+probabilities['X']!+probabilities['2']!-1).abs()>1e-8) {
      throw const FormatException('Invalid 1X2 distribution');
    }
  }

  String get modalExactScore => _mode(exactScores);
  String get modalHalftimeScore => _mode(halftimeScores);
  String get modalResult => _mode({for(final k in ['1','X','2']) k:probabilities[k]!});

  bool matches(int league,int home,int away,DateTime time) =>
    leagueId==league && homeId==home && awayId==away && kickoff==time;

  factory DailySimulatorForecast.fromSimulation({
    required MatchModel match, required DateTime kickoff, required DateTime asOf,
    required DateTime recordedAt, required AutonomousSimulationReport simulation,
  }) => DailySimulatorForecast(
    fixtureId:match.fixtureId, leagueId:match.leagueId, homeId:match.homeTeamId,
    awayId:match.awayTeamId, country:match.country, league:match.league,
    homeTeam:match.homeTeam, awayTeam:match.awayTeam,
    modelVersion:simulation.goalsOnly ? GoalVdLineAutonomousSimulator.scoreModelVersion :
      GoalVdLineAutonomousSimulator.modelVersion,
    parameterVersion:GoalVdLineAutonomousSimulator.parameterVersion,
    kickoff:kickoff, asOf:asOf, recordedAt:recordedAt, simulations:simulation.simulations,
    homeMatches:simulation.homeProfile.matches, awayMatches:simulation.awayProfile.matches,
    competitionMatches:simulation.referenceMatches, probabilities:simulation.probabilities,
    exactScores:simulation.exactScores, halftimeScores:simulation.halftimeScores,
    meanHomeGoals:simulation.meanHomeGoals, meanAwayGoals:simulation.meanAwayGoals,
  );

  Map<String,dynamic> toJson()=> {
    'id':fixtureId,'leagueId':leagueId,'homeId':homeId,'awayId':awayId,
    'country':country,'league':league,'home':homeTeam,'away':awayTeam,
    'model':modelVersion,'parameters':parameterVersion,
    'kickoff':kickoff.toIso8601String(),'asOf':asOf.toIso8601String(),
    'recordedAt':recordedAt.toIso8601String(),'simulations':simulations,
    'homeMatches':homeMatches,'awayMatches':awayMatches,'competitionMatches':competitionMatches,
    'probabilities':probabilities,'exactScores':exactScores,'halftimeScores':halftimeScores,
    'meanHomeGoals':meanHomeGoals,'meanAwayGoals':meanAwayGoals,
  };

  factory DailySimulatorForecast.fromJson(Map<String,dynamic> j)=>DailySimulatorForecast(
    fixtureId:j['id'] as int, leagueId:j['leagueId'] as int,
    homeId:j['homeId'] as int, awayId:j['awayId'] as int,
    country:j['country'] as String, league:j['league'] as String,
    homeTeam:j['home'] as String, awayTeam:j['away'] as String,
    modelVersion:j['model'] as String, parameterVersion:j['parameters'] as String,
    kickoff:DateTime.parse(j['kickoff'] as String), asOf:DateTime.parse(j['asOf'] as String),
    recordedAt:DateTime.parse(j['recordedAt'] as String),simulations:j['simulations'] as int,
    homeMatches:j['homeMatches'] as int,awayMatches:j['awayMatches'] as int,
    competitionMatches:j['competitionMatches'] as int,
    probabilities:_decodeProbabilities(j['probabilities']),
    exactScores:_decodeProbabilities(j['exactScores']),
    halftimeScores:_decodeProbabilities(j['halftimeScores']),
    meanHomeGoals:(j['meanHomeGoals'] as num).toDouble(),
    meanAwayGoals:(j['meanAwayGoals'] as num).toDouble(),
  );
}

/// Only regulation FT from the verified fixture adapter. HT is optional;
/// it must be supplied by the provider, never inferred from FT.
class DailySimulatorActual {
  final int homeGoals, awayGoals;
  final int? halfHome, halfAway;
  final DateTime knownAt;
  final DateTime? halftimeKnownAt;

  DailySimulatorActual({
    required this.homeGoals,required this.awayGoals,required this.knownAt,
    this.halfHome,this.halfAway,this.halftimeKnownAt,
  }) {
    if (homeGoals<0 || awayGoals<0 || !knownAt.isUtc ||
        (halfHome==null)!=(halfAway==null) ||
        (halfHome==null)!=(halftimeKnownAt==null) ||
        (halfHome!=null && (halfHome!<0 || halfAway!<0 ||
          halfHome!>homeGoals || halfAway!>awayGoals ||
          !halftimeKnownAt!.isUtc || halftimeKnownAt!.isBefore(knownAt)))) {
      throw const FormatException('Invalid daily simulation outcome');
    }
  }

  String get score=> '$homeGoals-$awayGoals';
  String? get halftimeScore=>halfHome==null?null:'$halfHome-$halfAway';
  String get result=>homeGoals>awayGoals?'1':homeGoals<awayGoals?'2':'X';

  Map<String,dynamic> toJson()=> {
    'home':homeGoals,'away':awayGoals,'knownAt':knownAt.toIso8601String(),
    'halfHome':halfHome,'halfAway':halfAway,
    'halftimeKnownAt':halftimeKnownAt?.toIso8601String(),
  };
  factory DailySimulatorActual.fromJson(Map<String,dynamic> j)=>DailySimulatorActual(
    homeGoals:j['home'] as int,awayGoals:j['away'] as int,
    knownAt:DateTime.parse(j['knownAt'] as String),halfHome:j['halfHome'] as int?,
    halfAway:j['halfAway'] as int?,halftimeKnownAt:j['halftimeKnownAt']==null?null:
      DateTime.parse(j['halftimeKnownAt'] as String));
}

class DailySimulatorMemoryRecord {
  final DailySimulatorForecast forecast;
  final DailySimulatorActual? actual;
  final bool quarantined;
  final DateTime? lastAttempt;
  DailySimulatorMemoryRecord(this.forecast,{this.actual,this.quarantined=false,this.lastAttempt}) {
    if (actual!=null && actual!.knownAt.difference(forecast.kickoff)<const Duration(hours:2)) {
      throw const FormatException('Outcome before regulation finish');
    }
  }

  DailySimulatorMemoryRecord withActual(DailySimulatorActual value)=>
    DailySimulatorMemoryRecord(forecast,actual:value,quarantined:quarantined,lastAttempt:lastAttempt);
  DailySimulatorMemoryRecord excluded()=>
    DailySimulatorMemoryRecord(forecast,actual:actual,quarantined:true,lastAttempt:lastAttempt);
  DailySimulatorMemoryRecord attempted(DateTime at)=>
    DailySimulatorMemoryRecord(forecast,actual:actual,quarantined:quarantined,lastAttempt:at);

  Map<String,dynamic> toJson()=> {
    'forecast':forecast.toJson(),'actual':actual?.toJson(),
    'quarantined':quarantined,'lastAttempt':lastAttempt?.toIso8601String(),
  };
  factory DailySimulatorMemoryRecord.fromJson(Map<String,dynamic> j)=>DailySimulatorMemoryRecord(
    DailySimulatorForecast.fromJson(Map<String,dynamic>.from(j['forecast'] as Map)),
    actual:j['actual']==null?null:
      DailySimulatorActual.fromJson(Map<String,dynamic>.from(j['actual'] as Map)),
    quarantined:j['quarantined'] as bool,
    lastAttempt:j['lastAttempt']==null?null:DateTime.parse(j['lastAttempt'] as String));
}

class DailySimulatorMemorySummary {
  final int recorded,resolved,pending,excluded,exactHits,resultHits,halftimeResolved,halftimeHits;
  final int scoreOnlyRecorded;
  /// Multiclass 1X2 Brier (0 is ideal; range 0–2). No estimate when no results.
  final double? brier;
  /// Per-market binary scoring and signed residual (actual minus estimated).
  /// Empty until genuine results exist; no automatic parameter changes.
  final Map<String,double> marketBrier, marketResidual;
  const DailySimulatorMemorySummary({
    required this.recorded,required this.resolved,required this.pending,required this.excluded,
    this.scoreOnlyRecorded=0,
    required this.exactHits,required this.resultHits,required this.halftimeResolved,
    required this.halftimeHits,required this.brier,
    required this.marketBrier,required this.marketResidual,
  });
}

/// Local, serial and bounded. First forecast wins; conflicting provider
/// identities or scores quarantine the record. No network inside the store.
class DailySimulatorMemory {
  static final instance=DailySimulatorMemory(persistent:true);
  static const storageKey='goalvdline_b93_daily_simulator_memory_v1';
  static const maxRecords=2000;
  static const maxBatch=20;
  static const retryInterval=Duration(hours:6);
  final bool persistent;
  final DateTime Function() clock;
  DailySimulatorMemory({this.persistent=false,DateTime Function()? clock})
    : clock=clock??DateTime.now;

  Future<void> _tail=Future<void>.value();
  Map<int,DailySimulatorMemoryRecord> _memory={};
  bool _resolving=false;

  Future<T> _serial<T>(Future<T> Function() work) {
    final next=_tail.then((_)=>work());
    _tail=next.then<void>((_) {},onError:(Object _,StackTrace __){});
    return next;
  }

  Future<Map<int,DailySimulatorMemoryRecord>> _read() async {
    if (!persistent) return Map.of(_memory);
    final raw=(await SharedPreferences.getInstance()).getString(storageKey);
    if(raw==null) return {};
    final j=jsonDecode(raw) as Map<String,dynamic>;
    if(j['schema']!=1) throw const FormatException('Unknown daily memory schema');
    final records=<int,DailySimulatorMemoryRecord>{};
    for(final value in j['records'] as List) {
      final record=DailySimulatorMemoryRecord.fromJson(Map<String,dynamic>.from(value as Map));
      final id=record.forecast.fixtureId;
      if(records.containsKey(id)||records.length>=maxRecords) {
        throw const FormatException('Duplicate or oversized daily memory');
      }
      records[id]=record;
    }
    return records;
  }

  Future<void> _save(Map<int,DailySimulatorMemoryRecord> records) async {
    if(!persistent) { _memory=Map.of(records); return; }
    final ok=await (await SharedPreferences.getInstance()).setString(storageKey,jsonEncode({
      'schema':1,'records':records.values.map((r)=>r.toJson()).toList(),
    }));
    if(!ok) throw StateError('Daily memory write failed');
  }

  Future<DailySimulatorCaptureStatus> capture({
    required MatchModel match,required DateTime asOf,required DateTime completedAt,
    required AutonomousSimulationReport simulation,
  })=>_serial(() async {
    final records=await _read();
    final now=clock().toUtc();
    final kickoff=DateTime.tryParse(match.date);
    if(kickoff==null||!kickoff.isUtc||!now.isBefore(kickoff)||
      asOf.isAfter(completedAt)||completedAt.isAfter(now)||match.statusShort!='NS') {
      return DailySimulatorCaptureStatus.expired;
    }
    final existing=records[match.fixtureId];
    if(existing!=null) {
      if(!existing.forecast.matches(match.leagueId,match.homeTeamId,match.awayTeamId,kickoff)) {
        if(!existing.quarantined) {
          records[match.fixtureId]=existing.excluded();
          await _save(records);
        }
        return DailySimulatorCaptureStatus.conflict;
      }
      return existing.quarantined?DailySimulatorCaptureStatus.conflict:
        DailySimulatorCaptureStatus.alreadyRecorded;
    }
    if(records.length>=maxRecords) return DailySimulatorCaptureStatus.capacityReached;
    final snapshot=DailySimulatorForecast.fromSimulation(match:match,kickoff:kickoff,
      asOf:asOf.toUtc(),recordedAt:now,simulation:simulation);
    records[match.fixtureId]=DailySimulatorMemoryRecord(snapshot);
    await _save(records);
    return DailySimulatorCaptureStatus.recorded;
  });

  /// Consume already received FT provider rows. Unrelated fixtures, missing
  /// scores, live matches and premature results are ignored. Identity and
  /// regulation score are validated by the B92 provider adapter.
  Future<int> observeRows(Iterable<dynamic> rows,{required DateTime observedAt})=>_serial(() async {
    final observed=observedAt.toUtc();
    if(observed.isAfter(clock().toUtc())) throw ArgumentError('Outcome not yet observed');
    final records=await _read();
    if(records.isEmpty) return 0;
    var changed=false;
    final newlyResolved=<int>{};
    for(final raw in rows) {
      if(raw is! Map||raw['fixture'] is! Map) continue;
      final id=raw['fixture']['id'];
      if(id is! int) continue;
      final existing=records[id];
      if(existing==null||existing.quarantined) continue;
      final r=B92FixtureObservation.parse(raw,observed);
      if(r==null) continue;
      final f=existing.forecast;
      final old=existing.actual;
      if(!f.matches(r.leagueId,r.homeId,r.awayId,r.kickoff)||
          (old!=null&&(old.homeGoals!=r.homeGoals||old.awayGoals!=r.awayGoals))) {
        records[id]=existing.excluded();changed=true;continue;
      }
      int? hh,ha;
      final score=raw['score'];
      if(score is Map&&score['halftime'] is Map) {
        final half=score['halftime'] as Map;
        final h=half['home'],a=half['away'];
        if(h is int&&a is int&&h>=0&&a>=0&&h<=r.homeGoals&&a<=r.awayGoals) {
          hh=h;ha=a;
        }
      }
      if(old!=null) {
        if(old.halfHome!=null&&hh!=null&&(old.halfHome!=hh||old.halfAway!=ha)) {
          records[id]=existing.excluded();changed=true;
        } else if(old.halfHome==null&&hh!=null&&!observed.isBefore(old.knownAt)) {
          records[id]=existing.withActual(DailySimulatorActual(
            homeGoals:old.homeGoals,awayGoals:old.awayGoals,knownAt:old.knownAt,
            halfHome:hh,halfAway:ha,halftimeKnownAt:observed));
          changed=true;
        }
        continue;
      }
      records[id]=existing.withActual(DailySimulatorActual(
        homeGoals:r.homeGoals,awayGoals:r.awayGoals,knownAt:observed,halfHome:hh,
        halfAway:ha,halftimeKnownAt:hh==null?null:observed));
      changed=true;newlyResolved.add(id);
    }
    if(changed) await _save(records);
    return newlyResolved.where((id)=>!records[id]!.quarantined).length;
  });

  Future<List<DailySimulatorMemoryRecord>> records()=>_serial(() async =>
    List.unmodifiable((await _read()).values));

  Future<DailySimulatorMemorySummary> summary({DateTime? asOf})=>_serial(() async {
    final now=(asOf??clock()).toUtc();
    final rows=(await _read()).values.where((r)=>
      (r.forecast.modelVersion==GoalVdLineAutonomousSimulator.modelVersion ||
       r.forecast.modelVersion==GoalVdLineAutonomousSimulator.scoreModelVersion)&&
      r.forecast.parameterVersion==GoalVdLineAutonomousSimulator.parameterVersion&&
      !r.forecast.recordedAt.isAfter(now));
    var total=0,resolved=0,pending=0,excluded=0,exact=0,result=0,ht=0,htHits=0,scoreOnly=0;
    var brier=0.0;
    final marketBrier={for(final k in _markets) k:0.0};
    final marketResidual={for(final k in _markets) k:0.0};
    for(final r in rows) {
      total++;
      if(r.forecast.modelVersion==GoalVdLineAutonomousSimulator.scoreModelVersion) scoreOnly++;
      if(r.quarantined) { excluded++;continue; }
      final a=r.actual;
      if(a==null||!a.knownAt.isBefore(now)) { pending++;continue; }
      final f=r.forecast;
      resolved++;
      if(f.modalExactScore==a.score) exact++;
      if(f.modalResult==a.result) result++;
      for(final key in ['1','X','2']) {
        final delta=f.probabilities[key]!-(a.result==key?1:0);
        brier+=delta*delta;
      }
      for(final market in _markets) {
        final settled=SmartBetAnalysisMarketSettlement.evaluate(market:market,
          homeGoals:a.homeGoals,awayGoals:a.awayGoals);
        if(settled==SmartBetAnalysisSettlement.unsupported) continue;
        final delta=(settled==SmartBetAnalysisSettlement.correct?1.0:0.0)-
          f.probabilities[market]!;
        marketBrier[market]=marketBrier[market]!+delta*delta;
        marketResidual[market]=marketResidual[market]!+delta;
      }
      if(a.halftimeKnownAt?.isBefore(now)??false) {
        ht++;
        if(f.modalHalftimeScore==a.halftimeScore) htHits++;
      }
    }
    return DailySimulatorMemorySummary(recorded:total,resolved:resolved,pending:pending,
      scoreOnlyRecorded:scoreOnly,
      excluded:excluded,exactHits:exact,resultHits:result,halftimeResolved:ht,
      halftimeHits:htHits,brier:resolved==0?null:brier/resolved,
      marketBrier:Map.unmodifiable({if(resolved>0)
        for(final e in marketBrier.entries) e.key:e.value/resolved}),
      marketResidual:Map.unmodifiable({if(resolved>0)
        for(final e in marketResidual.entries) e.key:e.value/resolved}));
  });

  /// One explicit/foreground batch of due, still unresolved fixtures. Claim
  /// the attempt before fetching, with a six-hour per-fixture retry guard.
  /// Already-observed feed data can resolve a record earlier without a call.
  Future<int> resolvePending(Future<List<dynamic>> Function(List<int> ids) fetch) async {
    if(_resolving) return 0;
    _resolving=true;
    try {
      final ids=await _serial(() async {
        final records=await _read();
        final now=clock().toUtc();
        final due=records.values.where((r)=>!r.quarantined&&r.actual==null&&
          now.difference(r.forecast.kickoff)>=const Duration(hours:2)&&
          (r.lastAttempt==null||now.difference(r.lastAttempt!)>=retryInterval)).toList();
        due.sort((a,b) {
          final first=a.lastAttempt,second=b.lastAttempt;
          if(first==null&&second!=null) return -1;
          if(first!=null&&second==null) return 1;
          if(first!=null&&second!=null) {
            final cmp=first.compareTo(second);
            if(cmp!=0) return cmp;
          }
          final cmp=a.forecast.kickoff.compareTo(b.forecast.kickoff);
          return cmp!=0?cmp:a.forecast.fixtureId.compareTo(b.forecast.fixtureId);
        });
        final ids=<int>[];
        for(final r in due.take(maxBatch)) {
          final id=r.forecast.fixtureId;
          ids.add(id);records[id]=r.attempted(now);
        }
        if(ids.isNotEmpty) await _save(records);
        return ids;
      });
      if(ids.isEmpty) return 0;
      final rows=await fetch(ids);
      final requested=ids.toSet();
      return await observeRows(rows.where((r)=>r is Map&&r['fixture'] is Map&&
        requested.contains(r['fixture']['id'])),observedAt:clock().toUtc());
    } finally { _resolving=false; }
  }
}
