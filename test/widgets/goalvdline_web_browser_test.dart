import 'package:flutter/material.dart';
import 'package:smartbet_ai_new/web_preview/native_four_core_diagnostic.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/web_preview/goalvdline_web_preview.dart';

/// W28: actual Chrome Flutter widget-test runtime, NOT the served release
/// bundle, Safari acceptance, real feeds, or production authentication.
void main(){
  for(final size in [const Size(390,844),const Size(1280,900)]){
    testWidgets('W28 Chrome offline shell and operational gates ${size.width}',(tester)async{
      tester.view.physicalSize=size;
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const GoalVdLineWebPreview());
      Future<void> tap(Finder f)async{
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
        expect(tester.takeException(),isNull);
      }
      Future<void> nav(String name)async{
        if(size.width>=900){
          await tap(find.descendant(of:find.byType(NavigationRail),matching:find.text(name)));
        }else{
          await tap(find.byType(DrawerButton));
          await tap(find.descendant(of:find.byType(Drawer),matching:find.text(name)));
        }
      }
      await nav('Impostazioni');
      expect(find.text('Stato del progetto — W28'),findsOneWidget);
      expect(find.text('Area amministratore — non attiva'),findsOneWidget);
      expect(find.text('Prima della messa online'),findsOneWidget);
      await nav('Calendario');
      await tap(find.text('Città Nord – Valle Sud'));
      expect(find.text('Terna mancante: nessuna analisi.'),findsOneWidget);
      await nav('Sezioni app');
      await tap(find.text('Crea Schedina'));
      expect(find.text('Servizio non attivo'),findsOneWidget);
      await nav('Motori AI');
      expect(find.text('Integrazione reale non attiva'),findsOneWidget);
      await tap(find.byKey(const Key('native-core-check')));
      expect(find.byKey(const Key('native-smartbet-score')),findsOneWidget);
      expect(find.byKey(const Key('native-meta-check')),findsOneWidget);
      expect(find.text('Nucleo Meta: 12 mercati demo confrontati'),findsOneWidget);
      final packet=validateNativeFourCoreDiagnostic(runNativeFourCoreDiagnostic(reverse:false,asOf:DateTime.utc(2030,1,1)));
      final marketFinder=find.byKey(const Key('native-computed-market'));
      expect(marketFinder,findsOneWidget);
      expect(tester.widget<DropdownButton<String>>(marketFinder).items!.length,12);
      void verifyValues(String market){
        for(final e in const {'smartBet':'SmartBet','diego':'Diego','simulator':'Simulatore','meta':'Meta'}.entries){
          final text=tester.widget<Text>(find.byKey(ValueKey('native-computed-${e.key}')));
          expect(text.data,'${e.value} · ${(packet.values[e.key]![market]!*100).toStringAsFixed(1)}%');
        }
      }
      verifyValues('1');
      // Exercise the same selection callback without relying on menu placement.
      tester.widget<DropdownButton<String>>(marketFinder).onChanged!('OVER 2.5');
      await tester.pumpAndSettle();
      verifyValues('OVER 2.5');
      expect(find.byKey(const Key('native-computed-gap')),findsOneWidget);
      await nav('Storico');
      expect(find.text('Sincronizzazione reale disattivata'),findsOneWidget);
      expect(tester.takeException(),isNull);
    });
  }
}
