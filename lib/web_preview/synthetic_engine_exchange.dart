import 'dart:convert';

/// W24B: closed, synthetic-only exchange format, with no transport or storage.
class SyntheticEngineExchange {
  static const schema = 'synthetic-four-core-v1';
  static const markets = <String>{
    '1','X','2','1X','X2','12','OVER 1.5','UNDER 1.5',
    'OVER 2.5','UNDER 2.5','GOAL','NO GOAL',
  };
  static const engines = <String>{'smartBet','diego','simulator','meta'};
  final int fixtureId;
  final DateTime asOf;
  final Map<String,Map<String,double>> values;
  const SyntheticEngineExchange._(this.fixtureId,this.asOf,this.values);
  bool get allowedForLiveSelection => false;
  bool get evidenceQualified => false;
  static bool _keys(Map map,Set<String> expected)=>
    map.length==expected.length&&map.keys.every(expected.contains);
  static bool _close(double a,double b)=>(a-b).abs()<=1e-8;
  static SyntheticEngineExchange decode(String json,{required int expectedFixtureId,required DateTime expectedAsOf}){
    if(json.length>24000)throw const FormatException('Oversized synthetic exchange');
    final raw=jsonDecode(json);
    if(raw is! Map||!_keys(raw,{'schema','source','fixtureId','asOf','simulatorInputSource','allowedForLiveSelection','evidenceQualified','values'})||
       raw['schema']!=schema||raw['source']!='synthetic-only'||
       raw['fixtureId'] is! int||raw['fixtureId']!=expectedFixtureId||
       !{900000001,900000002}.contains(expectedFixtureId)||
       raw['simulatorInputSource']!='diego'||raw['allowedForLiveSelection']!=false||
       raw['evidenceQualified']!=false)throw const FormatException('Invalid synthetic envelope');
    final stamp=raw['asOf'];
    final at=stamp is String?DateTime.tryParse(stamp):null;
    if(at==null||!at.isUtc||stamp!=at.toIso8601String()||
       at!=expectedAsOf.toUtc()||!at.isBefore(DateTime.utc(2030,1,2)))
      throw const FormatException('Invalid synthetic timestamp');
    final body=raw['values'];
    if(body is! Map||!_keys(body,engines))throw const FormatException('Invalid engine coverage');
    final result=<String,Map<String,double>>{};
    for(final engine in engines){
      final row=body[engine];
      if(row is! Map||!_keys(row,markets))throw const FormatException('Invalid market coverage');
      final values=<String,double>{};
      for(final market in markets){
        final p=row[market];
        if(p is! num||!p.isFinite||p<0||p>1)throw const FormatException('Invalid probability');
        values[market]=p.toDouble();
      }
      double v(String market)=>values[market]!;
      if(!_close(v('1')+v('X')+v('2'),1)||
         !_close(v('1X'),v('1')+v('X'))||
         !_close(v('X2'),v('X')+v('2'))||
         !_close(v('12'),v('1')+v('2'))||
         !_close(v('GOAL')+v('NO GOAL'),1)||
         !_close(v('OVER 1.5')+v('UNDER 1.5'),1)||
         !_close(v('OVER 2.5')+v('UNDER 2.5'),1)||
         v('OVER 2.5')>v('OVER 1.5')+1e-8)
        throw const FormatException('Inconsistent market probabilities');
      result[engine]=Map.unmodifiable(values);
    }
    for(final m in markets){
      if(!_close(result['meta']![m]!,result['smartBet']![m]!*.5+
          result['diego']![m]!*.375+result['simulator']![m]!*.125))
        throw const FormatException('Invalid dependent ensemble');
    }
    return SyntheticEngineExchange._(expectedFixtureId,at,Map.unmodifiable(result));
  }
}
