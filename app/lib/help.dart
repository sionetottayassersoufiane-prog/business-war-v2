class HelpEntry {
  final String title;
  final String what;
  final String indicators;
  final String risks;
  final String example;
  const HelpEntry(this.title, this.what, this.indicators, this.risks, this.example);
}

const helpEntries = <String, HelpEntry>{
  'invest': HelpEntry(
    'Investissement produit',
    'Argent consacré à améliorer la qualité de ce que vend l’entreprise (recherche, procédés, matériaux).',
    'Qualité perçue, donc part de marché. L’effet s’accumule sur plusieurs années et s’use si on arrête.',
    'Coût immédiat qui pèse sur le résultat de l’année, avec un bénéfice qui arrive plus tard.',
    'Une entreprise qui double son budget produit pendant trois ans voit sa qualité monter progressivement ; si elle coupe le budget, la qualité redescend.',
  ),
  'marketing': HelpEntry(
    'Budget marketing',
    'Dépenses de publicité et de promotion pour faire connaître l’entreprise.',
    'Notoriété et part de marché. Une partie de l’effet se prolonge sur l’année suivante.',
    'Dépense élevée sans effet garanti si les concurrents dépensent autant.',
    'Si tous les concurrents augmentent leur publicité en même temps, chacun dépense plus pour un résultat à peu près inchangé.',
  ),
  'price': HelpEntry(
    'Indice de prix',
    'Niveau de prix par rapport au prix de référence du marché (100 = prix de référence).',
    'Demande (moins de clients si le prix monte) et chiffre d’affaires par vente (plus élevé si le prix monte).',
    'Un prix trop bas détruit la marge, un prix trop haut fait fuir les clients.',
    'Passer de 100 à 110 augmente le prix de chaque vente de 10 %, mais peut réduire le nombre de ventes plus que proportionnellement.',
  ),
  'distribution': HelpEntry(
    'Distribution',
    'Budget pour rendre les produits accessibles : revendeurs, transport, points de vente.',
    'Part de marché. L’effet se construit sur plusieurs années.',
    'Dépense régulière nécessaire : un réseau mal entretenu se dégrade.',
    'Un réseau de revendeurs se développe lentement mais protège contre la concurrence quand il est solide.',
  ),
  'capex': HelpEntry(
    'Investissement en capacité',
    'Argent consacré à augmenter ce que l’entreprise peut produire (usine, équipements).',
    'Capacité de production, disponible avec un an de retard.',
    'On paie maintenant pour une capacité qui sert plus tard ; inutile si la demande ne suit pas.',
    'Décidé cette année, un nouvel atelier ne produit qu’à partir de l’année prochaine.',
  ),
  'hiring': HelpEntry(
    'Embauches ou départs',
    'Variation de l’effectif : positif pour recruter, négatif pour licencier.',
    'Production possible, coûts de personnel, climat social, réputation.',
    'Les départs coûtent des indemnités et dégradent le climat social, jusqu’à une grève ; trop peu de personnel limite la production.',
    'Réduire l’effectif de 20 % fait baisser la masse salariale mais peut provoquer des tensions sociales.',
  ),
  'wage': HelpEntry(
    'Évolution des salaires',
    'Hausse ou baisse des salaires, en pourcentage.',
    'Coût de personnel et climat social.',
    'Une hausse coûte durablement ; une baisse dégrade le climat social.',
    'Une hausse de 3 % améliore l’ambiance, mais augmente la masse salariale chaque année suivante.',
  ),
  'training': HelpEntry(
    'Formation',
    'Budget de formation du personnel.',
    'Productivité (coûts de fabrication, capacité de la main-d’œuvre) et climat social.',
    'Effet lent, qui disparaît si l’on arrête de former.',
    'Un programme de formation régulier réduit les coûts de fabrication au bout de quelques années.',
  ),
  'csr': HelpEntry(
    'Responsabilité sociale et environnementale',
    'Actions envers la communauté, l’environnement et les salariés.',
    'Réputation et climat social.',
    'Dépense sans retour immédiat sur le chiffre d’affaires.',
    'Financer un programme local améliore l’image de l’entreprise auprès des clients et des partenaires.',
  ),
  'protection': HelpEntry(
    'Assurance et sécurité',
    'Budget d’assurance, de cybersécurité et de prévention.',
    'Réduit l’impact négatif des crises (pertes de trésorerie et de réputation).',
    'Dépense qui paraît inutile tant qu’il n’y a pas de crise.',
    'Une entreprise bien protégée perd beaucoup moins lors d’une cyberattaque.',
  ),
  'loan': HelpEntry(
    'Nouvel emprunt',
    'Argent emprunté à la banque.',
    'Trésorerie immédiate.',
    'Augmente la dette et les intérêts ; peut être refusé en période de crise bancaire.',
    'Emprunter pour financer une usine peut être rentable, mais les intérêts pèsent chaque année.',
  ),
  'repay': HelpEntry(
    'Remboursement de dette',
    'Argent utilisé pour rembourser la dette.',
    'Dette et intérêts futurs.',
    'Réduit la trésorerie disponible.',
    'Rembourser une partie de la dette baisse les intérêts des années suivantes.',
  ),
  'strategy': HelpEntry(
    'Stratégie',
    'Attitude générale de l’équipe face au risque.',
    'Variabilité des ventes : une stratégie audacieuse peut rapporter beaucoup plus ou beaucoup moins.',
    'L’audace augmente l’incertitude des résultats.',
    'Deux entreprises identiques peuvent finir très éloignées si l’une prend plus de risques.',
  ),
  'priority': HelpEntry(
    'Priorité de l’équipe',
    'Objectif principal de l’année : trésorerie, parts de marché ou réputation.',
    'Oriente légèrement les coûts, la demande ou la réputation.',
    'Se concentrer sur un objectif en néglige d’autres.',
    'Viser les parts de marché peut coûter un peu plus cher mais attire plus de clients.',
  ),
};

const glossary = <String, String>{
  'Trésorerie': 'L’argent disponible dans l’entreprise. Si elle devient trop négative, l’entreprise peut faire faillite.',
  'Dette': 'L’argent que l’entreprise doit rembourser, avec des intérêts chaque année.',
  'Réputation': 'L’image de l’entreprise auprès des clients, de 0 à 100. Elle influence les ventes.',
  'Part de marché': 'La part des ventes du marché que l’entreprise obtient.',
  'Climat social': 'L’ambiance dans l’entreprise, de 0 à 100. Un climat très bas peut déclencher une grève.',
  'Valeur nette': 'Ce que vaut l’entreprise : trésorerie moins dette, plus ses actifs (capacité, marque, qualité).',
  'Capacité': 'Le chiffre d’affaires maximal que l’entreprise peut produire cette année.',
  'Charges': 'L’ensemble des dépenses de l’année : fabrication, salaires, dépenses de décision, intérêts.',
  'Résultat net': 'Ce qui reste après toutes les charges et l’impôt.',
  'Effet différé': 'Une décision dont les conséquences n’arrivent pas tout de suite, mais l’année suivante ou plus tard.',
};
