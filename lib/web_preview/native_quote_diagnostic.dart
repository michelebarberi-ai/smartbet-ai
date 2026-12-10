import '../services/goalvdline_quote_lab.dart';
import 'native_research/goalvdline_intermarket.dart';
import 'native_research/goalvdline_intermarket_constraints.dart';
import 'native_research/goalvdline_intermarket_summary.dart';

/// Fixed fictional inputs. Never connects to a provider, archive or AI engine.
QuoteLabEstimate runHistoricalDiagnostic({bool insufficient=false}){
  const odds=QuoteLabOdds(2.10,3.30,3.60);
  final start=DateTime.utc(2025,1,1,12);
  final history=List.generate(insufficient?60:120,(i){
    final kickoff=start.add(Duration(days:i~/3));
    return QuoteLabSample(id:'demo-history-$i',bookmaker:'Fonte demo',phase:'prematch',
      kickoff:kickoff,quotedAt:kickoff.subtract(const Duration(hours:1)),
      knownAt:kickoff.add(const Duration(hours:3)),odds:odds,outcome:i%3);
  });
  return const GoalVdLineQuoteLab().estimate(odds:odds,history:history,
    bookmaker:'Fonte demo',phase:'prematch',asOf:DateTime.utc(2025,3,1));
}
class NativeIntermarketDiagnostic{
  final IntermarketStudy base;
  final IntermarketExpandedStudy expanded;
  final IntermarketSummary summary;
  const NativeIntermarketDiagnostic(this.base,this.expanded,this.summary);
}
NativeIntermarketDiagnostic runIntermarketDiagnostic({bool incompatible=false}){
  // Coherent abstract event frequencies converted to fictional complementary prices.
  IntermarketPair pair(double p)=>IntermarketPair(1/p,1/(1-p));
  final snapshot=IntermarketSnapshot(fixtureId:900000001,bookmakerId:900000001,
    bookmaker:'Fonte demo',updatedAt:DateTime.utc(2025,1,1,10),
    pairs:{
      IntermarketMarket.bothScore:pair(incompatible ? .8 : .4),
      IntermarketMarket.over15:pair(.6),
      IntermarketMarket.homeScores:pair(.65),
      IntermarketMarket.awayScores:pair(.55),
    });
  if(!snapshot.usable(fixture:900000001,kickoff:DateTime.utc(2025,1,1,15),
    now:DateTime.utc(2025,1,1,11)))throw StateError('Snapshot demo non valido');
  final base=const GoalVdLineIntermarket().analyze(snapshot);
  final expanded=const GoalVdLineIntermarketConstraints().analyze(snapshot);
  final ranges={...base.ranges,...expanded.ranges};
  final summary=const GoalVdLineIntermarketSummary().analyze(snapshot,
    consistent:base.coherent&&expanded.unavailable==null,ranges:ranges);
  return NativeIntermarketDiagnostic(base,expanded,summary);
}
