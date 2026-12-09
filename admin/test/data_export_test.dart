import 'package:flutter_test/flutter_test.dart';
import 'package:admin/settings/data_export.dart';

void main() {
  test('Excel sheet names: short, no forbidden characters, unique', () {
    final used = <String>{};
    expect(sheetName('Invoices', used), 'Invoices');
    // the same name again gets a number
    expect(sheetName('Invoices', used), 'Invoices (2)');
    expect(sheetName('invoices', used), 'invoices (3)');
    // : \ / ? * [ ] are not allowed in sheet names
    expect(
      sheetName('Suppliers / projects: [x]?', used),
      'Suppliers   projects   x',
    );
    // at most 31 characters, also with a number added
    final long = 'A very long table name that does not fit';
    final a = sheetName(long, used);
    final b = sheetName(long, used);
    expect(a.length, lessThanOrEqualTo(31));
    expect(b.length, lessThanOrEqualTo(31));
    expect(b.endsWith(' (2)'), isTrue);
    expect(sheetName('', used), 'Sheet');
  });
}
