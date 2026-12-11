import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/personal_coupon_store.dart' as legacy;
import 'package:smartbet_ai_new/web_preview/preview_archive.dart';
import '../support/b91_personal_coupon_models.dart' as mobile;

void main(){
  test('W33B B91 pure schema retains all fictional coupon fields; old model loses fields',(){
    final capture=DateTime.utc(2030,1,1,10);
    final kickoff=DateTime.utc(2030,1,1,15);
    final first=mobile.PersonalSelection(fixtureId:'900000001',match:'Demo A – Demo B',
      market:'GOAL',source:'Fictional source A',capturedAt:capture,
      odds:1.9,probability:62,country:'Demo country',league:'Demo league',
      kickoffAt:kickoff,bookmaker:'Demo bookmaker',chosenMarket:'OVER 2.5',
      aiPrimaryMarket:'GOAL',aiPrimaryProbability:62,
      verifiedHomeGoals:2,verifiedAwayGoals:1,scoreVerifiedAt:DateTime.utc(2030,1,1,18),
      verifiedHomeAtHalfTime:1,verifiedAwayAtHalfTime:0,
      additionalSources:[mobile.PersonalSourceEvidence(source:'Fictional source B',
        market:'GOL',capturedAt:capture,probability:60,odds:1.91)]);
    final alternative=mobile.PersonalSelection(fixtureId:'900000001',match:'Demo A – Demo B',
      market:'1X',source:'Fictional source A',capturedAt:capture,kickoffAt:kickoff);
    final historical=mobile.PersonalResearchObservation(fixtureId:'900000001',
      match:'Demo A – Demo B',market:'1',method:'Historical',bookmaker:'Demo bookmaker',
      country:'Demo country',league:'Demo league',kickoffAt:kickoff,quotedAt:capture,
      lower:.5,upper:.5,samples:120,days:40);
    final intermarket=mobile.PersonalResearchObservation(fixtureId:'900000001',
      match:'Demo A – Demo B',market:'GOAL',method:'Intermarket',bookmaker:'Demo bookmaker',
      country:'Demo country',league:'Demo league',kickoffAt:kickoff,quotedAt:capture,
      lower:.3,upper:.6);
    final coupon=mobile.PersonalCoupon(id:'900000000000001',name:'Fictional mobile coupon',
      selections:[first,alternative],research:[historical,intermarket],
      preferredMarkets:{'900000001':'GOAL'});
    final raw=jsonEncode([coupon.toJson()]);
    final decoded=(jsonDecode(raw) as List).single as Map<String,dynamic>;
    final restored=mobile.PersonalCoupon.fromJson(decoded);
    expect(jsonEncode([restored.toJson()]),raw);
    expect(restored.byFixture.length,1);
    expect(restored.selections.length,2);
    expect(restored.activeSelections.length,1);
    expect(restored.unresolvedChoices,isFalse);
    final chosen=restored.activeSelections.single;
    expect(chosen.market,'GOAL');
    expect(chosen.currentMarket,'OVER 2.5');
    expect(chosen.currentOdds,isNull);
    expect(chosen.currentProbability,isNull);
    expect(chosen.odds,1.9);
    expect(chosen.probability,62);
    expect(chosen.sources.length,2);
    expect(chosen.verifiedHomeGoals,2);
    expect(chosen.verifiedHomeAtHalfTime,1);
    expect(restored.research.length,2);
    expect(restored.research.first.historical,isTrue);
    expect(restored.research.last.historical,isFalse);
    expect(restored.copyWith(preferredMarkets:{}).unresolvedChoices,isTrue);
    expect(mobile.personalMarketKey(' gol '),'GOAL');
    final old=legacy.PersonalCoupon.fromJson(decoded).toJson();
    expect(old.containsKey('research'),isFalse);
    expect(old.containsKey('preferredMarkets'),isFalse);
    expect((old['selections'] as List).first.containsKey('additionalSources'),isFalse);
    final demo=DemoPersonalArchive();
    final before=demo.exportBackup();
    expect(demo.restoreBackup(raw,confirmed:true),isFalse);
    expect(demo.exportBackup(),before);
  });
  test('W33B legacy missing metadata remains missing in B91 model',(){
    final restored=mobile.PersonalSelection.fromJson({
      'fixtureId':'900000002','match':'Demo C – Demo D','market':'X',
      'source':'Fictional legacy source','capturedAt':'2030-01-01T10:00:00Z',
      'odds':null,'probability':null,
    });
    expect(restored.kickoffAt,isNull);
    expect(restored.country,isNull);
    expect(restored.league,isNull);
    expect(restored.currentOdds,isNull);
    expect(restored.currentProbability,isNull);
    expect(restored.verifiedHomeGoals,isNull);
    expect(restored.additionalSources,isEmpty);
  });
}
