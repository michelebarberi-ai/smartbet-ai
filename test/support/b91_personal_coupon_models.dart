import 'dart:convert';

// W33B: exact B91 pure model excerpts, test-only. Storage class excluded.
String personalMarketKey(String market) {
  final key=market.trim().toUpperCase().replaceAll(RegExp(r'\s+'),' ');
  return switch(key){'GOL'=>'GOAL','NO GOL'=>'NO GOAL',_=>key};
}
String _sourceKey(String value)=>value.trim().toLowerCase().replaceAll(RegExp(r'\s+'),' ');

/// Additional observation of the original market, not another coupon leg.
class PersonalSourceEvidence {
  final String source, market;
  final DateTime capturedAt;
  final double? probability,odds;
  final String? bookmaker;
  const PersonalSourceEvidence({required this.source,required this.market,
    required this.capturedAt,this.probability,this.odds,this.bookmaker});
  factory PersonalSourceEvidence.fromSelection(PersonalSelection s)=>PersonalSourceEvidence(
    source:s.source,market:s.market,capturedAt:s.capturedAt,
    probability:s.probability,odds:s.odds,bookmaker:s.bookmaker);
  Map<String,dynamic> toJson()=>{'source':source,'market':market,
    'capturedAt':capturedAt.toUtc().toIso8601String(),'probability':probability,
    'odds':odds,'bookmaker':bookmaker};
  factory PersonalSourceEvidence.fromJson(Map<String,dynamic> j)=>PersonalSourceEvidence(
    source:j['source'] as String,market:j['market'] as String,
    capturedAt:DateTime.parse(j['capturedAt'] as String),
    probability:(j['probability'] as num?)?.toDouble(),odds:(j['odds'] as num?)?.toDouble(),
    bookmaker:j['bookmaker'] as String?);
}

/// Research-only observations, never a coupon leg or a sporting probability.
class PersonalResearchObservation {
  final String fixtureId,match,market,method,bookmaker,country,league;
  final DateTime kickoffAt,quotedAt;
  final double lower,upper;
  final int? samples,days;
  const PersonalResearchObservation({required this.fixtureId,required this.match,
    required this.market,required this.method,required this.bookmaker,required this.country,
    required this.league,required this.kickoffAt,required this.quotedAt,
    required this.lower,required this.upper,this.samples,this.days});
  bool get historical=>method=='Historical';
  bool get valid=>fixtureId.isNotEmpty&&int.tryParse(fixtureId)!=null&&int.parse(fixtureId)>0&&
    match.isNotEmpty&&market.isNotEmpty&&bookmaker.isNotEmpty&&
    lower.isFinite&&upper.isFinite&&lower>=0&&upper<=1&&lower<=upper&&quotedAt.isBefore(kickoffAt)&&
    (historical?(lower==upper&&samples!=null&&samples!>=100&&days!=null&&days!>=30&&days!<=samples!):
      method=='Intermarket'&&samples==null&&days==null);
  bool canSave(DateTime now)=>valid&&now.isBefore(kickoffAt)&&!quotedAt.isAfter(now)&&
    now.difference(quotedAt)<const Duration(hours:4);
  String get key=>jsonEncode([fixtureId,personalMarketKey(market),method,bookmaker.trim().toLowerCase()]);
  Map<String,dynamic> toJson()=>{'fixtureId':fixtureId,'match':match,'market':market,
    'method':method,'bookmaker':bookmaker,'country':country,'league':league,
    'kickoffAt':kickoffAt.toUtc().toIso8601String(),'quotedAt':quotedAt.toUtc().toIso8601String(),
    'lower':lower,'upper':upper,'samples':samples,'days':days};
  factory PersonalResearchObservation.fromJson(Map<String,dynamic> j)=>PersonalResearchObservation(
    fixtureId:j['fixtureId'] as String,match:j['match'] as String,market:j['market'] as String,
    method:j['method'] as String,bookmaker:j['bookmaker'] as String,country:j['country'] as String,
    league:j['league'] as String,kickoffAt:DateTime.parse(j['kickoffAt'] as String),
    quotedAt:DateTime.parse(j['quotedAt'] as String),lower:(j['lower'] as num).toDouble(),
    upper:(j['upper'] as num).toDouble(),samples:j['samples'] as int?,days:j['days'] as int?);
}

