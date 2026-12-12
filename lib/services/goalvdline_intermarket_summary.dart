import 'dart:math' as math;
import 'goalvdline_intermarket.dart';

/// Descriptive presentation. No new probability model or engine selection.
class IntermarketFinding {
  final String market, explanation;
  final IntermarketRange range;
  const IntermarketFinding(this.market,this.range,this.explanation);
  double get width=>range.upper-range.lower;
  // Display threshold, not an accuracy/confidence threshold.
  bool get focused=>range.lower>1e-8&&width<=.15+1e-8;
}
class IntermarketDivergence {
  final String event,first,second;
  final double a,b;
  const IntermarketDivergence(this.event,this.first,this.second,this.a,this.b);
  double get gap=>(a-b).abs();
}
class IntermarketSummary {
  final Map<String,double> direct,identities;
  final List<IntermarketFinding> cross;
  final List<IntermarketDivergence> divergences;
  const IntermarketSummary(this.direct,this.identities,this.cross,this.divergences);
  List<IntermarketFinding> get focused=>cross.where((f)=>f.focused).toList()
    ..sort((a,b){
      final c=b.range.lower.compareTo(a.range.lower);
      return c!=0?c:a.width.compareTo(b.width);
    });
}
class IntermarketSourceSummary {
  final IntermarketSnapshot snapshot;
  final IntermarketSummary summary;
  final bool consistent;
  const IntermarketSourceSummary(this.snapshot,this.summary,this.consistent);
}
class IntermarketComparison {
  final String market;
  final double lower,upper;
  final List<String> sources;
  const IntermarketComparison(this.market,this.lower,this.upper,this.sources);
}
class GoalVdLineIntermarketSummary {
  const GoalVdLineIntermarketSummary();
  static const epsilon=1e-8;
  IntermarketSummary analyze(IntermarketSnapshot s,{required bool consistent,
      required Map<String,IntermarketRange> ranges}){
    final p=<String,double>{},identities=<String,double>{};
    final cross=<IntermarketFinding>[],divergences=<IntermarketDivergence>[];
    const labels={
      IntermarketMarket.bothScore:['GOAL','NO GOAL'],
      IntermarketMarket.over15:['OVER 1.5','UNDER 1.5'],
      IntermarketMarket.homeScores:['CASA SEGNA','CASA NON SEGNA'],
      IntermarketMarket.awayScores:['OSPITE SEGNA','OSPITE NON SEGNA'],
    };
    for(final e in s.pairs.entries){
      if(!e.value.valid)continue;
      final names=labels[e.key]!;
      p[names[0]]=e.value.normalized;p[names[1]]=1-e.value.normalized;
    }
    for(final g in s.additional.values){
      if(g.valid)p.addAll(g.normalized);
    }
    if(p.containsKey('1')&&p.containsKey('X')&&p.containsKey('2')){
      identities['1X']=1-p['2']!;identities['X2']=1-p['1']!;identities['12']=1-p['X']!;
    }
    if(p.containsKey('UNDER 0.5'))identities['0-0']=p['UNDER 0.5']!;
    void compare(String name,String aLabel,double? a,String bLabel,double? b){
      if(a==null||b==null||(a-b).abs()<=epsilon)return;
      divergences.add(IntermarketDivergence(name,aLabel,bLabel,a,b));
    }
    final minusWin=p['HCP EURO CASA -1 1'],minusDraw=p['HCP EURO CASA -1 X'];
    if(minusWin!=null&&minusDraw!=null){
      compare('Vittoria casa','1X2: 1',p['1'],'Handicap casa -1: 1 + X',minusWin+minusDraw);
    }
    final plusAway=p['HCP EURO CASA 1 2'],plusDraw=p['HCP EURO CASA 1 X'];
    if(plusAway!=null&&plusDraw!=null){
      compare('Vittoria ospite','1X2: 2',p['2'],'Handicap casa +1: X + 2',plusAway+plusDraw);
    }
    void difference(String name,String a,String b){
      final x=p[a],y=p[b];
      if(x==null||y==null)return;
      if(x+epsilon<y)compare(name,a,x,b,y);
      if(!consistent||x+epsilon<y)return;
      final v=(x-y).clamp(0,1).toDouble();
      final outer=ranges[name];
      if(outer!=null&&(v<outer.lower-epsilon||v>outer.upper+epsilon))return;
      cross.add(IntermarketFinding(name,IntermarketRange(v,v),a+' meno '+b));
    }
    difference('Almeno 2 gol, una sola squadra segna','OVER 1.5','GOAL');
    difference('Segna solo casa','CASA SEGNA','GOAL');
    difference('Segna solo ospite','OSPITE SEGNA','GOAL');
    difference('MULTIGOL 1-3','OVER 0.5','OVER 3.5');
    difference('MULTIGOL 2-4','OVER 1.5','OVER 4.5');
    void bounded(List<String> names,String a,String b){
      if(!consistent||!p.containsKey(a)||!p.containsKey(b))return;
      for(final name in names){
        final r=ranges[name];
        if(r!=null&&r.lower>=0&&r.upper<=1&&r.lower<=r.upper)
          cross.add(IntermarketFinding(name,r,a+' e '+b+'; altri vincoli se presenti'));
      }
    }
    bounded(['Casa 2+ gol, ospite 0','Ospite 2+ gol, casa 0'],'GOAL','OVER 1.5');
    bounded(['GOAL + OVER 2.5','NO GOAL + UNDER 2.5'],'GOAL','OVER 2.5');
    return IntermarketSummary(Map.unmodifiable(p),Map.unmodifiable(identities),
      List.unmodifiable(cross),List.unmodifiable(divergences));
  }
  /// One actual snapshot per bookmaker. No pooled constraints or average.
  List<IntermarketSourceSummary> latest(Iterable<IntermarketSourceSummary> rows){
    final list=rows.toList();
    // Never compare quotes from different fixtures.
    if(list.map((r)=>r.snapshot.fixtureId).toSet().length>1)return const [];
    final byBook=<int,IntermarketSourceSummary>{};
    final conflicts=<int>{};
    bool same(IntermarketSnapshot a,IntermarketSnapshot b)=>
      a.bookmaker==b.bookmaker&&a.pairs.length==b.pairs.length&&
      a.pairs.entries.every((e)=>b.pairs[e.key]?.yes==e.value.yes&&
        b.pairs[e.key]?.no==e.value.no)&&
      a.additional.length==b.additional.length&&a.additional.entries.every((e){
        final g=b.additional[e.key];return g!=null&&e.value.same(g);
      });
    for(final row in list){
      final s=row.snapshot;
      if(s.fixtureId<=0||s.bookmakerId<=0||s.bookmaker.trim().isEmpty)continue;
      final old=byBook[s.bookmakerId];
      if(old==null||s.updatedAt.isAfter(old.snapshot.updatedAt)){
        byBook[s.bookmakerId]=row;
        conflicts.remove(s.bookmakerId);
      }else if(s.updatedAt==old.snapshot.updatedAt&&
          (!same(s,old.snapshot)||row.consistent!=old.consistent)){
        conflicts.add(s.bookmakerId);
      }
    }
    return List.unmodifiable(byBook.entries.where((e)=>!conflicts.contains(e.key))
      .map((e)=>e.value));
  }
  List<IntermarketComparison> compareSources(Iterable<IntermarketSourceSummary> rows,{required bool cross}){
    final groups=<String,List<String>>{};
    final lows=<String,double>{},highs=<String,double>{};
    for(final source in latest(rows)){
      if(cross&&!source.consistent)continue;
      final findings=cross?source.summary.focused:[
        for(final e in source.summary.direct.entries)IntermarketFinding(e.key,IntermarketRange(e.value,e.value),''),
      ];
      for(final f in findings){
        final names=groups.putIfAbsent(f.market,()=>[]);
        names.add(source.snapshot.bookmaker+' #'+source.snapshot.bookmakerId.toString());
        lows[f.market]=math.min(lows[f.market]??1.0,f.range.lower);
        highs[f.market]=math.max(highs[f.market]??0.0,f.range.upper);
      }
    }
    final result=[for(final e in groups.entries)if(e.value.length>=2)
      IntermarketComparison(e.key,lows[e.key]!,highs[e.key]!,List.unmodifiable(e.value))];
    result.sort((a,b)=>b.lower.compareTo(a.lower));
    return result;
  }
}
