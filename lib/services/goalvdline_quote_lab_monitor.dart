import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'goalvdline_quote_lab.dart';
import 'goalvdline_quote_lab_cached_input.dart';
import 'goalvdline_extra_market_result_service.dart';

/// Prospective research ledger: one first observation per fixture, including
/// insufficient samples. Never writes engine histories or coupon selections.
class QuoteLabMonitorRow {
  final int fixtureId;
  final String label, bookmaker;
  final DateTime kickoff, quotedAt, capturedAt;
  final QuoteLabOdds odds;
  final List<double>? frequency, candidate;
  final int samples, days;
  final int? home, away;
  final DateTime? resolvedAt;
  QuoteLabMonitorRow({required this.fixtureId, required this.label,
    required this.bookmaker, required this.kickoff, required this.quotedAt,
    required this.capturedAt, required this.odds, required List<double>? frequency,
    required List<double>? candidate, required this.samples, required this.days,
    this.home, this.away, this.resolvedAt})
    : frequency=frequency==null?null:List.unmodifiable(frequency),
      candidate=candidate==null?null:List.unmodifiable(candidate);
  static const modelVersion=GoalVdLineQuoteLab.version;
  static const archiveVersion='TIPSAUDIT_PINNACLE_STARTER_B85';
  int? get outcome => home==null||away==null?null:home!>away!?0:home==away?1:2;
  bool get valid => fixtureId>0&&label.isNotEmpty&&bookmaker.isNotEmpty&&odds.valid&&
    !quotedAt.isAfter(capturedAt)&&capturedAt.isBefore(kickoff)&&
    capturedAt.difference(quotedAt)<GoalVdLineQuoteLabCachedInput.researchMaxAge&&
    samples>=0&&days>=0&&days<=samples&&
    ((frequency==null&&candidate==null)||(samples>=GoalVdLineQuoteLab.minimumSamples&&
      days>=GoalVdLineQuoteLab.minimumDays&&_validVector(frequency)&&_validVector(candidate)&&
      List.generate(3,(i)=>((frequency![i]*samples+GoalVdLineQuoteLab.priorWeight*odds.baseline[i])/
        (samples+GoalVdLineQuoteLab.priorWeight)-candidate![i]).abs()<1e-8).every((x)=>x)))&&
    ((home==null&&away==null&&resolvedAt==null)||(home!=null&&away!=null&&
      home!>=0&&away!>=0&&home!<=100&&away!<=100&&resolvedAt!=null&&
      resolvedAt!.difference(kickoff)>=const Duration(hours:4)));
  static bool _validVector(List<double>? v)=>v!=null&&v.length==3&&
    v.every((x)=>x.isFinite&&x>=0&&x<=1)&&(v.reduce((a,b)=>a+b)-1).abs()<1e-8;
  Map<String,dynamic> toJson()=>{'fixture':fixtureId,'label':label,'book':bookmaker,
    'kickoff':kickoff.toUtc().toIso8601String(),'quote':quotedAt.toUtc().toIso8601String(),
    'captured':capturedAt.toUtc().toIso8601String(),'odds':odds.values,
    'frequency':frequency,'candidate':candidate,'samples':samples,'days':days,
    'model':modelVersion,'archive':archiveVersion,'home':home,'away':away,
    'resolved':resolvedAt?.toUtc().toIso8601String()};
  factory QuoteLabMonitorRow.fromJson(Map<String,dynamic> j){
    if(j['model']!=modelVersion||j['archive']!=archiveVersion)throw const FormatException('Unknown research version');
    List<double>? vector(Object? v)=>v==null?null:(v as List).map((x)=>(x as num).toDouble()).toList();
    final q=vector(j['odds'])!;
    return QuoteLabMonitorRow(fixtureId:j['fixture'] as int,label:j['label'] as String,
      bookmaker:j['book'] as String,kickoff:DateTime.parse(j['kickoff'] as String),
      quotedAt:DateTime.parse(j['quote'] as String),capturedAt:DateTime.parse(j['captured'] as String),
      odds:QuoteLabOdds(q[0],q[1],q[2]),frequency:vector(j['frequency']),candidate:vector(j['candidate']),
      samples:j['samples'] as int,days:j['days'] as int,home:j['home'] as int?,away:j['away'] as int?,
      resolvedAt:j['resolved']==null?null:DateTime.parse(j['resolved'] as String));
  }
  QuoteLabMonitorRow withResult(int h,int a,DateTime at)=>QuoteLabMonitorRow(
    fixtureId:fixtureId,label:label,bookmaker:bookmaker,kickoff:kickoff,
    quotedAt:quotedAt,capturedAt:capturedAt,odds:odds,frequency:frequency,
    candidate:candidate,samples:samples,days:days,home:h,away:a,resolvedAt:at);
}