class PersonalCoupon {
  final String id;
  final String name;
  final List<PersonalSelection> selections;
  final List<PersonalResearchObservation> research;
  final Map<String,String> preferredMarkets;
  const PersonalCoupon({required this.id, required this.name, required this.selections,
    this.research=const [],this.preferredMarkets=const {}});
  /// A single saved proposal remains the legacy default. Multiple proposals
  /// require explicit choice. Research is never an active selection.
  PersonalSelection? chosenFor(String fixtureId){
    final picks=byFixture[fixtureId]??const <PersonalSelection>[];
    if(picks.length==1)return picks.single;
    final chosen=preferredMarkets[fixtureId];
    for(final p in picks){if(p.market==chosen)return p;}
    return null;
  }
  List<PersonalSelection> get activeSelections=>[
    for(final id in byFixture.keys)if(chosenFor(id) case final pick?)pick,
  ];
  bool get unresolvedChoices=>byFixture.keys.any((id)=>chosenFor(id)==null);
  Set<String> get allFixtureIds=>{...byFixture.keys,...research.map((r)=>r.fixtureId)};

  Map<String,List<PersonalSelection>> get byFixture {
    final groups=<String,List<PersonalSelection>>{};
    for(final pick in selections){(groups[pick.fixtureId]??=[]).add(pick);}
    return Map.unmodifiable(groups.map((id,picks)=>MapEntry(id,List<PersonalSelection>.unmodifiable(picks))));
  }

  PersonalCoupon copyWith({String? name, List<PersonalSelection>? selections,List<PersonalResearchObservation>? research,Map<String,String>? preferredMarkets}) =>
      PersonalCoupon(id: id, name: name ?? this.name,
          selections: selections ?? this.selections,research:research??this.research,
          preferredMarkets:preferredMarkets??this.preferredMarkets);

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name,
    'selections': selections.map((e) => e.toJson()).toList(),
    if(research.isNotEmpty)'research':research.map((e)=>e.toJson()).toList(),
    if(preferredMarkets.isNotEmpty)'preferredMarkets':preferredMarkets,
  };

  factory PersonalCoupon.fromJson(Map<String, dynamic> json) => PersonalCoupon(
    id: json['id'] as String,
    name: json['name'] as String,
    preferredMarkets:Map<String,String>.from((json['preferredMarkets'] as Map?)??const {}),
    research:((json['research'] as List?)??const []).map((e)=>PersonalResearchObservation.fromJson(Map<String,dynamic>.from(e as Map))).where((e)=>e.valid).toList(),
    selections: ((json['selections'] as List<dynamic>?) ?? [])
        .map((e) => PersonalSelection.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );
}

class PersonalSelection {
  final String fixtureId;
  final String match;
  final String market;
  final String source;
  final double? odds;
  /// Sporting probability on a 0-100 scale; not derived from bookmaker odds.
  final double? probability;
  /// Fixture metadata is snapshotted with each saved pick, without API calls.
  /// Nullable for coupons created before this schema extension.
  final String? country;
  final String? league;
  final DateTime? kickoffAt;
  final String? bookmaker;
  /// Null means the selected market is still the one initially saved.
  final String? chosenMarket;
  /// Independent top sporting pick, when the originating UI supplied it.
  final String? aiPrimaryMarket;
  final double? aiPrimaryProbability;
  /// Only from confirmed final fixture scores, not AI or user predictions.
  final int? verifiedHomeGoals;
  final int? verifiedAwayGoals;
  final DateTime? scoreVerifiedAt;
  final int? verifiedHomeAtHalfTime;
  final int? verifiedAwayAtHalfTime;
  final String? verifiedGoalTimelineJson;
  final DateTime capturedAt;
  final List<PersonalSourceEvidence> additionalSources;
  const PersonalSelection({required this.fixtureId, required this.match,
    required this.market, required this.source, required this.capturedAt,
    this.odds, this.probability, this.country, this.league, this.kickoffAt,
    this.bookmaker, this.chosenMarket, this.aiPrimaryMarket,
    this.aiPrimaryProbability, this.verifiedHomeGoals,
    this.verifiedAwayGoals, this.scoreVerifiedAt,
    this.verifiedHomeAtHalfTime, this.verifiedAwayAtHalfTime,
    this.verifiedGoalTimelineJson,this.additionalSources=const []});

