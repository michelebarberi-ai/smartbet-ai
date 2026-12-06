import 'package:flutter/material.dart';
import '../models/match_model.dart';
import '../services/goalvdline_quote_lab_cached_input.dart';
import '../screens/goalvdline_quote_lab_screen.dart';

class GoalVdLineQuoteLabLink extends StatelessWidget {
  final MatchModel match;
  final bool italianBookmakerOnly;
  const GoalVdLineQuoteLabLink({super.key,required this.match,required this.italianBookmakerOnly});
  @override
  Widget build(BuildContext context){
    final input=GoalVdLineQuoteLabCachedInput.fromCache(match,
      italianBookmakerOnly:italianBookmakerOnly);
    if(input==null)return const SizedBox.shrink();
    return TextButton.icon(
      icon:const Icon(Icons.science_outlined),
      label:const Text('Quote Lab · ricerca 1X2'),
      onPressed:(){
        final current=GoalVdLineQuoteLabCachedInput.fromCache(match,
          italianBookmakerOnly:italianBookmakerOnly);
        if(current==null){
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:Text('Quote complete non più disponibili nella cache.')));
          return;
        }
        Navigator.of(context).push(MaterialPageRoute<void>(
          builder:(_)=>GoalVdLineQuoteLabScreen(cachedInput:current)));
      });
  }
}
