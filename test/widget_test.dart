import 'package:flutter_test/flutter_test.dart';
import 'package:harf_keyboard/shared/layouts.dart';
import 'package:harf_keyboard/shared/prefs.dart';

void main() {
  test('Turkish layouts upper-case i and ı correctly', () {
    expect(layoutF.upper('i'), 'İ');
    expect(layoutF.upper('ı'), 'I');
    expect(layoutTrQ.upper('ş'), 'Ş');
    expect(layoutQ.upper('i'), 'I');
  });

  test('every Turkish letter is on F and Turkish Q', () {
    for (final l in [layoutF, layoutTrQ]) {
      final letters = l.letterRows.expand((r) => r).where((k) => k.kind == KeyKind.char).map((k) => k.text).toSet();
      for (final c in 'abcçdefgğhıijklmnoöprsştuüvyz'.split('')) {
        expect(letters, contains(c), reason: '${l.name} is missing $c');
      }
    }
  });

  test('F layout follows the standard order', () {
    final rows = layoutF.letterRows.map((r) => r.where((k) => k.kind == KeyKind.char).map((k) => k.text).join()).toList();
    expect(rows, ['fgğıodrnhpqw', 'uieaütkmlyşx', 'jövcçzsb']);
  });

  test('top row long-press gives digits', () {
    expect(layoutTrQ.letterRows.first.take(10).map((k) => k.alts.first).join(), '1234567890');
  });

  test('prefs defaults', () {
    const p = Prefs({});
    expect(p.layout, KbLayout.f);
    expect(p.enabledLayouts, [KbLayout.f, KbLayout.trq, KbLayout.q]);
    expect(Prefs(const {'layout': 'q', 'enabledLayouts': 'f'}).enabledLayouts, [KbLayout.f, KbLayout.q]);
  });

  test('F layout: holding e offers ê first', () {
    final e = layoutFor(KbLayout.f).letterRows.expand((r) => r).firstWhere((k) => k.text == 'e');
    expect(e.alts.first, 'ê');
  });
}

