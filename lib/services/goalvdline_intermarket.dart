import 'dart:math' as math;

/// Independent, descriptive study; no sports model or historical training.
enum IntermarketMarket { bothScore, over15, homeScores, awayScores }
class IntermarketPair {
  final double yes,no;
  const IntermarketPair(this.yes,this.no);
  double get sum=>1/yes+1/no;
  bool get valid=>yes.isFinite&&no.isFinite&&yes>1&&no>1&&yes<=1000&&no<=1000&&sum>=1-1e-8&&sum<=1.5;
  double get normalized=>(1/yes)/sum;
}
/// Complete mutually exclusive regulation-time quote groups.
class IntermarketQuoteGroup{
  final List<String> outcomes;
  final List<double> odds;
  IntermarketQuoteGroup(List<String> labels,List<double> prices):
    outcomes=List.unmodifiable(labels),odds=List.unmodifiable(prices);
  double get sum=>odds.fold<double>(0,(a,b)=>a+1/b);
  bool get valid=>outcomes.length==odds.length&&odds.length>=2&&
    odds.every((x)=>x.isFinite&&x>1&&x<=1000)&&sum>=1-1e-8&&sum<=1.5;
  Map<String,double> get normalized=>{for(var i=0;i<outcomes.length;i++)outcomes[i]:(1/odds[i])/sum};
  bool same(IntermarketQuoteGroup other)=>odds.length==other.odds.length&&
    List.generate(odds.length,(i)=>odds[i]==other.odds[i]&&outcomes[i]==other.outcomes[i]).every((x)=>x);
}
Map<String,IntermarketQuoteGroup> parseIntermarketAdditional(List<dynamic> bets){
  final result=<String,IntermarketQuoteGroup>{},bad=<String>{};
  for(final bet in bets){
    if(bet is! Map||bet['values'] is! List)continue;
    final id=int.tryParse(bet['id'].toString());
    if(![1,5,16,17].contains(id))continue;
    final rows=<String,Map<String,double>>{},labels=<String,List<String>>{};
    for(final v in bet['values'] as List){
      if(v is! Map)continue;
      final odd=double.tryParse(v['odd'].toString());
      if(odd==null||!odd.isFinite||odd<=1||odd>1000)continue;
      final value=(v['value']?.toString()??'').trim().toLowerCase().replaceAll(',','.').replaceAll(RegExp(r'\s+'),' ');
      String key,outcome;List<String> order;
      if(id==1){
        key='1X2';order=['1','X','2'];
        final x=switch(value){'home'||'1'=>'1','draw'||'x'=>'X','away'||'2'=>'2',_=>null};
        if(x==null)continue;outcome=x;
      }else{
        final m=RegExp(r'^(over|under)\s+([0-4])\.5
  final int fixtureId,bookmakerId;
  final String bookmaker;
  final DateTime updatedAt;
  final Map<IntermarketMarket,IntermarketPair> pairs;
  final Map<String,IntermarketQuoteGroup> additional;
  IntermarketSnapshot({required this.fixtureId,required this.bookmakerId,required this.bookmaker,
    required this.updatedAt,required Map<IntermarketMarket,IntermarketPair> pairs,
    Map<String,IntermarketQuoteGroup> additional=const {}}):pairs=Map.unmodifiable(pairs),additional=Map.unmodifiable(additional);
  bool get complete=>IntermarketMarket.values.every((m)=>pairs[m]?.valid==true);
  bool usable({required int fixture,required DateTime kickoff,required DateTime now})=>
    fixtureId==fixture&&fixtureId>0&&bookmakerId>0&&bookmaker.trim().isNotEmpty&&
    now.isBefore(kickoff)&&!updatedAt.isAfter(now)&&updatedAt.isBefore(kickoff)&&
    now.difference(updatedAt)<const Duration(hours:4);
}
class IntermarketRange {
  final double lower,upper;
  const IntermarketRange(this.lower,this.upper);
}
class IntermarketStudy {
  final Map<IntermarketMarket,double> normalized;
  final Map<String,IntermarketRange> ranges;
  final String? unavailable;
  const IntermarketStudy(this.normalized,this.ranges,this.unavailable);
  bool get coherent=>unavailable==null;
}
class GoalVdLineIntermarket {
  static const version='B89_INTERMARKET_BOUNDS_V1';
  static const _eps=1e-8;
  const GoalVdLineIntermarket();
  /// Treat separately normalized prices as descriptive point constraints.
  /// Six exhaustive categories: 00, 10, 01, home>=2 only, away>=2 only, both.
  /// Sharp feasible ranges; do not manufacture a score distribution.
  IntermarketStudy analyze(IntermarketSnapshot s){
    final p=<IntermarketMarket,double>{for(final e in s.pairs.entries)
      if(e.value.valid)e.key:e.value.normalized};
    IntermarketStudy fail(String reason)=>IntermarketStudy(Map.unmodifiable(p),const {},reason);
    if(!s.complete)return fail('Coppie complementari mancanti o non valide.');
    final b=p[IntermarketMarket.bothScore]!,o=p[IntermarketMarket.over15]!,
      h=p[IntermarketMarket.homeScores]!,a=p[IntermarketMarket.awayScores]!;
    final zero=1-h-a+b,home=h-b,away=a-b,multi=o-b;
    if(zero< -_eps||home< -_eps||away< -_eps||multi< -_eps||multi>home+away+_eps)
      return fail('Vincoli normalizzati incompatibili. Possibile effetto di margini e arrotondamenti.');
    double clip(double x)=>x.clamp(0.0,1.0).toDouble();
    IntermarketRange range(double l,double u)=>IntermarketRange(clip(math.min(l,u)),clip(math.max(l,u)));
    IntermarketRange point(double x)=>range(x,x);
    final lo=math.max(0.0,multi-away),hi=math.min(home,multi);
    if(lo>hi+_eps)return fail('Vincoli incompatibili.');
    final awayLo=multi-hi,awayHi=multi-lo;
    return IntermarketStudy(Map.unmodifiable(p),Map.unmodifiable({
      '0-0':point(zero),'Segna solo casa':point(home),'Segna solo ospite':point(away),
      'Entrambe segnano':point(b),'Almeno 2 gol, una sola squadra segna':point(multi),
      'Casa 2+ gol, ospite 0':range(lo,hi),'Ospite 2+ gol, casa 0':range(awayLo,awayHi),
      '1-0':range(home-hi,home-lo),'0-1':range(away-awayHi,away-awayLo),
      '2-0 esatto':range(0,hi),'0-2 esatto':range(0,awayHi),
    }),null);
  }
}

/// Strict provider IDs and complementary prices from a single feed row/book.
/// Never combine books, timestamps, half-time, integer or handicap lines.
class IntermarketFeedParser {
  const IntermarketFeedParser();
  List<IntermarketSnapshot> parse({required Iterable<dynamic> rows,required int fixtureId,
    required DateTime now,required bool Function(String) allowsBookmaker}){
    final result=<IntermarketSnapshot>[];
    for(final row in rows){
      if(row is! Map)continue;
      final fixture=row['fixture'];
      if(fixture is! Map||int.tryParse(fixture['id'].toString())!=fixtureId)continue;
      final stamp=row['update']?.toString()??'';
      if(!RegExp(r'(Z|[+-]\d\d:\d\d)$',caseSensitive:false).hasMatch(stamp))continue;
      final at=DateTime.tryParse(stamp)?.toUtc();
      if(at==null||at.isAfter(now)||now.difference(at)>=const Duration(hours:4))continue;
      final books=row['bookmakers'];
      if(books is! List)continue;
      for(final book in books){
        if(book is! Map)continue;
        final id=int.tryParse(book['id'].toString())??0,name=book['name']?.toString().trim()??'';
        if(id<=0||name.isEmpty||!allowsBookmaker(name)||book['bets'] is! List)continue;
        final quotes=<IntermarketMarket,Map<bool,double>>{},conflicts=<IntermarketMarket>{};
        for(final bet in book['bets'] as List){
          if(bet is! Map||bet['values'] is! List)continue;
          final betId=int.tryParse(bet['id'].toString());
          final market=switch(betId){
            8=>IntermarketMarket.bothScore,5=>IntermarketMarket.over15,
            43||16=>IntermarketMarket.homeScores,44||17=>IntermarketMarket.awayScores,_=>null,
          };
          if(market==null)continue;
          // Collect both sides in a single market object; never combine aliases.
          final sides=<bool,double>{};
          for(final v in bet['values'] as List){
            if(v is! Map)continue;
            final label=(v['value']?.toString()??'').trim().toLowerCase().replaceAll(',','.').replaceAll(RegExp(r'\s+'),' ');
            final yesNo=betId==8||betId==43||betId==44;
            final line=betId==5?'1.5':'0.5';
            final positive=yesNo?label=='yes':label=='over $line';
            final negative=yesNo?label=='no':label=='under $line';
            if(!positive&&!negative)continue;
            final odd=double.tryParse(v['odd'].toString());
            if(odd==null||!odd.isFinite||odd<=1||odd>1000)continue;
            final prev=sides[positive];
            if(prev!=null&&(prev-odd).abs()>1e-8)conflicts.add(market);
            sides[positive]=odd;
          }
          if(sides.length!=2)continue;
          final old=quotes[market];
          if(old!=null&&(old[true]!=sides[true]||old[false]!=sides[false]))conflicts.add(market);
          quotes.putIfAbsent(market,()=>sides);
        }
        final pairs=<IntermarketMarket,IntermarketPair>{};
        for(final e in quotes.entries){
          if(conflicts.contains(e.key))continue;
          final pair=IntermarketPair(e.value[true]!,e.value[false]!);
          if(pair.valid)pairs[e.key]=pair;
        }
        final additional=parseIntermarketAdditional(book['bets'] as List);
        if(pairs.isNotEmpty||additional.isNotEmpty)result.add(IntermarketSnapshot(fixtureId:fixtureId,
          bookmakerId:id,bookmaker:name,updatedAt:at,pairs:pairs,additional:additional));
      }
    }
    final grouped=<String,IntermarketSnapshot>{},ambiguous=<String>{};
    for(final s in result){
      final key=s.bookmakerId.toString()+'|'+s.updatedAt.toIso8601String();
      final old=grouped[key];
      if(old!=null&&(old.pairs.length!=s.pairs.length||old.pairs.entries.any((e)=>
        s.pairs[e.key]?.yes!=e.value.yes||s.pairs[e.key]?.no!=e.value.no)||
        old.additional.length!=s.additional.length||old.additional.entries.any((e)=>s.additional[e.key]==null||!e.value.same(s.additional[e.key]!))))ambiguous.add(key);
      grouped.putIfAbsent(key,()=>s);
    }
    final clean=grouped.entries.where((e)=>!ambiguous.contains(e.key)).map((e)=>e.value).toList();
    clean.sort((a,b){
      final c=b.pairs.length.compareTo(a.pairs.length);
      if(c!=0)return c;
      final d=b.updatedAt.compareTo(a.updatedAt);
      return d!=0?d:a.bookmakerId.compareTo(b.bookmakerId);
    });
    return List.unmodifiable(clean);
  }
}
).firstMatch(value);
        if(m==null)continue;
        final n=int.parse(m[2]!);
        if(id==5&&n==1||id!=5&&(n==0||n>2))continue;
        final prefix=id==5?'':id==16?'CASA ':'OSPITE ';
        key='${prefix}O/U ${n}.5';order=['${prefix}OVER ${n}.5','${prefix}UNDER ${n}.5'];
        outcome=order[m[1]=='over'?0:1];
      }
      labels[key]=order;
      final row=rows.putIfAbsent(key,()=>{});
      if(row.containsKey(outcome)&&row[outcome]!=odd)bad.add(key);
      row[outcome]=odd;
    }
    for(final e in rows.entries){
      final order=labels[e.key]!;
      if(!order.every(e.value.containsKey))continue;
      final group=IntermarketQuoteGroup(order,[for(final name in order)e.value[name]!]);
      if(!group.valid)continue;
      final old=result[e.key];
      if(old!=null&&!old.same(group))bad.add(e.key);
      result.putIfAbsent(e.key,()=>group);
    }
  }
  result.removeWhere((k,v)=>bad.contains(k));
  return Map.unmodifiable(result);
}

