import 'package:flutter/material.dart';

import '../core/locale_controller.dart';
import '../l10n/app_localizations.dart';

/// Top bar: [logo] Sweissa / السويسة  ...  [language] [extra actions]
///
/// Logo: put the file at assets/images/logo.png and set [logoAsset].
/// Until then a placeholder icon is shown.
class AppHeader extends StatelessWidget implements PreferredSizeWidget {
  final List<Widget> actions;
  final String? logoAsset;

  const AppHeader({super.key, this.actions = const [], this.logoAsset});

  @override
  Size get preferredSize => const Size.fromHeight(68);

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final locale = LocaleScope.of(context);

    return AppBar(
      toolbarHeight: preferredSize.height,
      automaticallyImplyLeading: false,
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      titleSpacing: 16,
      title: Row(
        children: [
          _Logo(asset: logoAsset),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              t.appName,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      actions: [
        Tooltip(
          message: t.languageTooltip,
          child: TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: scheme.onPrimary),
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

class _Logo extends StatelessWidget {
  final String? asset;

  const _Logo({this.asset});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Icon(Icons.location_city, color: scheme.primary);

    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: scheme.onPrimary,
        shape: BoxShape.circle,
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: asset == null
          ? placeholder
          : Image.asset(
              asset!,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}
