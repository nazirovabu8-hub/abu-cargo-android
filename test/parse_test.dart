import 'package:abu_cargo/core/parse.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses batch code, counts repeats as pieces, rejects junk', () {
    final p = parseLines([
      'K55-1114',
      'JT5546927168258',
      'JT5546927168258',
      ' 465847543557792 ',
      ';Y2',
      '',
      'yt0726475630870',
    ]);
    expect(p.code, 'K55-1114');
    expect(p.uniqueCount, 3);
    expect(p.pieces['JT5546927168258'], 2);
    expect(p.pieces['YT0726475630870'], 1);
    expect(p.invalid, [';Y2']);
    expect(p.repeatedCount, 1);
    expect(p.totalLines, 4);
  });

  test('falls back to file name for batch code', () {
    final p = parseLines(['JT5546927168258'], fileName: r'C:\x\k60-1201.txt');
    expect(p.code, 'K60-1201');
  });

  test('repairs scans typed with the Russian keyboard layout', () {
    expect(normalizeTrack('ОЕ5546927168258'), 'JT5546927168258'); // JT
    expect(normalizeTrack('НЕ0726475630870'), 'YT0726475630870'); // YT
    expect(normalizeTrack('465847543557792'), '465847543557792'); // digits untouched
    expect(fixKeyboardLayout('ФИ-0001'), 'AB-0001');
    expect(fixKeyboardLayout('ab-0001'), 'AB-0001');
  });

  test('csv takes first cell', () {
    final p = parseLines(['JT5546927168258;2.5;abc']);
    expect(p.pieces.keys, ['JT5546927168258']);
  });
}
