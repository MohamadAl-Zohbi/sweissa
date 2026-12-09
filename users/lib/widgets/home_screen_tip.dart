import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_theme.dart';
import '../core/web_platform.dart';
import '../l10n/app_localizations.dart';

/// iPhone web only: "Add Sweissa to your Home Screen".
/// Safari deletes a website's data after 7 days without a visit (so the
/// person is logged out and comes back as a "new device"); an app added
/// to the Home Screen keeps it. Hidden when already opened from the Home
/// Screen, and for good once closed.
class HomeScreenTip extends StatefulWidget {
  const HomeScreenTip({super.key});

  static const _closedKey = 'home_screen_tip_closed';

  @override
  State<HomeScreenTip> createState() => _HomeScreenTipState();
}

class _HomeScreenTipState extends State<HomeScreenTip> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _decide();
  }

  Future<void> _decide() async {
    if (!isIosBrowser || isStandaloneApp) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(HomeScreenTip._closedKey) == true) return;
    if (mounted) setState(() => _show = true);
  }

  Future<void> _close() async {
    setState(() => _show = false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(HomeScreenTip._closedKey, true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      color: AppColors.accent.withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppColors.accent.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 4, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.ios_share, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.homeTipTitle,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(t.homeTipBody, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            IconButton(
              tooltip: t.homeTipClose,
              icon: const Icon(Icons.close, size: 20),
              onPressed: _close,
            ),
          ],
        ),
      ),
    );
  }
}
