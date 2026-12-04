/// Keyboard layouts: Turkish F, Turkish Q and English QWERTY, plus symbol and number pads.
library;

enum KbLayout { f, trq, q }

KbLayout layoutFromName(String? s) =>
    KbLayout.values.firstWhere((l) => l.name == s, orElse: () => KbLayout.f);

/// What a key does.
enum KeyKind {
  char,
  shift,
  delete,
  space,
  enter,
  symbols,
  letters,
  symbols2,
  layout,
  digit,
  comma,

  /// Microphone: tap to start voice typing.
  voice,

  /// Opens the emoji page.
  emoji,
}

class KeyDef {
  final KeyKind kind;

  /// Lower-case character (or the symbol) the key types.
  final String text;

  /// Characters offered on long press, in order. The first one is preselected.
  final List<String> alts;

  /// Relative width; a normal letter key is 1.
  final double width;

  const KeyDef(
    this.text, {
    this.alts = const [],
    this.width = 1,
    this.kind = KeyKind.char,
  });
  const KeyDef.special(
    this.kind, {
    this.width = 1.5,
    this.text = '',
    this.alts = const [],
  });

  bool get isChar =>
      kind == KeyKind.char || kind == KeyKind.digit || kind == KeyKind.comma;
}

class KeyboardLayout {
  final KbLayout id;
  final String name;
  final bool turkish;
  final List<List<KeyDef>> letterRows;

  const KeyboardLayout(this.id, this.name, this.turkish, this.letterRows);

  /// Upper case that respects Turkish i/İ and ı/I.
  String upper(String s) {
    if (!turkish) return s.toUpperCase();
    return s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();
  }
}

const _digits = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'];

/// Puts the digit for its column on the long press of each top-row key.
List<KeyDef> _topRow(List<String> letters, Map<String, List<String>> extra) {
  return [
    for (var i = 0; i < letters.length; i++)
      KeyDef(letters[i], alts: [if (i < 10) _digits[i], ...?extra[letters[i]]]),
  ];
}

List<KeyDef> _row(List<String> letters, Map<String, List<String>> extra) => [
  for (final l in letters) KeyDef(l, alts: extra[l] ?? const []),
];

const _trExtra = <String, List<String>>{
  'a': ['â'],
  'i': ['î'],
  'ı': ['î'],
  'u': ['û'],
  'o': ['ô'],
  'e': ['ê', 'é'],
};

const _enExtra = <String, List<String>>{
  'a': ['à', 'á', 'â', 'ä'],
  'c': ['ç'],
  'e': ['è', 'é', 'ê', 'ë'],
  'g': ['ğ'],
  'i': ['ı', 'î', 'ï', 'í'],
  'n': ['ñ'],
  'o': ['ö', 'ô', 'ó'],
  's': ['ş', 'ß'],
  'u': ['ü', 'û', 'ú'],
  'y': ['ÿ'],
};

const _shift = KeyDef.special(KeyKind.shift);
const _delete = KeyDef.special(KeyKind.delete);

/// Turkish F (TS 5089 order): ğ ı ü ş ö ç sit on their own keys.
final layoutF = KeyboardLayout(KbLayout.f, 'Türkçe F', true, [
  _topRow('f g ğ ı o d r n h p q w'.split(' '), _trExtra),
  _row('u i e a ü t k m l y ş x'.split(' '), _trExtra),
  [_shift, ..._row('j ö v c ç z s b'.split(' '), _trExtra), _delete],
]);

/// Turkish Q: QWERTY with ğ ü on the top row, ş i on the home row, ö ç on the bottom row.
final layoutTrQ = KeyboardLayout(KbLayout.trq, 'Türkçe Q', true, [
  _topRow('q w e r t y u ı o p ğ ü'.split(' '), _trExtra),
  _row('a s d f g h j k l ş i'.split(' '), _trExtra),
  [_shift, ..._row('z x c v b n m ö ç'.split(' '), _trExtra), _delete],
]);

/// English QWERTY; Turkish letters are on long press.
final layoutQ = KeyboardLayout(KbLayout.q, 'English', false, [
  _topRow('q w e r t y u i o p'.split(' '), _enExtra),
  _row('a s d f g h j k l'.split(' '), _enExtra),
  [_shift, ..._row('z x c v b n m'.split(' '), _enExtra), _delete],
]);