class QuoteLabMonitorStats {
  final int registered, resolved, compared, days, rankCompared, marketHits, candidateHits,
    different, differentCandidateHits, differentMarketHits, historicalHits, historicalCompared;
  final double? marketBrier, candidateBrier, historicalBrier;
  const QuoteLabMonitorStats({required this.registered,required this.resolved,
    required this.compared,required this.days,required this.rankCompared,required this.marketHits,
    required this.candidateHits,required this.different,required this.differentCandidateHits,
    required this.differentMarketHits,required this.marketBrier,required this.candidateBrier,
    required this.historicalHits,required this.historicalCompared,required this.historicalBrier});
  static int? uniqueTop(List<double> v){
    final ix=[0,1,2]..sort((a,b)=>v[b].compareTo(v[a]));
    return (v[ix[0]]-v[ix[1]]).abs()<1e-10?null:ix.first;
  }
  factory QuoteLabMonitorStats.evaluate(Iterable<QuoteLabMonitorRow> rows){
    final seen=<int>{};final days=<String>{};
    var registered=0;var resolved=0;var compared=0;var ranks=0;var mh=0;var ch=0;
    var different=0;var dh=0;var dm=0;var base=0.0;var candidate=0.0;
    var historical=0.0;var historicalHits=0;var historicalCompared=0;
    for(final r in rows){
      if(!r.valid||!seen.add(r.fixtureId))continue;
      registered++;
      final y=r.outcome;final p=r.candidate;
      if(y==null)continue;
      resolved++;
      if(p==null)continue;
      compared++;
      days.add(r.kickoff.toUtc().toIso8601String().substring(0,10));
      final b=r.odds.baseline;
      for(var i=0;i<3;i++){
        final a=b[i]-(y==i?1:0), c=p[i]-(y==i?1:0);
        base+=a*a;candidate+=c*c;
        final f=r.frequency![i]-(y==i?1:0);historical+=f*f;
      }
      final m=uniqueTop(b), c=uniqueTop(p), f=uniqueTop(r.frequency!);
      if(m!=null&&c!=null&&f!=null){historicalCompared++;if(f==y)historicalHits++;}
      if(m==null||c==null)continue;
      ranks++;
      if(m==y)mh++;
      if(c==y)ch++;
      if(m!=c){different++;if(c==y)dh++;if(m==y)dm++;}
    }
    return QuoteLabMonitorStats(registered:registered,resolved:resolved,compared:compared,
      days:days.length,rankCompared:ranks,marketHits:mh,candidateHits:ch,
      different:different,differentCandidateHits:dh,differentMarketHits:dm,
      marketBrier:compared==0?null:base/compared,candidateBrier:compared==0?null:candidate/compared,
      historicalHits:historicalHits,historicalCompared:historicalCompared,
      historicalBrier:compared==0?null:historical/compared);
  }
  bool get minimumEvidence=>compared>=100&&days>=30;
  static const bands=['<1,50','1,50–1,99','2,00–2,99','≥3,00'];
  static String band(QuoteLabMonitorRow r){
    final q=r.odds.values.reduce((a,b)=>a<b?a:b);
    return q<1.5?bands[0]:q<2?bands[1]:q<3?bands[2]:bands[3];
  }
}

