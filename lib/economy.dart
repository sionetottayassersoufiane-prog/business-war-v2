typedef Json = Map<String, dynamic>;

Map<String, dynamic> object(dynamic value) =>
    Map<String, dynamic>.from(value as Map);

List<Json> rows(dynamic value) => (value as List? ?? []).map(object).toList();

int integer(dynamic value) => (value as num?)?.toInt() ?? 0;

const decisionFields = <String, (String, int, int, int, String)>{
  'price': ('Prix de vente', 850, 3700, 1800, 'FCFA par unité'),
  'production': ('Production', 0, 240, 60, 'unités à produire'),
  'marketing': ('Marketing', 0, 50000, 6000, 'FCFA de publicité'),
  'quality': ('Qualité', 0, 40000, 4000, 'FCFA de contrôle et formation'),
  'loan': ('Nouvel emprunt', 0, 100000, 0, 'FCFA de crédit'),
};
const unitCost = 680;
const fixedCost = 12000;
const debtLimit = 200000;

Json defaultDecision() => {
  for (final entry in decisionFields.entries) entry.key: entry.value.$4,
};

int _min(int a, int b) => a < b ? a : b;

/// Modèle de référence du mode local. Le serveur applique les mêmes règles.
List<Json> simulate(List<Json> teams, Map<String, Json> decisions, int demand) {
  final plan = [
    for (final team in teams)
      (
        team: team,
        decision:
            decisions[team['id']] ??
            (integer(team['cash']) >= 62800
                ? defaultDecision()
                : {
                    ...defaultDecision(),
                    'production': 0,
                    'marketing': 0,
                    'quality': 0,
                  }),
      ),
  ];
  final weights = [
    for (final p in plan)
      100 +
          (3700 - integer(p.decision['price'])) ~/ 25 +
          integer(p.decision['marketing']) ~/ 500 +
          integer(p.decision['quality']) ~/ 600,
  ];
  final total = weights.fold<int>(0, (sum, value) => sum + value);
  final sales = <int>[];
  final capacity = <int>[];
  for (var i = 0; i < plan.length; i++) {
    final p = plan[i];
    capacity.add(integer(p.team['stock']) + integer(p.decision['production']));
    sales.add(_min(capacity[i], demand * weights[i] ~/ total));
  }
  var remaining = demand - sales.fold<int>(0, (sum, value) => sum + value);
  // Redistribuer les unités aux entreprises qui ont du stock. Les tours
  // complets accélèrent la répartition sans modifier l'ordre des égalités.
  final priority = List<int>.generate(plan.length, (i) => i)
    ..sort((a, b) {
      final byWeight = weights[b].compareTo(weights[a]);
      return byWeight != 0
          ? byWeight
          : '${plan[a].team['id']}'.compareTo('${plan[b].team['id']}');
    });
  while (remaining > 0) {
    final eligible = priority.where((i) => sales[i] < capacity[i]).toList();
    if (eligible.isEmpty) break;
    final each = remaining ~/ eligible.length;
    for (final i in eligible) {
      if (remaining == 0) break;
      final extra = _min(
        capacity[i] - sales[i],
        _min(remaining, each == 0 ? 1 : each),
      );
      sales[i] += extra;
      remaining -= extra;
    }
  }
  return [
    for (var i = 0; i < plan.length; i++)
      _statement(plan[i].team, plan[i].decision, sales[i]),
  ];
}

Json _statement(Json team, Json d, int sold) {
  final stock = integer(team['stock']) + integer(d['production']) - sold;
  final openingDebt = integer(team['debt']) + integer(d['loan']);
  final interest = (openingDebt * 3 + 99) ~/ 100;
  final principal = (openingDebt + 4) ~/ 5;
  final revenue = sold * integer(d['price']);
  final expense =
      fixedCost +
      sold * unitCost +
      integer(d['marketing']) +
      integer(d['quality']) +
      interest;
  final cash =
      integer(team['cash']) +
      integer(d['loan']) +
      revenue -
      (expense - sold * unitCost + integer(d['production']) * unitCost) -
      principal;
  final debt = openingDebt - principal;
  return {
    'team_id': team['id'],
    'name': team['name'],
    'sold': sold,
    'price': d['price'],
    'production': d['production'],
    'marketing': d['marketing'],
    'quality': d['quality'],
    'loan': d['loan'],
    'revenue': revenue,
    'expense': expense,
    'interest': interest,
    'principal': principal,
    'profit': revenue - expense,
    'cash': cash,
    'debt': debt,
    'stock': stock,
    'equity': cash + stock * unitCost - debt,
  };
}

void validateDecision(Json decision, Json team) {
  for (final entry in decisionFields.entries) {
    final value = decision[entry.key];
    final (label, min, max, _, _) = entry.value;
    if (value is! int || value < min || value > max) {
      throw FormatException('$label doit être compris entre $min et $max.');
    }
  }
  final loan = integer(decision['loan']);
  if (integer(team['debt']) + loan > debtLimit) {
    throw const FormatException('Plafond de dette dépassé.');
  }
  final spending =
      integer(decision['production']) * unitCost +
      integer(decision['marketing']) +
      integer(decision['quality']);
  if (spending > 0 && spending + fixedCost > integer(team['cash']) + loan) {
    throw const FormatException('Trésorerie insuffisante pour ce programme.');
  }
}
