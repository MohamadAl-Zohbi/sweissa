import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'push_service.dart';

/// The "notifications on this device" switch (top of the Notifications
/// page). Hidden when push is not set up in this build.
class PushCard extends StatefulWidget {
  const PushCard({super.key});

  @override
  State<PushCard> createState() => _PushCardState();
}

class _PushCardState extends State<PushCard> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    PushService.refreshState();
  }

  Future<void> _toggle(bool on) async {
    final t = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    setState(() => _busy = true);
    if (on) {
      final ok = await PushService.enable(lang);
      if (!ok && mounted && PushService.state.value != PushState.blocked) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t.pushFailed)));
      }
    } else {
      await PushService.disable();
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return ValueListenableBuilder<PushState>(
      valueListenable: PushService.state,
      builder: (context, s, _) {
        if (s == PushState.off) return const SizedBox.shrink();
        Widget info(IconData icon, String text) => ListTile(
          leading: Icon(icon, color: Colors.orange.shade800),
          title: Text(t.pushTitle),
          subtitle: Text(text),
        );
        final child = switch (s) {
          PushState.unsupported => info(
            Icons.phonelink_erase_outlined,
            kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
                ? t.pushIphoneHint
                : t.pushUnsupported,
          ),
          PushState.blocked => info(
            Icons.notifications_off_outlined,
            t.pushBlocked,
          ),
          _ => SwitchListTile(
            secondary: Icon(
              s == PushState.enabled
                  ? Icons.notifications_active
                  : Icons.notifications_none,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: Text(t.pushTitle),
            subtitle: Text(s == PushState.enabled ? t.pushOn : t.pushOffHint),
            value: s == PushState.enabled,
            onChanged: _busy ? null : _toggle,
          ),
        };
        return Card(
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: child,
        );
      },
    );
  }
}
