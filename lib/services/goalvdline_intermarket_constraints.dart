import 'dart:math' as math;
import 'goalvdline_intermarket.dart';

class IntermarketExpandedStudy{
  final Map<String,IntermarketRange> ranges;
  final int inputs;
  final String? unavailable;
  final bool marginEnvelope;
  const IntermarketExpandedStudy(this.ranges,this.inputs,this.unavailable,{this.marginEnvelope=false});
}

/// Necessary outer bounds, not a fitted model or global feasibility proof.
/// Scores 0..11 are representatives for events limited to totals <=4,
/// exact scores <=4, and signed handicap differences -5..5. For larger
/// scores every event pattern is represented by clipping the smaller
/// high count to 5 and preserving difference up to magnitude 6.
class GoalVdLineIntermarketConstraints{
  static const version='B91_INTERMARKET_MARGIN_ENVELOPE_V3';
  static const eps=1e-8;
  const GoalVdLineIntermarketConstraints();
  static final _all=(BigInt.one<<144)-BigInt.one;
  static BigInt _mask(bool Function(int,int) test){
    var m=BigInt.zero;
    for(var h=0;h<=11;h++)for(var a=0;a<=11;a++){
      if(test(h,a))m|=BigInt.one<<(h*12+a);
    }
    return m;
  }
  static final _events=<String,BigInt>{
    '1':_mask((h,a)=>h>a),'X':_mask((h,a)=>h==a),'2':_mask((h,a)=>h<a),
    'GOAL':_mask((h,a)=>h>0&&a>0),'NO GOAL':_mask((h,a)=>h==0||a==0),
    'CASA SEGNA':_mask((h,a)=>h>0),'CASA NON SEGNA':_mask((h,a)=>h==0),
    'OSPITE SEGNA':_mask((h,a)=>a>0),'OSPITE NON SEGNA':_mask((h,a)=>a==0),
    for(var n=0;n<=4;n++)...{
      'OVER ${n}.5':_mask((h,a)=>h+a>n),'UNDER ${n}.5':_mask((h,a)=>h+a<=n),
    },
    for(var n=1;n<=2;n++)...{
      'CASA OVER ${n}.5':_mask((h,a)=>h>n),'CASA UNDER ${n}.5':_mask((h,a)=>h<=n),
      'OSPITE OVER ${n}.5':_mask((h,a)=>a>n),'OSPITE UNDER ${n}.5':_mask((h,a)=>a<=n),
    },
    '1X':_mask((h,a)=>h>=a),'X2':_mask((h,a)=>h<=a),'12':_mask((h,a)=>h!=a),
    'Segna solo casa':_mask((h,a)=>h>0&&a==0),'Segna solo ospite':_mask((h,a)=>h==0&&a>0),
    'Casa 2+ gol, ospite 0':_mask((h,a)=>h>=2&&a==0),
    'Ospite 2+ gol, casa 0':_mask((h,a)=>a>=2&&h==0),
    'Almeno 2 gol, una sola squadra segna':_mask((h,a)=>(h>=2&&a==0)||(a>=2&&h==0)),
    'GOAL + OVER 2.5':_mask((h,a)=>h>0&&a>0&&h+a>=3),
    'NO GOAL + UNDER 2.5':_mask((h,a)=>(h==0||a==0)&&h+a<=2),
    'MULTIGOL 1-3':_mask((h,a)=>h+a>=1&&h+a<=3),
    'MULTIGOL 2-4':_mask((h,a)=>h+a>=2&&h+a<=4),
    for(var h=0;h<=4;h++)for(var a=0;a<=4;a++)'${h}-${a}':_mask((x,y)=>x==h&&y==a),
    for(var n=-5;n<=5;n++)...{
      'HCP EURO CASA ${n} 1':_mask((h,a)=>h+n>a),
      'HCP EURO CASA ${n} X':_mask((h,a)=>h+n==a),
      'HCP EURO CASA ${n} 2':_mask((h,a)=>h+n<a),
    },
  };
  static const targets=['1','X','2','1X','X2','12','OVER 2.5','UNDER 2.5','GOAL','NO GOAL',
    'Segna solo casa','Segna solo ospite','Casa 2+ gol, ospite 0','Ospite 2+ gol, casa 0',
    'Almeno 2 gol, una sola squadra segna','GOAL + OVER 2.5','NO GOAL + UNDER 2.5',
    'MULTIGOL 1-3','MULTIGOL 2-4','0-0','1-0','0-1','1-1','2-0','0-2','2-1','1-2','2-2','3-0','0-3'];
  bool subset(BigInt a,BigInt b)=>(a&b)==a;
  /// The optional envelope assumes each outcome has non-negative additive
  /// bookmaker margin: max(0, 1-sum(other implied prices)) <= p <= 1/odds.
  /// This is a sensitivity assumption, not calibrated uncertainty. Keep the
  /// exact proportional-normalization mode for reproducible diagnostics.
  IntermarketExpandedStudy analyze(IntermarketSnapshot s,{bool marginEnvelope=false}){
    final p=<String,IntermarketRange>{};
    bool duplicateConflict=false;
    void addGroup(List<String> labels,List<double> odds){
      final sum=odds.fold<double>(0,(a,b)=>a+1/b);
      for(var i=0;i<labels.length;i++){
        final name=labels[i];
        if(!_events.containsKey(name))continue;
        final implied=1/odds[i],normalized=implied/sum;
        final lo=marginEnvelope?math.max(0.0,1-(sum-implied)):normalized;
        final hi=marginEnvelope?math.min(1.0,implied):normalized;
        final old=p[name];
        final lower=math.max(old?.lower??0.0,lo),upper=math.min(old?.upper??1.0,hi);
        if(lower>upper+eps){duplicateConflict=true;continue;}
        p[name]=IntermarketRange(math.min(lower,upper),upper);
      }
    }
    const names={
      IntermarketMarket.bothScore:['GOAL','NO GOAL'],
      IntermarketMarket.over15:['OVER 1.5','UNDER 1.5'],
      IntermarketMarket.homeScores:['CASA SEGNA','CASA NON SEGNA'],
      IntermarketMarket.awayScores:['OSPITE SEGNA','OSPITE NON SEGNA'],
    };
    for(final e in s.pairs.entries){
      if(!e.value.valid)continue;
      final pair=names[e.key]!;
      addGroup(pair,[e.value.yes,e.value.no]);
    }
    for(final g in s.additional.values){
      if(!g.valid)continue;
      addGroup(g.outcomes,g.odds);
    }
    if(duplicateConflict)return IntermarketExpandedStudy({},p.length,'Vincoli discordanti.',marginEnvelope:marginEnvelope);
    if(p.isEmpty)return IntermarketExpandedStudy({},0,'Nessun vincolo disponibile.',marginEnvelope:marginEnvelope);
    final bounds=<BigInt,IntermarketRange>{};
    bool conflict=false;
    void tighten(BigInt m,double l,double u){
      final old=bounds[m]??const IntermarketRange(0,1);
      final lo=math.max(old.lower,l),hi=math.min(old.upper,u);
      if(lo>hi+eps){conflict=true;return;}
      bounds[m]=IntermarketRange(math.min(lo,hi).clamp(0,1).toDouble(),hi.clamp(0,1).toDouble());
    }
    tighten(BigInt.zero,0,0);tighten(_all,1,1);
    for(final e in p.entries)tighten(_events[e.key]!,e.value.lower,e.value.upper);
    final targetNames={...targets,...p.keys,for(var h=0;h<=4;h++)for(var a=0;a<=4;a++)'$h-$a'};
    final masks=targetNames.map((name)=>_events[name]!).toSet().toList();
    // Two bounded passes of inclusion and Frechet inequalities.
    for(var pass=0;pass<2&&!conflict;pass++){
      final known=bounds.entries.where((e)=>e.value.lower>eps||e.value.upper<1-eps).toList();
      final derived=<BigInt,IntermarketRange>{};
      void add(BigInt m,double l,double u){
        final prev=derived[m]??const IntermarketRange(0,1);
        derived[m]=IntermarketRange(math.max(prev.lower,l),math.min(prev.upper,u));
      }
      for(final e in known){add(e.key,e.value.lower,e.value.upper);
        add(_all^e.key,1-e.value.upper,1-e.value.lower);}
      for(var i=0;i<known.length;i++)for(var j=i+1;j<known.length;j++){
        final a=known[i],b=known[j],x=a.value,y=b.value;
        final inter=a.key&b.key,union=a.key|b.key;
        add(inter,math.max(0.0,x.lower+y.lower-1),math.min(x.upper,y.upper));
        add(union,inter==BigInt.zero?x.lower+y.lower:math.max(x.lower,y.lower),math.min(1.0,x.upper+y.upper));
        add(a.key&(_all^b.key),math.max(0.0,x.lower-y.upper),
          subset(b.key,a.key)?x.upper-y.lower:math.min(x.upper,1-y.lower));
        add(b.key&(_all^a.key),math.max(0.0,y.lower-x.upper),
          subset(a.key,b.key)?y.upper-x.lower:math.min(y.upper,1-x.lower));
      }
      for(final e in derived.entries){
        if(e.value.lower>e.value.upper+eps){conflict=true;break;}
        for(final m in masks){
          if(subset(e.key,m))tighten(m,e.value.lower,1);
          if(subset(m,e.key))tighten(m,0,e.value.upper);
        }
      }
    }
    if(conflict)return IntermarketExpandedStudy({},p.length,marginEnvelope?'Contraddizione anche considerando il margine; nessun intervallo esteso.':'Contraddizione rilevata nei vincoli normalizzati; nessun intervallo esteso.',marginEnvelope:marginEnvelope);
    final result=<String,IntermarketRange>{};
    for(final name in targetNames){
      if(p.containsKey(name))continue;
      final r=bounds[_events[name]]??const IntermarketRange(0,1);
      if(r.lower>eps||r.upper<1-eps)result[name]=r;
    }
    return IntermarketExpandedStudy(Map.unmodifiable(result),p.length,null,marginEnvelope:marginEnvelope);
  }
}