  List<PersonalSourceEvidence> get sources=>List.unmodifiable([
    PersonalSourceEvidence.fromSelection(this),...additionalSources]);
  PersonalSelection withAdditionalSource(PersonalSourceEvidence evidence)=>PersonalSelection.fromJson({
    ...toJson(),'additionalSources':[...additionalSources.map((e)=>e.toJson()),evidence.toJson()],
  });

  String get currentMarket => chosenMarket ?? market;
  bool get editedByUser =>
      currentMarket.trim().toLowerCase() != market.trim().toLowerCase();
  double? get currentOdds => editedByUser ? null : odds;
  double? get currentProbability => editedByUser ? null : probability;

  PersonalSelection withChosenMarket(String newMarket) => PersonalSelection(
    fixtureId: fixtureId, match: match, market: market, source: source,
    capturedAt: capturedAt, odds: odds, probability: probability,
    country: country, league: league, kickoffAt: kickoffAt,
    bookmaker: bookmaker, chosenMarket: newMarket,
    aiPrimaryMarket: aiPrimaryMarket,
    aiPrimaryProbability: aiPrimaryProbability,
    verifiedHomeGoals: verifiedHomeGoals,
    verifiedAwayGoals: verifiedAwayGoals, scoreVerifiedAt: scoreVerifiedAt,
    verifiedHomeAtHalfTime: verifiedHomeAtHalfTime,
    verifiedAwayAtHalfTime: verifiedAwayAtHalfTime,
    verifiedGoalTimelineJson: verifiedGoalTimelineJson,
    additionalSources:additionalSources,
  );

  PersonalSelection withVerifiedScore(PersonalVerifiedScore score) =>
      PersonalSelection(
        additionalSources:additionalSources,
    fixtureId: fixtureId, match: match, market: market, source: source,
    capturedAt: capturedAt, odds: odds, probability: probability,
    country: country, league: league, kickoffAt: kickoffAt,
    bookmaker: bookmaker, chosenMarket: chosenMarket,
    aiPrimaryMarket: aiPrimaryMarket,
    aiPrimaryProbability: aiPrimaryProbability,
    verifiedGoalTimelineJson: score.goalTimelineJson ??
        ((score.homeGoals == verifiedHomeGoals && score.awayGoals == verifiedAwayGoals &&
          (score.homeAtHalfTime == null || score.homeAtHalfTime == verifiedHomeAtHalfTime) &&
          (score.awayAtHalfTime == null || score.awayAtHalfTime == verifiedAwayAtHalfTime))
            ? verifiedGoalTimelineJson : null),
    verifiedHomeGoals: score.homeGoals,
    verifiedAwayGoals: score.awayGoals, scoreVerifiedAt: score.verifiedAt,
    verifiedHomeAtHalfTime: score.homeAtHalfTime ??
        ((score.homeGoals == verifiedHomeGoals && score.awayGoals == verifiedAwayGoals)
            ? verifiedHomeAtHalfTime : null),
    verifiedAwayAtHalfTime: score.awayAtHalfTime ??
        ((score.homeGoals == verifiedHomeGoals && score.awayGoals == verifiedAwayGoals)
            ? verifiedAwayAtHalfTime : null),
  );

