import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:users/core/phone_number.dart';
import 'package:users/l10n/app_localizations.dart';
import 'package:users/widgets/phone_field.dart';

String intl(String typed, String country) =>
    PhoneNumbers.international(typed, PhoneNumbers.byCode(country));

void main() {
  group('Lebanon (default) - the same logins as before', () {
    test('local forms', () {
      expect(intl('03 123 456', 'LB'), '9613123456');
      expect(intl('3123456', 'LB'), '9613123456');
      expect(intl('70 123 456', 'LB'), '96170123456');
      expect(intl('70-123-456', 'LB'), '96170123456');
      expect(intl('01 234 567', 'LB'), '9611234567'); // Beirut landline
    });
    test('the country code typed anyway', () {
      expect(intl('+961 70 123 456', 'LB'), '96170123456');
      expect(intl('00961 70 123 456', 'LB'), '96170123456');
      expect(intl('961 70 123 456', 'LB'), '96170123456');
      expect(intl('96103123456', 'LB'), '9613123456');
    });
    test(
      'a local number that starts with 961 is not mistaken for the code',
      () {
        // Jbeil landline 09 612 345 -> 7 digits, a normal local number
        expect(intl('09 612 345', 'LB'), '9619612345');
      },
    );
  });

  group('other countries', () {
    test('the leading 0 of local numbers is dropped', () {
      expect(intl('06 12 34 56 78', 'FR'), '33612345678');
      expect(intl('6 12 34 56 78', 'FR'), '33612345678');
      expect(intl('07700 900123', 'GB'), '447700900123');
      expect(intl('050 123 4567', 'AE'), '971501234567');
    });
    test('numbers without a leading 0', () {
      expect(intl('(202) 555-0143', 'US'), '12025550143');
      expect(intl('612 345 678', 'LT'), '370612345678');
    });
    test('a local number starting like the country code stays local', () {
      // France, 9 digits starting with 33: a normal French number
      expect(intl('03 31 23 45 67', 'FR'), '33331234567');
    });
    test('a typed + or 00 always wins over the chosen country', () {
      expect(intl('+44 7700 900123', 'LB'), '447700900123');
      expect(intl('0044 7700 900123', 'LB'), '447700900123');
      expect(intl('+961 3 123 456', 'FR'), '9613123456');
    });
  });

  test('nothing typed', () {
    expect(intl('', 'LB'), '');
    expect(intl('  - ', 'LB'), '');
  });

  test('valid length is 10 to 15 digits, like the server', () {
    expect(PhoneNumbers.looksValid('9613123456'), isTrue);
    expect(PhoneNumbers.looksValid('447700900123'), isTrue);
    expect(PhoneNumbers.looksValid('96112'), isFalse);
    expect(PhoneNumbers.looksValid('1234567890123456'), isFalse);
  });

  test('country list: Lebanon first and default, unknown codes -> Lebanon', () {
    expect(PhoneNumbers.all.first.code, 'LB');
    expect(PhoneNumbers.byCode(null).code, 'LB');
    expect(PhoneNumbers.byCode('XX').code, 'LB');
    expect(PhoneNumbers.lebanon.dialCode, '961');
    expect(PhoneNumbers.lebanon.nameTranslations['ar'], 'لبنان');
    expect(PhoneNumbers.all.length, greaterThan(200));
  });

  test('pretty: the longest matching code wins', () {
    expect(PhoneNumbers.pretty('96170123456'), '+961 70123456');
    expect(PhoneNumbers.pretty('16845551234'), '+1684 5551234');
    expect(PhoneNumbers.pretty('12025550143'), '+1 2025550143');
  });

  test('split: a full number into country + local part', () {
    final (fr, frLocal) = PhoneNumbers.split('+33612345678');
    expect((fr.code, frLocal), ('FR', '612345678'));
    final (lb, lbLocal) = PhoneNumbers.split('96170123456');
    expect((lb.code, lbLocal), ('LB', '70123456'));
    // +1 is shared: the chosen country is kept
    final ca = PhoneNumbers.byCode('CA');
    final (c1, l1) = PhoneNumbers.split('+14165550123', preferred: ca);
    expect((c1.code, l1), ('CA', '4165550123'));
  });

  test('PhoneInput shows a full number split, and sends it unchanged', () {
    SharedPreferences.setMockInitialValues({});
    final input = PhoneInput(initial: '+33612345678');
    expect(input.country.value.code, 'FR');
    expect(input.text.text, '612345678');
    expect(input.international, '33612345678');
    final local = PhoneInput(initial: '70123456');
    expect(local.text.text, '70123456');
    expect(local.international, '96170123456');
    input.dispose();
    local.dispose();
  });

  group('PhoneField', () {
    Future<PhoneInput> pump(WidgetTester tester, {String lang = 'en'}) async {
      SharedPreferences.setMockInitialValues({});
      final input = PhoneInput();
      final form = GlobalKey<FormState>();
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(lang),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: Form(
              key: form,
              child: Column(
                children: [
                  PhoneField(input: input),
                  Builder(
                    builder: (context) => TextButton(
                      onPressed: () => form.currentState!.validate(),
                      child: const Text('check'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return input;
    }

    testWidgets('Lebanon by default, a short number is refused', (
      tester,
    ) async {
      final input = await pump(tester);
      expect(find.text('+961'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '123');
      await tester.tap(find.text('check'));
      await tester.pump();
      expect(find.textContaining('does not look right'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '70 123 456');
      await tester.tap(find.text('check'));
      await tester.pump();
      expect(find.textContaining('does not look right'), findsNothing);
      expect(input.international, '96170123456');
    });

    testWidgets('choose France in the list, then type a local number', (
      tester,
    ) async {
      final input = await pump(tester);
      await tester.tap(find.text('+961'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'fran');
      await tester.pumpAndSettle();
      await tester.tap(find.text('France'));
      await tester.pumpAndSettle();
      expect(find.text('+33'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '06 12 34 56 78');
      expect(input.international, '33612345678');
      // remembered on this device
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('phone_country'), 'FR');
    });

    testWidgets('search by code, names in Arabic', (tester) async {
      await pump(tester, lang: 'ar');
      await tester.tap(find.text('+961'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '+971');
      await tester.pumpAndSettle();
      expect(find.text('الإمارات العربية المتحدة'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'zzzz');
      await tester.pumpAndSettle();
      expect(find.text('لم يتم العثور على دولة'), findsOneWidget);
    });
  });
}
