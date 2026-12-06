import 'goalvdline_four_engine_study.dart';

class GoalVdLineEngineCandidateReport {
  final String country,league,market;
  final int training,validation,trainingDays,validationDays;
  final List<double>? adjustments, baselineBrier, candidateBrier;
  const GoalVdLineEngineCandidateReport({
    required this.country, required this.league, required this.market,
    required this.training, required this.validation, required this.trainingDays,
    required this.validationDays, this.adjustments, this.baselineBrier,this.candidateBrier,
  });
  bool get enough => adjustments != null;
}

/// Fixed, versioned experiment on comparable B84 native snapshots.
/// Binary markets are assessed separately; these outputs are NOT a
/// coherent multiclass distribution and must never replace live values.
class GoalVdLineEngineCandidateCalibration {
  const GoalVdLineEngineCandidateCalibration();
  static const version='B85_BINARY_GAP_HOLDOUT_V1';
  static const minimumTraining=100,minimumValidation=50;
  static const minimumTrainingDays=30,minimumValidationDays=15;
  String _day(DateTime d)=>d.toUtc().toIso8601String().substring(0,10);

  List<GoalVdLineEngineCandidateReport> evaluate(
    Iterable<GoalVdLineFourEngineObservation> observations,{required DateTime asOf}) {
    final groups=< (String,String,String),List<GoalVdLineFourEngineObservation>>{};
    final seen=<String,GoalVdLineFourEngineObservation>{};
    final conflicts=<String>{};
    for(final r in observations){
      final s=r.snapshot;
      if(!s.valid || !r.knownAt.isAfter(s.kickoff) ||
          !r.knownAt.isBefore(asOf)) continue;
      final old=seen[s.key];
      if(old!=null && (old.hit!=r.hit || old.snapshot.kickoff!=s.kickoff ||
          old.snapshot.recordedAt!=s.recordedAt || old.knownAt!=r.knownAt ||
          old.snapshot.country!=s.country || old.snapshot.league!=s.league ||
          old.snapshot.simulatorSource!=s.simulatorSource ||
          [0,1,2,3].any((i)=>old.snapshot.probabilities[i]!=s.probabilities[i]))) {
        conflicts.add(s.key);
      }
      seen.putIfAbsent(s.key,()=>r);
    }
    for(final id in conflicts){seen.remove(id);}
    for(final r in seen.values){
      final s=r.snapshot;
      (groups[(s.country,s.league,s.market)]??=[]).add(r);
    }
    final reports=<GoalVdLineEngineCandidateReport>[];
    for(final e in groups.entries){
      final rows=e.value..sort((a,b)=>a.snapshot.kickoff.compareTo(b.snapshot.kickoff));
      final cutoff=rows[(rows.length*0.7).floor()].snapshot.kickoff;
      final test=rows.where((r)=>!r.snapshot.kickoff.isBefore(cutoff)).toList();
      final firstPrediction=test.map((r)=>r.snapshot.recordedAt)
        .reduce((a,b)=>a.isBefore(b)?a:b);
      final train=rows.where((r)=>r.snapshot.kickoff.isBefore(cutoff) &&
        r.knownAt.isBefore(firstPrediction)).toList();
      final trainDays=train.map((r)=>_day(r.snapshot.kickoff)).toSet().length;
      final testDays=test.map((r)=>_day(r.snapshot.kickoff)).toSet().length;
      final enough=train.length>=minimumTraining && test.length>=minimumValidation &&
        trainDays>=minimumTrainingDays && testDays>=minimumValidationDays;
      List<double>? adjustments,base,candidate;
      if(enough){
        final n=train.length;
        adjustments=List.generate(4,(i){
          final gap=train.fold<double>(0,(sum,r)=>sum+(r.hit?1.0:0.0)-r.snapshot.probabilities[i])/n;
          return (gap*n/(n+100)).clamp(-0.08,0.08).toDouble();
        });
        base=List.filled(4,0.0);candidate=List.filled(4,0.0);
        for(final r in test){
          for(var i=0;i<4;i++){
            final y=r.hit?1.0:0.0,p=r.snapshot.probabilities[i];
            final adjusted=(p+adjustments[i]).clamp(0.0,1.0).toDouble();
            base[i]+=(p-y)*(p-y)/test.length;
            candidate[i]+=(adjusted-y)*(adjusted-y)/test.length;
          }
        }
      }
      reports.add(GoalVdLineEngineCandidateReport(
        country:e.key.$1,league:e.key.$2,market:e.key.$3,
        training:train.length,validation:test.length,trainingDays:trainDays,
        validationDays:testDays,adjustments:adjustments,baselineBrier:base,candidateBrier:candidate));
    }
    return reports..sort((a,b)=>b.validation.compareTo(a.validation));
  }
}
