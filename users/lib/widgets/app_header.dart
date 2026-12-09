import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/locale_controller.dart';
import '../l10n/app_localizations.dart';
import '../core/branding.dart';

/// Top bar: [logo] Sweissa / السويسة  ...  [language] [extra actions]
///
/// Logo: the one the admin uploads in Settings (see core/branding.dart).
class AppHeader extends StatelessWidget implements PreferredSizeWidget {
  final List<Widget> actions;

  const AppHeader({super.key, this.actions = const []});

  @override
  Size get preferredSize => const Size.fromHeight(80);

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final locale = LocaleScope.of(context);

    return AppBar(
      toolbarHeight: preferredSize.height,
      automaticallyImplyLeading: false,
      backgroundColor: AppColors.primaryDark,
      foregroundColor: scheme.onPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      flexibleSpace: const AppBarGradient(),
      titleSpacing: 16,
      title: Row(
        children: [
          const BrandLogo(size: 60),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              t.appName,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'NotoSansArabic',
                fontFamilyFallback: ['NotoSans'],
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
      actions: [
        Tooltip(
          message: t.languageTooltip,
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: scheme.onPrimary,
              backgroundColor: Colors.white.withValues(alpha: 0.12),
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            onPressed: locale.toggle,
            icon: const Icon(Icons.language),
            label: Text(t.languageButton),
          ),
        ),
        ...actions,
        const SizedBox(width: 4),
      ],
    );
  }
}