  Map<String, dynamic> toJson() => {
    'fixtureId': fixtureId, 'match': match, 'market': market,
    'source': source, 'odds': odds, 'probability': probability,
    if (country != null) 'country': country,
    if (league != null) 'league': league,
    if (kickoffAt != null) 'kickoffAt': kickoffAt!.toUtc().toIso8601String(),
    if (bookmaker != null) 'bookmaker': bookmaker,
    if (chosenMarket != null) 'chosenMarket': chosenMarket,
    if (aiPrimaryMarket != null) 'aiPrimaryMarket': aiPrimaryMarket,
    if (aiPrimaryProbability != null)
      'aiPrimaryProbability': aiPrimaryProbability,
    if (verifiedHomeGoals != null) 'verifiedHomeGoals': verifiedHomeGoals,
    if (verifiedAwayGoals != null) 'verifiedAwayGoals': verifiedAwayGoals,
    if (scoreVerifiedAt != null)
      'scoreVerifiedAt': scoreVerifiedAt!.toUtc().toIso8601String(),
    if (verifiedHomeAtHalfTime != null) 'verifiedHomeAtHalfTime': verifiedHomeAtHalfTime,
    if (verifiedAwayAtHalfTime != null) 'verifiedAwayAtHalfTime': verifiedAwayAtHalfTime,
    if (verifiedGoalTimelineJson != null) 'verifiedGoalTimelineJson': verifiedGoalTimelineJson,
    'capturedAt': capturedAt.toIso8601String(),
    if(additionalSources.isNotEmpty)'additionalSources':additionalSources.map((e)=>e.toJson()).toList(),
  };
  factory PersonalSelection.fromJson(Map<String, dynamic> json) =>
      PersonalSelection(
        fixtureId: json['fixtureId'] as String,
        match: json['match'] as String,
        market: json['market'] as String,
        source: json['source'] as String,
        odds: (json['odds'] as num?)?.toDouble(),
        probability: (json['probability'] as num?)?.toDouble(),
        country: json['country'] is String ? json['country'] as String : null,
        league: json['league'] is String ? json['league'] as String : null,
        kickoffAt: DateTime.tryParse(json['kickoffAt']?.toString() ?? ''),
        bookmaker: json['bookmaker'] is String
            ? json['bookmaker'] as String : null,
        chosenMarket: json['chosenMarket'] is String
            ? json['chosenMarket'] as String : null,
        aiPrimaryMarket: json['aiPrimaryMarket'] is String
            ? json['aiPrimaryMarket'] as String : null,
        aiPrimaryProbability: (json['aiPrimaryProbability'] as num?)?.toDouble(),
        verifiedHomeGoals: json['verifiedHomeGoals'] is int
            ? json['verifiedHomeGoals'] as int : null,
        verifiedAwayGoals: json['verifiedAwayGoals'] is int
            ? json['verifiedAwayGoals'] as int : null,
        scoreVerifiedAt: DateTime.tryParse(
            json['scoreVerifiedAt']?.toString() ?? ''),
        verifiedHomeAtHalfTime: json['verifiedHomeAtHalfTime'] is int
            ? json['verifiedHomeAtHalfTime'] as int : null,
        verifiedAwayAtHalfTime: json['verifiedAwayAtHalfTime'] is int
            ? json['verifiedAwayAtHalfTime'] as int : null,
        verifiedGoalTimelineJson: json['verifiedGoalTimelineJson'] is String
            ? json['verifiedGoalTimelineJson'] as String : null,
        capturedAt: DateTime.parse(json['capturedAt'] as String),
        additionalSources:List<PersonalSourceEvidence>.unmodifiable(((json['additionalSources'] as List?)??const []).map((e)=>PersonalSourceEvidence.fromJson(Map<String,dynamic>.from(e as Map)))),
      );
}

class PersonalVerifiedScore {
  final int homeGoals;
  final int awayGoals;
  final DateTime verifiedAt;
  final int? homeAtHalfTime;
  final int? awayAtHalfTime;
  final String? goalTimelineJson;

  const PersonalVerifiedScore({
    required this.homeGoals,
    required this.awayGoals,
    required this.verifiedAt,
    this.homeAtHalfTime,
    this.awayAtHalfTime,
    this.goalTimelineJson,
  });
}