class IntermarketSnapshot {
  final int fixtureId,bookmakerId;
  final String bookmaker;
  final DateTime updatedAt;
  final Map<IntermarketMarket,IntermarketPair> pairs;
  IntermarketSnapshot({required this.fixtureId,required this.bookmakerId,required this.bookmaker,
    required this.updatedAt,required Map<IntermarketMarket,IntermarketPair> pairs}):pairs=Map.unmodifiable(pairs);
  bool get complete=>IntermarketMarket.values.every((m)=>pairs[m]?.valid==true);
  bool usable({required int fixture,required DateTime kickoff,required DateTime now})=>
    fixtureId==fixture&&fixtureId>0&&bookmakerId>0&&bookmaker.trim().isNotEmpty&&
    now.isBefore(kickoff)&&!updatedAt.isAfter(now)&&updatedAt.isBefore(kickoff)&&
    now.difference(updatedAt)<const Duration(hours:4);
}
class IntermarketRange {
  final double lower,upper;
  const IntermarketRange(this.lower,this.upper);
}
class IntermarketStudy {
  final Map<IntermarketMarket,double> normalized;
  final Map<String,IntermarketRange> ranges;
  final String? unavailable;
  const IntermarketStudy(this.normalized,this.ranges,this.unavailable);
  bool get coherent=>unavailable==null;
}
class GoalVdLineIntermarket {
  static const version='B89_INTERMARKET_BOUNDS_V1';
  static const _eps=1e-8;
  const GoalVdLineIntermarket();
  /// Treat separately normalized prices as descriptive point constraints.
  /// Six exhaustive categories: 00, 10, 01, home>=2 only, away>=2 only, both.
  /// Sharp feasible ranges; do not manufacture a score distribution.
  IntermarketStudy analyze(IntermarketSnapshot s){
    final p=<IntermarketMarket,double>{for(final e in s.pairs.entries)
      if(e.value.valid)e.key:e.value.normalized};
    IntermarketStudy fail(String reason)=>IntermarketStudy(Map.unmodifiable(p),const {},reason);
    if(!s.complete)return fail('Coppie complementari mancanti o non valide.');
    final b=p[IntermarketMarket.bothScore]!,o=p[IntermarketMarket.over15]!,
      h=p[IntermarketMarket.homeScores]!,a=p[IntermarketMarket.awayScores]!;
    final zero=1-h-a+b,home=h-b,away=a-b,multi=o-b;
    if(zero< -_eps||home< -_eps||away< -_eps||multi< -_eps||multi>home+away+_eps)
      return fail('Vincoli normalizzati incompatibili. Possibile effetto di margini e arrotondamenti.');
    double clip(double x)=>x.clamp(0.0,1.0).toDouble();
    IntermarketRange range(double l,double u)=>IntermarketRange(clip(math.min(l,u)),clip(math.max(l,u)));
    IntermarketRange point(double x)=>range(x,x);
    final lo=math.max(0.0,multi-away),hi=math.min(home,multi);
    if(lo>hi+_eps)return fail('Vincoli incompatibili.');
    final awayLo=multi-hi,awayHi=multi-lo;
    return IntermarketStudy(Map.unmodifiable(p),Map.unmodifiable({
      '0-0':point(zero),'Segna solo casa':point(home),'Segna solo ospite':point(away),
      'Entrambe segnano':point(b),'Almeno 2 gol, una sola squadra segna':point(multi),
      'Casa 2+ gol, ospite 0':range(lo,hi),'Ospite 2+ gol, casa 0':range(awayLo,awayHi),
      '1-0':range(home-hi,home-lo),'0-1':range(away-awayHi,away-awayLo),
      '2-0 esatto':range(0,hi),'0-2 esatto':range(0,awayHi),
    }),null);
  }
}

