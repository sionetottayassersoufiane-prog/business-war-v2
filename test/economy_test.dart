import 'package:business_war/economy.dart';
import 'package:flutter_test/flutter_test.dart';

Json team(String id, {int cash = 200000, int stock = 0}) => {
  'id': id,
  'name': id,
  'cash': cash,
  'stock': stock,
  'debt': 0,
};

void main() {
  test(
    'Le compte de résultat et le financement concordent avec PostgreSQL',
    () {
      final scores = simulate(
        [team('a'), team('b')],
        {
          'a': {
            ...defaultDecision(),
            'price': 1600,
            'production': 40,
            'loan': 20000,
          },
        },
        120,
      );
      expect(scores[0], containsPair('sold', 40));
      expect(scores[0], containsPair('cash', 230200));
      expect(scores[0], containsPair('debt', 16000));
      expect(scores[0], containsPair('equity', 214200));
      expect(scores[0], containsPair('profit', 14200));
      expect(scores[1], containsPair('sold', 60));
    },
  );

  test('La demande est redistribuée sans dépasser les stocks ni le marché', () {
    final scores = simulate(
      [team('b'), team('a'), team('c')],
      {
        'a': {...defaultDecision(), 'production': 0},
        'b': {...defaultDecision(), 'production': 1},
        'c': {...defaultDecision(), 'production': 140},
      },
      115,
    );
    expect(scores.map((s) => s['sold']), [1, 0, 114]);
    expect(scores.map((s) => s['stock']), [0, 0, 26]);
  });

  test('Une entreprise sans liquidités peut réduire son activité', () {
    final distressed = team('a', cash: 1000, stock: 1);
    expect(
      () => validateDecision(defaultDecision(), distressed),
      throwsFormatException,
    );
    final closed = simulate([distressed], {}, 100).single;
    expect(closed['production'], 0);
    expect(closed['sold'], 1);
  });
}
