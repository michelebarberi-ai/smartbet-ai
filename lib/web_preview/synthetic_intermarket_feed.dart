import 'native_research/goalvdline_intermarket.dart';

/// W31B: local test boundary for the original B91 feed parser.
/// Only the fictional fixture/bookmaker IDs are admitted. No provider
/// connection, rights assertion, production input, or historical inference.
IntermarketSnapshot parseSyntheticIntermarketSnapshot({
  required Iterable<dynamic> rows,
  required int fixtureId,
  required int bookmakerId,
  required String bookmaker,
  required DateTime kickoff,
  required DateTime now,
}){
  if(fixtureId!=900000001||bookmakerId!=900000001||bookmaker!='Fonte demo'||
      !kickoff.isUtc||!now.isUtc||!now.isBefore(kickoff)){
    throw const FormatException('Synthetic identity or time invalid');
  }
  final snapshots=const IntermarketFeedParser().parse(rows:rows,
    fixtureId:fixtureId,now:now,allowsBookmaker:(name)=>name==bookmaker);
  final matching=snapshots.where((s)=>s.bookmakerId==bookmakerId&&
    s.bookmaker==bookmaker).toList(growable:false);
  // No joining partial books or timestamps and no fallback to older rows.
  if(matching.length!=1||!matching.single.complete||
      !matching.single.usable(fixture:fixtureId,kickoff:kickoff,now:now)){
    throw const FormatException('Incomplete or ambiguous synthetic snapshot');
  }
  return matching.single;
}

/// Provider-shaped fixture used only by the independent diagnostic and tests.
Map<String,dynamic> syntheticIntermarketFeedRow({bool incompatible=false}){
  Map<String,dynamic> bet(int id,String positive,String negative,double p)=>{
    'id':id,'values':<Map<String,dynamic>>[
      {'value':positive,'odd':(1/p).toString()},
      {'value':negative,'odd':(1/(1-p)).toString()},
    ],
  };
  return {
    'fixture':{'id':900000001},'update':'2025-01-01T10:00:00Z',
    'bookmakers':[
      {'id':900000001,'name':'Fonte demo','bets':[
        bet(8,'Yes','No',incompatible ? 0.8 : 0.4),
        bet(5,'Over 1.5','Under 1.5',.6),
        bet(43,'Yes','No',.65),
        bet(44,'Yes','No',.55),
      ]},
    ],
  };
}
