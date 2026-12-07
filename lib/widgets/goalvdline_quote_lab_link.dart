import 'package:flutter/material.dart';
import '../models/match_model.dart';
import '../services/goalvdline_quote_lab_cached_input.dart';
import '../screens/goalvdline_quote_lab_screen.dart';
import '../screens/goalvdline_quote_lab_calendar_screen.dart';

class GoalVdLineQuoteLabLink extends StatelessWidget {
  final MatchModel match;
  final bool italianBookmakerOnly;
  const GoalVdLineQuoteLabLink({super.key,required this.match,required this.italianBookmakerOnly});
  @override
  Widget build(BuildContext context){
    final input=GoalVdLineQuoteLabCachedInput.fromCache(match,
      italianBookmakerOnly:italianBookmakerOnly);
    return TextButton.icon(
      icon:const Icon(Icons.science_outlined),
      label:Text(input == null ? 'Quote Lab · recupera quote 1X2' : 'Quote Lab · ricerca 1X2'),
      onPressed:(){
        final current=GoalVdLineQuoteLabCachedInput.fromCache(match,
          italianBookmakerOnly:italianBookmakerOnly);
        if(current==null){
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => GoalVdLineQuoteLabCalendarScreen(
              initialMatch: match, italianOnly: italianBookmakerOnly)));
          return;
        }
        Navigator.of(context).push(MaterialPageRoute<void>(
          builder:(_)=>GoalVdLineQuoteLabScreen(cachedInput:current)));
      });
  }
}
