import 'package:shared_preferences/shared_preferences.dart';
import 'football_api_service.dart';
import 'api_rate_limiter.dart';
import 'goalvdline_quote_lab_monitor.dart';

typedef QuoteLabResultsFetcher=Future<List<dynamic>> Function(List<int> ids);

/// Only one bounded fetch per refresh; cooldown shared across screen visits.
/// Rotate pending fixtures so an unreturned fixture cannot starve the rest.
class GoalVdLineQuoteLabMonitorResolver {
  static const lastAttemptKey='goalvdline_quote_lab_monitor_attempt_v1';
  static const cursorKey='goalvdline_quote_lab_monitor_cursor_v1';
  static bool _running=false;
  final GoalVdLineQuoteLabMonitor monitor;
  final QuoteLabResultsFetcher fetch;
  final bool Function() coolingDown;
  GoalVdLineQuoteLabMonitorResolver({GoalVdLineQuoteLabMonitor? monitor,
    QuoteLabResultsFetcher? fetch,bool Function()? coolingDown})
    :monitor=monitor??GoalVdLineQuoteLabMonitor.instance,
     fetch=fetch??FootballApiService().getFixtureDetailsByIds,
     coolingDown=coolingDown??(()=>ApiRateLimiter.isCoolingDown);
  Future<String> refresh({DateTime? now})async{
    if(_running)return 'Verifica già in corso.';
    _running=true;
    try{
      if(!await monitor.enabled())return 'Monitoraggio disattivato.';
      final at=(now??DateTime.now()).toUtc();
      final pending=(await monitor.read()).where((r)=>r.outcome==null&&
        at.difference(r.kickoff)>=const Duration(hours:4)).toList()
        ..sort((a,b)=>a.fixtureId.compareTo(b.fixtureId));
      if(pending.isEmpty)return 'Nessun risultato da verificare per ora.';
      final prefs=await SharedPreferences.getInstance();
      final last=DateTime.tryParse(prefs.getString(lastAttemptKey)??'');
      if(coolingDown()||(last!=null&&at.difference(last)<const Duration(minutes:15)))
        return 'Verifica temporaneamente in pausa (protezione richieste API).';
      final cursor=prefs.getInt(cursorKey)??0;
      final ordered=[...pending.where((r)=>r.fixtureId>cursor),...pending.where((r)=>r.fixtureId<=cursor)];
      final ids=ordered.take(20).map((r)=>r.fixtureId).toList();
      if(!await prefs.setString(lastAttemptKey,at.toIso8601String())||
        !await prefs.setInt(cursorKey,ids.last))return 'Impossibile salvare lo stato verifica.';
      final payload=await fetch(ids);
      final filtered=payload.where((p)=>p is Map&&p['fixture'] is Map&&ids.contains((p['fixture'] as Map)['id']));
      final count=await monitor.settle(filtered,at:now==null?DateTime.now():at);
      return 'Verificati $count risultati su ${ids.length} partite richieste.';
    }catch(_){return 'Risultati non disponibili; nessuna stima sostitutiva.';}
    finally{_running=false;}
  }
}