KeyboardLayout layoutFor(KbLayout id) => switch (id) {
  KbLayout.f => layoutF,
  KbLayout.trq => layoutTrQ,
  KbLayout.q => layoutQ,
};

final numberRow = [for (final d in _digits) KeyDef(d, kind: KeyKind.digit)];

List<KeyDef> _sym(String s) => [for (final c in s.split(' ')) KeyDef(c)];

final symbolRows1 = <List<KeyDef>>[
  [
    for (final d in _digits)
      KeyDef(
        d,
        kind: KeyKind.digit,
        alts: d == '1'
            ? ['¹', '½']
            : d == '2'
            ? ['²']
            : d == '3'
            ? ['³']
            : const [],
      ),
  ],
  [
    const KeyDef('@'),
    const KeyDef('#'),
    const KeyDef('₺', alts: ['€', '\$', '£', '¥']),
    const KeyDef('_'),
    const KeyDef('&'),
    const KeyDef('-', alts: ['–', '—']),
    const KeyDef('+', alts: ['±']),
    const KeyDef('(', alts: ['[', '{', '<']),
    const KeyDef(')', alts: [']', '}', '>']),
    const KeyDef('/', alts: ['\\']),
  ],
  [
    const KeyDef.special(KeyKind.symbols2, text: '=\\<'),
    const KeyDef('*', alts: ['★']),
    const KeyDef('"', alts: ['“', '”', '«', '»']),
    const KeyDef("'", alts: ['‘', '’']),
    const KeyDef(':'),
    const KeyDef(';'),
    const KeyDef('!', alts: ['¡']),
    const KeyDef('?', alts: ['¿']),
    _delete,
  ],
];

final symbolRows2 = <List<KeyDef>>[
  _sym('~ ` | • √ π ÷ × ¶ ∆'),
  _sym('€ \$ £ ¥ ^ ° = { } \\'),
  [
    const KeyDef.special(KeyKind.symbols, text: '?123'),
    ..._sym('% © ® ™ ✓ [ ]'),
    _delete,
  ],
];

/// Number fields: a 4-column pad.
final numberPad = <List<KeyDef>>[
  [
    const KeyDef('1', kind: KeyKind.digit),
    const KeyDef('2', kind: KeyKind.digit),
    const KeyDef('3', kind: KeyKind.digit),
    const KeyDef('-', alts: ['+']),
  ],
  [
    const KeyDef('4', kind: KeyKind.digit),
    const KeyDef('5', kind: KeyKind.digit),
    const KeyDef('6', kind: KeyKind.digit),
    const KeyDef.special(KeyKind.space, width: 1),
  ],
  [
    const KeyDef('7', kind: KeyKind.digit),
    const KeyDef('8', kind: KeyKind.digit),
    const KeyDef('9', kind: KeyKind.digit),
    const KeyDef.special(KeyKind.delete, width: 1),
  ],
  [
    const KeyDef(',', alts: ['/', ':']),
    const KeyDef('0', kind: KeyKind.digit),
    const KeyDef('.'),
    const KeyDef.special(KeyKind.enter, width: 1),
  ],
];

final phonePad = <List<KeyDef>>[
  [
    const KeyDef('1', kind: KeyKind.digit),
    const KeyDef('2', kind: KeyKind.digit),
    const KeyDef('3', kind: KeyKind.digit),
    const KeyDef('+', alts: ['-', '(', ')', '.', ',', '/']),
  ],
  [
    const KeyDef('4', kind: KeyKind.digit),
    const KeyDef('5', kind: KeyKind.digit),
    const KeyDef('6', kind: KeyKind.digit),
    const KeyDef.special(KeyKind.space, width: 1),
  ],
  [
    const KeyDef('7', kind: KeyKind.digit),
    const KeyDef('8', kind: KeyKind.digit),
    const KeyDef('9', kind: KeyKind.digit),
    const KeyDef.special(KeyKind.delete, width: 1),
  ],
  [
    const KeyDef('*', alts: ['#', 'p', 'w']),
    const KeyDef('0', kind: KeyKind.digit, alts: ['+']),
    const KeyDef('#'),
    const KeyDef.special(KeyKind.enter, width: 1),
  ],
];

/// Long-press menu of the period key next to space.
const periodAlts = ['.', ',', '?', '!', "'", '"', '-', ':', ';', '@', '/', '…'];
