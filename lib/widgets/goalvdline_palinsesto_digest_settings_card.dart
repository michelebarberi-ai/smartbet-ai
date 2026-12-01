import 'package:flutter/material.dart';

import '../services/goalvdline_palinsesto_digest_preferences.dart';
import '../services/goalvdline_palinsesto_digest_registration.dart';

/// Configuration for the future server-sent daily *fixture* digest.
/// Never schedules a coupon or claims that APNs is activated by a local save.
class GoalVdLinePalinsestoDigestSettingsCard extends StatefulWidget {
  const GoalVdLinePalinsestoDigestSettingsCard({super.key, this.registrationFactory});

  final GoalVdLinePalinsestoDigestRegistration Function()? registrationFactory;

  @override
  State<GoalVdLinePalinsestoDigestSettingsCard> createState() =>
      _GoalVdLinePalinsestoDigestSettingsCardState();
}

class _GoalVdLinePalinsestoDigestSettingsCardState
    extends State<GoalVdLinePalinsestoDigestSettingsCard> {
  final _store = const GoalVdLinePalinsestoDigestPreferencesStore();
  GoalVdLinePalinsestoDigestPreferences _preferences =
      const GoalVdLinePalinsestoDigestPreferences();
  bool _loading = true;
  bool _saving = false;
  bool _remoteConfirmed = false;
  String? _remoteMessage;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final value = await _store.load();
    if (!mounted) return;
    setState(() {
      _preferences = value;
      _loading = false;
    });
  }

  Future<void> _save(GoalVdLinePalinsestoDigestPreferences value) async {
    if (_loading || _saving) return;
    setState(() => _saving = true);
    final wasRequested = _preferences.requested;
    final hadRemoteFailure = _remoteMessage != null && !_remoteConfirmed;
    final success = await _store.save(value);
    if (!mounted) return;
    if (!success) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Impossibile salvare la preferenza di notifica.'),
      ));
      return;
    }
    setState(() => _preferences = value);

    // No remote action without a user opt-in or explicit cancellation.
    GoalVdLinePalinsestoRegistrationResult? remote;
    if (value.requested || wasRequested || hadRemoteFailure) {
      final registration = widget.registrationFactory?.call() ??
          GoalVdLinePalinsestoDigestRegistration();
      try {
        remote = value.requested
            ? await registration.subscribe(hour: value.hour, minute: value.minute)
            : await registration.unsubscribe();
      } finally {
        registration.dispose();
      }
    }
    if (!mounted) return;
    setState(() {
      _remoteConfirmed = remote?.pushActive == true;
      _remoteMessage = remote?.message;
      _saving = false;
    });
    if (remote != null && !remote.success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(remote.message)),
      );
    }
  }

  // Explicit retry: never starts a remote registration merely on opening settings.
  Future<void> _retryRegistration() async {
    if (_loading || _saving) return;
    setState(() => _saving = true);
    final registration = widget.registrationFactory?.call() ??
        GoalVdLinePalinsestoDigestRegistration();
    try {
      final result = _preferences.requested
          ? await registration.subscribe(
              hour: _preferences.hour, minute: _preferences.minute)
          : await registration.unsubscribe();
      if (!mounted) return;
      setState(() {
        _remoteConfirmed = result.pushActive;
        _remoteMessage = result.message;
      });
    } catch (_) {
      if (mounted) setState(() {
        _remoteConfirmed = false;
        _remoteMessage = 'Operazione remota non confermata. Riprova.';
      });
    } finally {
      registration.dispose();
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _chooseTime() async {
    if (_saving || _loading) return;
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _preferences.hour, minute: _preferences.minute),
      helpText: 'Orario del riepilogo del palinsesto',
      confirmText: 'CONFERMA',
      cancelText: 'ANNULLA',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (selected == null || !mounted) return;
    await _save(_preferences.copyWith(
      hour: selected.hour, minute: selected.minute));
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('b72-daily-fixture-digest-settings'),
      margin: EdgeInsets.zero,
      color: const Color(0xFF1F2937),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Riepilogo quotidiano del palinsesto',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'Una notifica con quante partite e quali campionati '
              'sono in programma. Non genera automaticamente schedine '
              'e non avvia pronostici o ricerche di quote.',
              style: TextStyle(fontSize: 12, color: Colors.white70),
            ),
            SwitchListTile(
              key: const Key('b72-request-daily-fixture-digest'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Vorrei ricevere il riepilogo ogni mattina'),
              value: _preferences.requested,
              onChanged: _loading || _saving ? null :
                  (enabled) => _save(_preferences.copyWith(requested: enabled)),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Orario preferito (Italia)'),
              subtitle: const Text('Ora italiana · Europa/Roma'),
              trailing: Text(
                _preferences.formattedHour,
                key: const Key('b72-daily-fixture-digest-time'),
              ),
              onTap: _loading || _saving ? null : _chooseTime,
            ),
            Text(
              _remoteConfirmed
                  ? 'Registrazione remota confermata. Consegna della notifica da verificare.'
                  : (_remoteMessage ??
                    'Configurazione in preparazione: il salvataggio su iPhone '
                    'non attiva ancora la notifica push. Occorre completare '
                    'la registrazione APNs e il servizio remoto.'),
              key: const Key('b72-digest-push-not-yet-active'),
              style: TextStyle(
                fontSize: 11,
                color: _remoteConfirmed
                    ? const Color(0xFF00C853)
                    : Colors.amberAccent,
              ),
            ),
            if (!_loading)
              OutlinedButton.icon(
                key: const Key('b82-digest-retry'),
                onPressed: _saving ? null : _retryRegistration,
                icon: const Icon(Icons.refresh),
                label: Text(_preferences.requested
                    ? 'Verifica / riprova registrazione'
                    : 'Conferma disattivazione sul server'),
              ),
            if (_saving || _loading) const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