class GoalVdLineQuoteLabMonitor {
  static final instance=GoalVdLineQuoteLabMonitor();
  static const consentKey='goalvdline_quote_lab_monitor_consent_v1';
  static const storageKey='goalvdline_quote_lab_monitor_rows_v1';
  static const maxRows=10000;
  Future<void> _tail=Future.value();
  Future<T> _serial<T>(Future<T> Function() work){
    final next=_tail.then((_)=>work());
    _tail=next.then<void>((_){},onError:(Object _,StackTrace __){});
    return next;
  }
  Future<bool> enabled() async=>(await SharedPreferences.getInstance()).getBool(consentKey)??false;
  Future<void> setEnabled(bool value)=>_serial(()async{
    if(!await (await SharedPreferences.getInstance()).setBool(consentKey,value))throw StateError('Consent not saved');
  });
  Map<int,QuoteLabMonitorRow> _read(SharedPreferences prefs){
    final raw=prefs.getString(storageKey);
    if(raw==null)return {};
    final result=<int,QuoteLabMonitorRow>{};
    for(final x in jsonDecode(raw) as List){
      final r=QuoteLabMonitorRow.fromJson(Map<String,dynamic>.from(x as Map));
      if(!r.valid||result.containsKey(r.fixtureId))throw const FormatException('Invalid monitor ledger');
      result[r.fixtureId]=r;
    }
    if(result.length>maxRows)throw const FormatException('Monitor ledger too large');
    return result;
  }
  Future<void> _save(SharedPreferences prefs,Map<int,QuoteLabMonitorRow> rows)async{
    if(!await prefs.setString(storageKey,jsonEncode(rows.values.map((r)=>r.toJson()).toList())))throw StateError('Monitor not saved');
  }
  Future<List<QuoteLabMonitorRow>> read()=>_serial(()async=>List.unmodifiable(_read(await SharedPreferences.getInstance()).values));
  Future<int> capture(List<GoalVdLineQuoteLabCachedInput> inputs,Map<int,QuoteLabEstimate> estimates,
    {required DateTime at})=>_serial(()async{
    final prefs=await SharedPreferences.getInstance();
    if(prefs.getBool(consentKey)!=true)return 0;
    final rows=_read(prefs);final before=rows.length;
    for(final input in inputs){
      if(rows.length>=maxRows)break;
      final e=estimates[input.fixtureId];
      if(e==null||rows.containsKey(input.fixtureId)||e.baseline.length!=3||
        List.generate(3,(i)=>(e.baseline[i]-input.odds.baseline[i]).abs()<1e-8).contains(false))continue;
      final row=QuoteLabMonitorRow(fixtureId:input.fixtureId,label:input.matchLabel,
        bookmaker:input.bookmaker,kickoff:input.kickoff,quotedAt:input.updatedAt,capturedAt:at.toUtc(),
        odds:input.odds,frequency:e.frequency,candidate:e.candidate,samples:e.sampleSize,days:e.days);
      if(row.valid)rows[row.fixtureId]=row;
    }
    if(rows.length!=before)await _save(prefs,rows);
    return rows.length-before;
  });
  /// Accept only unambiguous regulation-time final scores, identical fixture
  /// id and kickoff, at least four hours after kickoff. No engine forecasts.
  Future<int> settle(Iterable<dynamic> payloads,{required DateTime at})=>_serial(()async{
    final prefs=await SharedPreferences.getInstance();
    if(prefs.getBool(consentKey)!=true)return 0;
    final rows=_read(prefs);
    final scores=<int,Set<(int,int)>>{};
    final ambiguous=<int>{};
    for(final payload in payloads){
      if(payload is! Map)continue;
      final fixture=payload['fixture'];
      if(fixture is! Map||fixture['id'] is! int)continue;
      final id=fixture['id'] as int;
      final row=rows[id];
      if(row==null||row.outcome!=null||at.difference(row.kickoff)<const Duration(hours:4))continue;
      final date=DateTime.tryParse(fixture['date']?.toString()??'');
      final result=const GoalVdLineExtraMarketResultService().fromApiFixture(Map<String,dynamic>.from(payload));
      if(date==null||date.toUtc()!=row.kickoff.toUtc()||result==null){
        ambiguous.add(id);continue;
      }
      final h=result.homeAtFullTime,a=result.awayAtFullTime;
      if(h==null||a==null){ambiguous.add(id);continue;}
      (scores[id]??={}).add((h,a));
    }
    var count=0;
    for(final entry in scores.entries){
      if(ambiguous.contains(entry.key)||entry.value.length!=1)continue;
      final pair=entry.value.single;
      final r=rows[entry.key]!.withResult(pair.$1,pair.$2,at.toUtc());
      if(r.valid){rows[entry.key]=r;count++;}
    }
    if(count>0)await _save(prefs,rows);
    return count;
  });
}
