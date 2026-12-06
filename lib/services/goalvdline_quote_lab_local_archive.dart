import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/match_model.dart';
import 'goalvdline_quote_lab.dart';
import 'goalvdline_quote_lab_cached_input.dart';
import 'smartbet_analysis_history_store.dart';
import 'smartbet_analysis_market_settlement.dart';

/// Local research only. Disabled until the device user confirms data rights.
/// No extra network requests; not part of the central learning outbox.
class GoalVdLineQuoteLabLocalArchive {
  static final instance=GoalVdLineQuoteLabLocalArchive();
  static const consentKey='goalvdline_quote_lab_collection_authorized_v1';
  static const storageKey='goalvdline_quote_lab_local_observations_v1';
  static const maximumRows=10000;
  Future<void> _tail=Future<void>.value();
  Future<T> _serial<T>(Future<T> Function() work){
    final next=_tail.then((_)=>work());
    _tail=next.then<void>((_){},onError:(Object _,StackTrace __){});
    return next;
  }
  Future<bool> enabled() async =>
    (await SharedPreferences.getInstance()).getBool(consentKey)??false;
  Future<void> setEnabled(bool value)=>_serial(()async{
    if(!await (await SharedPreferences.getInstance()).setBool(consentKey,value)){
      throw StateError('Impostazione raccolta non salvata');
    }
  });
  List<QuoteLabLocalObservation> _read(SharedPreferences prefs){
    final raw=prefs.getString(storageKey);
    if(raw==null)return [];
    final rows=(jsonDecode(raw) as List).map((j)=>QuoteLabLocalObservation.fromJson(
      Map<String,dynamic>.from(j as Map))).toList();
    final keys=<String>{};
    if(rows.length>maximumRows || rows.any((r)=>!r.valid||!keys.add(r.key))){
      throw const FormatException('Archivio Quote Lab non valido');
    }
    return rows;
  }
  Future<List<QuoteLabLocalObservation>> read()=>_serial(()async=>
    List.unmodifiable(_read(await SharedPreferences.getInstance())));
  Future<int> captureCached(MatchModel match,{DateTime? now}) async{
    if(!await enabled())return 0;
    final at=(now??DateTime.now()).toUtc();
    final inputs=[
      for(final italian in [true,false])
        GoalVdLineQuoteLabCachedInput.fromCache(match,italianBookmakerOnly:italian,now:at)
    ].whereType<GoalVdLineQuoteLabCachedInput>();
    return capture(inputs,at:at);
  }
  Future<int> capture(Iterable<GoalVdLineQuoteLabCachedInput> inputs,{required DateTime at})=>_serial(()async{
    final prefs=await SharedPreferences.getInstance();
    if(prefs.getBool(consentKey)!=true)return 0;
    final rows={for(final r in _read(prefs))r.key:r};
    final count=rows.length;
    for(final input in inputs){
      final r=QuoteLabLocalObservation(fixtureId:input.fixtureId,bookmaker:input.bookmaker,
        kickoff:input.kickoff,quotedAt:input.updatedAt,capturedAt:at.toUtc(),odds:input.odds);
      if(!r.valid || at.difference(input.updatedAt)>=const Duration(minutes:30))continue;
      if(rows.length>=maximumRows)break;
      rows.putIfAbsent(r.key,()=>r);
    }
    if(rows.length!=count && !await prefs.setString(storageKey,
      jsonEncode(rows.values.map((r)=>r.toJson()).toList()))){
      throw StateError('Archivio Quote Lab non salvato');
    }
    return rows.length-count;
  });
  /// Reuse verified regulation-time scores, not engine probabilities.
  /// Conflicting scores and changed kickoff stay unresolved.
  List<QuoteLabSample> samples(Iterable<QuoteLabLocalObservation> observations,
    Iterable<SmartBetAnalysisRecord> outcomes,{required DateTime asOf}){
    final byFixture=<int,List<SmartBetAnalysisRecord>>{};
    for(final r in outcomes){
      final h=r.actualHomeGoals,a=r.actualAwayGoals,k=r.outcomeKnownBy;
      if(!r.prospectiveEligible||h==null||a==null||h<0||a<0||
        k==null||!k.isAfter(r.matchDate)||!k.isBefore(asOf)||r.asianSettlement!=null)continue;
      final v=SmartBetAnalysisMarketSettlement.evaluate(market:r.market,homeGoals:h,awayGoals:a);
      if((v==SmartBetAnalysisSettlement.correct&&r.status==SmartBetAnalysisStatus.correct)||
        (v==SmartBetAnalysisSettlement.wrong&&r.status==SmartBetAnalysisStatus.wrong)){
        (byFixture[r.fixtureId]??=[]).add(r);
      }
    }
    final result=<QuoteLabSample>[];
    for(final row in observations){
      if(!row.valid||!row.capturedAt.isBefore(asOf))continue;
      final matches=(byFixture[row.fixtureId]??[]).where((r)=>r.matchDate==row.kickoff).toList();
      final scores=matches.map((r)=>(r.actualHomeGoals!,r.actualAwayGoals!)).toSet();
      if(scores.length!=1)continue;
      final score=scores.single;
      final known=matches.map((r)=>r.outcomeKnownBy!).reduce((a,b)=>a.isBefore(b)?a:b);
      result.add(QuoteLabSample(id:row.fixtureId.toString(),bookmaker:row.bookmaker,
        phase:'prematch',kickoff:row.kickoff,quotedAt:row.quotedAt,knownAt:known,
        odds:row.odds,outcome:score.$1>score.$2?0:score.$1==score.$2?1:2));
    }
    return result;
  }
}
class QuoteLabLocalObservation {
  final int fixtureId;
  final String bookmaker;
  final DateTime kickoff,quotedAt,capturedAt;
  final QuoteLabOdds odds;
  const QuoteLabLocalObservation({required this.fixtureId,required this.bookmaker,
    required this.kickoff,required this.quotedAt,required this.capturedAt,required this.odds});
  String get key=>'$fixtureId|$bookmaker';
  bool get valid=>fixtureId>0&&bookmaker.trim().isNotEmpty&&odds.valid&&
    quotedAt.isBefore(kickoff)&&capturedAt.isBefore(kickoff)&&!quotedAt.isAfter(capturedAt);
  Map<String,dynamic> toJson()=>{'fixture':fixtureId,'book':bookmaker,
    'kickoff':kickoff.toUtc().toIso8601String(),'quote':quotedAt.toUtc().toIso8601String(),
    'captured':capturedAt.toUtc().toIso8601String(),'odds':odds.values};
  factory QuoteLabLocalObservation.fromJson(Map<String,dynamic> j){
    final p=j['odds'] as List;
    return QuoteLabLocalObservation(fixtureId:j['fixture'] as int,bookmaker:j['book'] as String,
      kickoff:DateTime.parse(j['kickoff'] as String).toUtc(),
      quotedAt:DateTime.parse(j['quote'] as String).toUtc(),
      capturedAt:DateTime.parse(j['captured'] as String).toUtc(),
      odds:QuoteLabOdds((p[0] as num).toDouble(),(p[1] as num).toDouble(),(p[2] as num).toDouble()));
  }
}
