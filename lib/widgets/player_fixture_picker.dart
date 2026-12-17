import 'package:flutter/material.dart';

import '../models/match_model.dart';
import '../services/goalvdline_competition_order.dart';

typedef _League = ({String country, String name, int id});
typedef _Section = MapEntry<_League, List<MatchModel>>;

/// The caller supplies eligible fixtures. Browsing never loads player data.
Future<MatchModel?> showPlayerFixturePicker(
  BuildContext context,
  List<MatchModel> matches,
) {
  final groups = <_League, List<MatchModel>>{};
  for (final m in matches) {
    final league = (
      country: GoalVdLineCompetitionOrder.displayCountry(m.country, m.league),
      name: GoalVdLineCompetitionOrder.league(m.league),
      id: m.leagueId,
    );
    (groups[league] ??= []).add(m);
  }
  final sections = groups.entries.toList()
    ..sort((a, b) {
      final country = GoalVdLineCompetitionOrder.compareCountries(
        a.key.country,
        b.key.country,
      );
      if (country != 0) return country;
      return GoalVdLineCompetitionOrder.compareLeagues(a.key.name, b.key.name);
    });
  for (final section in sections) {
    section.value.sort((a, b) {
      final time = GoalVdLineCompetitionOrder.compareTimes(a.date, b.date);
      if (time != 0) return time;
      return a.homeTeam.compareTo(b.homeTeam);
    });
  }

  return showModalBottomSheet<MatchModel>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: const Color(0xff101827),
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.85,
        child: SafeArea(top: false, child: _Picker(sections: sections)),
      ),
    ),
  );
}

class _Picker extends StatefulWidget {
  const _Picker({required this.sections});

  final List<_Section> sections;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Iterable<_Section> _filter(String query) sync* {
    for (final group in widget.sections) {
      final league = group.key;
      if (query.isEmpty ||
          '${league.country} ${league.name}'.toLowerCase().contains(query)) {
        yield group;
        continue;
      }
      final matches = group.value.where((m) {
        final label = '${m.homeTeam} – ${m.awayTeam} ${m.league} ${m.country}';
        return label.toLowerCase().contains(query);
      }).toList();
      if (matches.isNotEmpty) yield MapEntry(league, matches);
    }
  }

  Widget _fixture(MatchModel m) {
    final date = DateTime.parse(m.date).toLocal();
    final time = TimeOfDay.fromDateTime(date).format(context);
    return ListTile(
      key: ValueKey(m.fixtureId),
      title: Text(
        '${m.homeTeam} – ${m.awayTeam}',
        style: const TextStyle(color: Colors.white, fontSize: 15),
      ),
      subtitle: Text(
        '${date.day}/${date.month} · $time',
        style: const TextStyle(color: Colors.white70),
      ),
      trailing: const Icon(Icons.chevron_right, color: Colors.white54),
      onTap: () => Navigator.pop(context, m),
    );
  }

  Widget _section(_Section group, String query) {
    final league = group.key;
    final count = group.value.length;
    final flag = GoalVdLineCompetitionOrder.flag(league.country);
    final games = count == 1 ? '1 partita' : '$count partite';
    const border = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    );
    return ExpansionTile(
      // Filtered results open independently of the user's browsing state.
      key: query.isEmpty ? PageStorageKey(league) : ValueKey((league, query)),
      initiallyExpanded: query.isNotEmpty || widget.sections.length == 1,
      backgroundColor: const Color(0xff142c40),
      collapsedBackgroundColor: const Color(0xff142c40),
      shape: border,
      collapsedShape: border,
      iconColor: Colors.greenAccent,
      collapsedIconColor: Colors.greenAccent,
      textColor: Colors.greenAccent,
      collapsedTextColor: Colors.white,
      title: Text(league.name, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        '$flag ${league.country} · $games',
        style: const TextStyle(color: Colors.white70, fontSize: 13),
      ),
      children: [
        const Divider(height: 1, color: Colors.white12),
        for (final match in group.value) _fixture(match),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final sections = _filter(query).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: TextField(
            controller: _search,
            autocorrect: false,
            textInputAction: TextInputAction.search,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search, color: Colors.greenAccent),
              hintText: 'Squadra, campionato o Paese',
              hintStyle: const TextStyle(color: Colors.white70, fontSize: 14),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Cancella ricerca',
                      icon: const Icon(Icons.clear, color: Colors.white70),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        Expanded(
          child: sections.isEmpty
              ? const Center(
                  child: Text(
                    'Nessuna partita trovata',
                    style: TextStyle(color: Colors.white70),
                  ),
                )
              : ListView.separated(
                  key: ValueKey(query),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                  itemCount: sections.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _section(sections[i], query),
                ),
        ),
      ],
    );
  }
}
