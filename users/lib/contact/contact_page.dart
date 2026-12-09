import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../widgets/ui.dart';
import '../core/app_theme.dart';

typedef DbRow = Map<String, dynamic>;

/// Keeps numbers left-to-right inside Arabic text.
String _ltr(BuildContext c, String s) =>
    Directionality.of(c) == TextDirection.rtl ? '\u2066$s\u2069' : s;

/// "Contact the municipality": from the municipality settings (one row,
/// readable by everybody). Everything can be tapped: call, WhatsApp,
/// e-mail, website, map, emergency numbers. Filled in by the admin
/// (Municipality settings; 27_contact_info.sql).
class ContactPage extends StatefulWidget {
  const ContactPage({super.key});

  @override
  State<ContactPage> createState() => _ContactPageState();
}

class _ContactPageState extends State<ContactPage> {
  late Future<DbRow?> _future = _load();

  static Future<DbRow?> _load() => Supabase.instance.client
      .from('municipality_settings')
      .select()
      .order('updated_at', ascending: false, nullsFirst: false)
      .limit(1)
      .maybeSingle();

  String _digits(String s) => s.replaceAll(RegExp(r'[^0-9+]'), '');

  Future<void> _open(Uri uri) async {
    final t = AppLocalizations.of(context);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) throw Exception();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t.cannotOpen)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const AppBarGradient(),
        title: Text(t.contactUs),
      ),
      body: PageBody(
        child: FutureBuilder<DbRow?>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return Center(
                child: ErrorState(
                  message: t.errorGeneric,
                  onRetry: () => setState(() => _future = _load()),
                ),
              );
            }
            final s = snap.data ?? const <String, dynamic>{};
            String v(String k) => '${s[k] ?? ''}'.trim();
            final lat = s['latitude'], lng = s['longitude'];
            final emergency = v('emergency_numbers')
                .split('\n')
                .map((l) => l.trim())
                .where((l) => l.isNotEmpty)
                .toList();

            Widget item(
              IconData icon,
              String label,
              String value,
              Uri? uri, {
              bool ltr = false,
            }) => ListTile(
              leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
              title: Text(
                label,
                style: const TextStyle(color: AppColors.textMuted),
              ),
              subtitle: Text(
                ltr ? _ltr(context, value) : value,
                style: const TextStyle(fontSize: 16, color: Colors.black87),
              ),
              trailing: uri == null ? null : const Icon(Icons.open_in_new),
              onTap: uri == null ? null : () => _open(uri),
            );

            final items = <Widget>[
              if (v('phone').isNotEmpty)
                item(
                  Icons.call,
                  t.callUs,
                  v('phone'),
                  Uri(scheme: 'tel', path: _digits(v('phone'))),
                  ltr: true,
                ),
              if (v('whatsapp').isNotEmpty)
                item(
                  Icons.chat,
                  'WhatsApp',
                  v('whatsapp'),
                  Uri.parse(
                    'https://wa.me/${_digits(v('whatsapp')).replaceAll('+', '')}',
                  ),
                  ltr: true,
                ),
              if (v('email').isNotEmpty)
                item(
                  Icons.email_outlined,
                  t.email,
                  v('email'),
                  Uri(scheme: 'mailto', path: v('email')),
                  ltr: true,
                ),
              if (v('website').isNotEmpty)
                item(
                  Icons.language,
                  t.website,
                  v('website'),
                  Uri.tryParse(
                    v('website').startsWith('http')
                        ? v('website')
                        : 'https://${v('website')}',
                  ),
                  ltr: true,
                ),
              if (v('opening_hours').isNotEmpty)
                item(Icons.schedule, t.openingHours, v('opening_hours'), null),
              if (v('address').isNotEmpty || (lat != null && lng != null))
                item(
                  Icons.place_outlined,
                  t.address,
                  v('address').isEmpty ? t.showOnMap : v('address'),
                  lat != null && lng != null
                      ? Uri.parse(
                          'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
                        )
                      : Uri.parse(
                          'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(v('address'))}',
                        ),
                ),
            ];

            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        if (v('logo_url').isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Image.network(
                              v('logo_url'),
                              height: 72,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        Text(
                          v('municipality_name'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        if (v('description').isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(v('description'), textAlign: TextAlign.center),
                        ],
                      ],
                    ),
                  ),
                ),
                if (items.isEmpty)
                  EmptyState(icon: Icons.support_agent, title: t.noContactInfo)
                else
                  Card(child: Column(children: items)),
                if (emergency.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
                    child: Text(
                      t.emergencyNumbers,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  Card(
                    child: Column(
                      children: [
                        for (final e in emergency)
                          Builder(
                            builder: (context) {
                              final i = e.lastIndexOf(':');
                              final name = i > 0 ? e.substring(0, i).trim() : e;
                              final number = i > 0
                                  ? e.substring(i + 1).trim()
                                  : '';
                              return ListTile(
                                leading: Icon(
                                  Icons.emergency_outlined,
                                  color: Colors.red.shade700,
                                ),
                                title: Text(name),
                                trailing: number.isEmpty
                                    ? null
                                    : TextButton.icon(
                                        icon: const Icon(Icons.call),
                                        label: Text(_ltr(context, number)),
                                        onPressed: () => _open(
                                          Uri(
                                            scheme: 'tel',
                                            path: _digits(number),
                                          ),
                                        ),
                                      ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