/// Strict provider IDs and complementary prices from a single feed row/book.
/// Never combine books, timestamps, half-time, integer or handicap lines.
class IntermarketFeedParser {
  const IntermarketFeedParser();
  List<IntermarketSnapshot> parse({required Iterable<dynamic> rows,required int fixtureId,
    required DateTime now,required bool Function(String) allowsBookmaker}){
    final result=<IntermarketSnapshot>[];
    for(final row in rows){
      if(row is! Map)continue;
      final fixture=row['fixture'];
      if(fixture is! Map||int.tryParse(fixture['id'].toString())!=fixtureId)continue;
      final stamp=row['update']?.toString()??'';
      if(!RegExp(r'(Z|[+-]\d\d:\d\d)$',caseSensitive:false).hasMatch(stamp))continue;
      final at=DateTime.tryParse(stamp)?.toUtc();
      if(at==null||at.isAfter(now)||now.difference(at)>=const Duration(hours:4))continue;
      final books=row['bookmakers'];
      if(books is! List)continue;
      for(final book in books){
        if(book is! Map)continue;
        final id=int.tryParse(book['id'].toString())??0,name=book['name']?.toString().trim()??'';
        if(id<=0||name.isEmpty||!allowsBookmaker(name)||book['bets'] is! List)continue;
        final quotes=<IntermarketMarket,Map<bool,double>>{},conflicts=<IntermarketMarket>{};
        for(final bet in book['bets'] as List){
          if(bet is! Map||bet['values'] is! List)continue;
          final betId=int.tryParse(bet['id'].toString());
          final market=switch(betId){
            8=>IntermarketMarket.bothScore,5=>IntermarketMarket.over15,
            43||16=>IntermarketMarket.homeScores,44||17=>IntermarketMarket.awayScores,_=>null,
          };
          if(market==null)continue;
          // Collect both sides in a single market object; never combine aliases.
          final sides=<bool,double>{};
          for(final v in bet['values'] as List){
            if(v is! Map)continue;
            final label=(v['value']?.toString()??'').trim().toLowerCase().replaceAll(',','.').replaceAll(RegExp(r'\s+'),' ');
            final yesNo=betId==8||betId==43||betId==44;
            final line=betId==5?'1.5':'0.5';
            final positive=yesNo?label=='yes':label=='over $line';
            final negative=yesNo?label=='no':label=='under $line';
            if(!positive&&!negative)continue;
            final odd=double.tryParse(v['odd'].toString());
            if(odd==null||!odd.isFinite||odd<=1||odd>1000)continue;
            final prev=sides[positive];
            if(prev!=null&&(prev-odd).abs()>1e-8)conflicts.add(market);
            sides[positive]=odd;
          }
          if(sides.length!=2)continue;
          final old=quotes[market];
          if(old!=null&&(old[true]!=sides[true]||old[false]!=sides[false]))conflicts.add(market);
          quotes.putIfAbsent(market,()=>sides);
        }
        final pairs=<IntermarketMarket,IntermarketPair>{};
        for(final e in quotes.entries){
          if(conflicts.contains(e.key))continue;
          final pair=IntermarketPair(e.value[true]!,e.value[false]!);
          if(pair.valid)pairs[e.key]=pair;
        }
        if(pairs.isNotEmpty)result.add(IntermarketSnapshot(fixtureId:fixtureId,
          bookmakerId:id,bookmaker:name,updatedAt:at,pairs:pairs));
      }
    }
    final grouped=<String,IntermarketSnapshot>{},ambiguous=<String>{};
    for(final s in result){
      final key=s.bookmakerId.toString()+'|'+s.updatedAt.toIso8601String();
      final old=grouped[key];
      if(old!=null&&(old.pairs.length!=s.pairs.length||old.pairs.entries.any((e)=>
        s.pairs[e.key]?.yes!=e.value.yes||s.pairs[e.key]?.no!=e.value.no)))ambiguous.add(key);
      grouped.putIfAbsent(key,()=>s);
    }
    final clean=grouped.entries.where((e)=>!ambiguous.contains(e.key)).map((e)=>e.value).toList();
    clean.sort((a,b){
      final c=b.pairs.length.compareTo(a.pairs.length);
      if(c!=0)return c;
      final d=b.updatedAt.compareTo(a.updatedAt);
      return d!=0?d:a.bookmakerId.compareTo(b.bookmakerId);
    });
    return List.unmodifiable(clean);
  }
}
