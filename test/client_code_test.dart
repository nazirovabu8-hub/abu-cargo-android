import 'package:abu_cargo/core/client_code.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('builds code from first name and last 4 phone digits', () {
    expect(baseClientCode('Абу Назиров', '+7 701 555 4433'), 'ABU4433');
    expect(baseClientCode('Камила', '87015551290'), 'KAMILA1290');
    expect(baseClientCode('abu', '+77015554433'), 'ABU4433');
  });

  test('transliterates Uzbek and Kazakh letters', () {
    expect(latinFirstName('Ўлмас'), 'OLMAS');
    expect(latinFirstName('Қодир'), 'QODIR');
    expect(latinFirstName('Әлия'), 'ALIYA');
    expect(latinFirstName('Шерзод'), 'SHERZOD');
  });

  test('handles odd input', () {
    expect(latinFirstName('   '), 'CLIENT');
    expect(latinFirstName('Александрина-Мария'), 'ALEKSANDRI');
    expect(last4('12'), '0012');
  });

  test('suffixes for duplicates', () {
    expect(codeCandidates('ABU4433').take(3).toList(), ['ABU4433', 'ABU4433-2', 'ABU4433-3']);
  });
}
