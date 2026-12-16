// Client codes: first name in Latin letters + last 4 digits of the phone,
// e.g. "Абу" + "+7 701 555 4433" → "ABU4433".
// Latin only, because USB scanners type Cyrillic from a QR code unreliably.

const _translit = {
  // Russian
  'А': 'A', 'Б': 'B', 'В': 'V', 'Г': 'G', 'Д': 'D', 'Е': 'E', 'Ё': 'YO', 'Ж': 'J', 'З': 'Z', 'И': 'I',
  'Й': 'Y', 'К': 'K', 'Л': 'L', 'М': 'M', 'Н': 'N', 'О': 'O', 'П': 'P', 'Р': 'R', 'С': 'S', 'Т': 'T',
  'У': 'U', 'Ф': 'F', 'Х': 'X', 'Ц': 'TS', 'Ч': 'CH', 'Ш': 'SH', 'Щ': 'SH', 'Ъ': '', 'Ы': 'I', 'Ь': '',
  'Э': 'E', 'Ю': 'YU', 'Я': 'YA',
  // Uzbek Cyrillic
  'Ў': 'O', 'Қ': 'Q', 'Ғ': 'G', 'Ҳ': 'H',
  // Kazakh
  'Ә': 'A', 'І': 'I', 'Ң': 'N', 'Ө': 'O', 'Ұ': 'U', 'Ү': 'U', 'Һ': 'H',
};

/// "Абу Назиров" → "ABU", "Камила" → "KAMILA", "Ўлмас" → "OLMAS".
String latinFirstName(String name) {
  final first = name.trim().split(RegExp(r'\s+')).first.toUpperCase();
  final b = StringBuffer();
  for (final ch in first.split('')) {
    if (RegExp(r'[A-Z]').hasMatch(ch)) {
      b.write(ch);
    } else {
      b.write(_translit[ch] ?? '');
    }
  }
  var s = b.toString();
  if (s.length > 10) s = s.substring(0, 10);
  return s.isEmpty ? 'CLIENT' : s;
}

String last4(String phone) {
  final d = phone.replaceAll(RegExp(r'[^0-9]'), '');
  return d.length >= 4 ? d.substring(d.length - 4) : d.padLeft(4, '0');
}

/// Base code before uniqueness suffix: "ABU4433".
String baseClientCode(String name, String phone) => '${latinFirstName(name)}${last4(phone)}';

/// Candidates in order: ABU4433, ABU4433-2, ABU4433-3 …
Iterable<String> codeCandidates(String base, {int max = 20}) sync* {
  yield base;
  for (var i = 2; i <= max; i++) {
    yield '$base-$i';
  }
}
