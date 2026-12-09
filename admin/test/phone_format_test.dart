import 'package:admin/core/phone_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Lebanese numbers stored without the country code', () {
    expect(formatPhone('71000010'), '+961 71 000 010');
    expect(formatPhone('71 000 010'), '+961 71 000 010');
    expect(formatPhone('70 000 008'), '+961 70 000 008');
    expect(formatPhone('03111222'), '+961 3 111 222');
    expect(formatPhone('03-111-222'), '+961 3 111 222');
    expect(formatPhone('07123456'), '+961 7 123 456'); // landline
    expect(formatPhone('3111222'), '+961 3 111 222');
  });

  test('Lebanese numbers with the country code', () {
    expect(formatPhone('96171009191'), '+961 71 009 191');
    expect(formatPhone('+96171234567'), '+961 71 234 567');
    expect(formatPhone('+961 7 123 456'), '+961 7 123 456');
    expect(formatPhone('0096170123456'), '+961 70 123 456');
    expect(formatPhone('9613111222'), '+961 3 111 222');
  });

  test('foreign numbers', () {
    expect(formatPhone('447700900123'), '+44 770 090 0123');
    expect(formatPhone('33612345678'), '+33 612 345 678');
    expect(formatPhone('+971501234567'), '+971 501 234 567');
    expect(formatPhone('+12025550143'), '+1 202 555 0143');
    // the longest code wins: American Samoa, not USA
    expect(formatPhone('16845551234'), '+1684 555 1234');
  });

  test('not a phone number: shown as stored', () {
    expect(formatPhone(null), '');
    expect(formatPhone(''), '');
    expect(formatPhone('123'), '123');
    expect(formatPhone('  12 34 '), '12 34');
    expect(formatPhone('N/A'), 'N/A');
  });
}
