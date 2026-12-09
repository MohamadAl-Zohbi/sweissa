import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_theme.dart';
import '../core/phone_number.dart';
import '../l10n/app_localizations.dart';

/// The typed number + the chosen country. [international] is what is sent
/// to the server ("96170123456"). The chosen country is remembered on this
/// device for next time.
class PhoneInput {
  static const _prefKey = 'phone_country';

  final TextEditingController text;
  final ValueNotifier<Country> country = ValueNotifier(PhoneNumbers.lebanon);

  /// [initial]: a number to show. A full one ("+33612345678") is split into
  /// the country (France) and the local part ("612345678").
  PhoneInput({String? initial})
    : _full = (initial ?? '').trim().startsWith('+') ? initial!.trim() : null,
      text = TextEditingController(text: initial ?? '') {
    if (_full != null) _showFull();
    _loadSaved();
  }

  final String? _full;

  String get international =>
      PhoneNumbers.international(text.text, country.value);

  void _showFull({Country? preferred}) {
    final (c, local) = PhoneNumbers.split(_full!, preferred: preferred);
    country.value = c;
    text.text = local;
  }

  Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString(_prefKey);
      if (code == null) return;
      final saved = PhoneNumbers.byCode(code);
      if (_full == null) {
        country.value = saved;
      } else if (text.text == PhoneNumbers.split(_full).$2) {
        // not edited yet: "+1..." stays Canada if Canada was chosen
        _showFull(preferred: saved);
      }
    } catch (_) {
      // no storage (private window): Lebanon stays the default
    }
  }

  Future<void> choose(Country c) async {
    country.value = c;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, c.code);
    } catch (_) {}
  }

  void dispose() {
    text.dispose();
    country.dispose();
  }
}

/// Phone number box with a country button (🇱🇧 +961 by default).
/// Numbers always read left-to-right, also in Arabic.
class PhoneField extends StatelessWidget {
  final PhoneInput input;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;
  final bool required;
  final String? label;
  final String? helperText;
  final bool enabled;

  const PhoneField({
    super.key,
    required this.input,
    this.textInputAction,
    this.onFieldSubmitted,
    this.required = true,
    this.label,
    this.helperText,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: TextFormField(
        controller: input.text,
        enabled: enabled,
        keyboardType: TextInputType.phone,
        textInputAction: textInputAction,
        onFieldSubmitted: onFieldSubmitted,
        autofillHints: const [AutofillHints.telephoneNumberNational],
        decoration: InputDecoration(
          labelText: label ?? t.phoneLabel,
          helperText: helperText,
          helperMaxLines: 2,
          prefixIcon: _CountryButton(input: input, enabled: enabled),
        ),
        validator: (v) {
          if (v == null || v.trim().isEmpty) {
            return required ? t.phoneRequired : null;
          }
          return PhoneNumbers.looksValid(input.international)
              ? null
              : t.phoneInvalid;
        },
      ),
    );
  }
}

class _CountryButton extends StatelessWidget {
  final PhoneInput input;
  final bool enabled;
  const _CountryButton({required this.input, required this.enabled});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return ValueListenableBuilder<Country>(
      valueListenable: input.country,
      builder: (context, c, _) => Semantics(
        button: true,
        label: '${t.phoneCountry}: ${countryName(context, c)} +${c.dialCode}',
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: enabled
              ? () async {
                  final picked = await CountryPicker.show(context, c);
                  if (picked != null) await input.choose(picked);
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(c.flag, style: const TextStyle(fontSize: 20)),
                const SizedBox(width: 6),
                Text(
                  '+${c.dialCode}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                const Icon(Icons.arrow_drop_down, size: 20),
                Container(
                  width: 1,
                  height: 24,
                  margin: const EdgeInsets.only(left: 4),
                  color: AppColors.border,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Country name in the app's language (Arabic or English).
String countryName(BuildContext context, Country c) {
  final lang = Localizations.localeOf(context).languageCode;
  return c.nameTranslations[lang] ?? c.name;
}

/// Bottom sheet: search box + every country with flag and code.
class CountryPicker extends StatefulWidget {
  final Country selected;
  const CountryPicker({super.key, required this.selected});

  static Future<Country?> show(BuildContext context, Country selected) =>
      showModalBottomSheet<Country>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => CountryPicker(selected: selected),
      );

  @override
  State<CountryPicker> createState() => _CountryPickerState();
}

class _CountryPickerState extends State<CountryPicker> {
  String _q = '';

  bool _matches(Country c, String name) {
    if (_q.isEmpty) return true;
    final q = _q.toLowerCase().replaceAll('+', '').trim();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        c.name.toLowerCase().contains(q) ||
        c.code.toLowerCase() == q ||
        c.dialCode.startsWith(q);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final list = [
      for (final c in PhoneNumbers.all)
        if (_matches(c, countryName(context, c))) c,
    ];
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: true,
              decoration: InputDecoration(
                hintText: t.phoneSearchCountry,
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Text(
                      t.phoneNoCountry,
                      style: const TextStyle(color: AppColors.textMuted),
                    ),
                  )
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final c = list[i];
                      final selected = c.code == widget.selected.code;
                      return ListTile(
                        selected: selected,
                        leading: Text(
                          c.flag,
                          style: const TextStyle(fontSize: 24),
                        ),
                        title: Text(countryName(context, c)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '+${c.dialCode}',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (selected) ...[
                              const SizedBox(width: 8),
                              const Icon(Icons.check, color: AppColors.primary),
                            ],
                          ],
                        ),
                        onTap: () => Navigator.of(context).pop(c),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
