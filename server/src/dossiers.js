const NOMS = ['Ouédraogo', 'Sawadogo', 'Kaboré', 'Traoré', 'Zongo', 'Compaoré', 'Ilboudo', 'Nikiéma', 'Sana', 'Konaté', 'Coulibaly', 'Ouattara'];
const VILLES = ['Bobo-Dioulasso', 'Koudougou', 'Ouahigouya', 'Banfora', 'Fada N’Gourma', 'Dédougou'];

const T = (key, post, kind, title, body, opts, ignore) => ({
  key,
  post,
  kind,
  title,
  body,
  options: opts.map(([l, now, next]) => ({ l, now: now || {}, next: next || {} })),
  ignore: ignore || {},
});

const LIB = [
  T('pdg_presse', 'PDG', 'routine', 'Un journaliste enquête', 'Un journaliste de {ville} prépare un article sur votre entreprise et demande une interview.', [
    ['Répondre en toute transparence', { rep: 3 }, { rep: 1 }],
    ['Refuser l’interview', { rep: -2 }],
    ['Payer une agence pour contrôler le message', { cash: -60, rep: 4 }, { climate: -1 }],
  ], { rep: -3 }),
  T('pdg_fonds', 'PDG', 'strategique', 'Un investisseur propose du capital', 'Un fonds propose d’injecter {x} millions contre un droit de regard sur vos choix.', [
    ['Accepter l’apport', { cash: 300 }, { attract: -2 }],
    ['Négocier un apport réduit', { cash: 150 }],
    ['Refuser', {}],
  ], { rep: -1 }),
  T('pdg_cadeau', 'PDG', 'piege', 'Un client offre une « marque de reconnaissance »', 'Un gros client vous remet une enveloppe de {x} 000 en échange d’un traitement de faveur.', [
    ['Accepter discrètement', { cash: 150 }, { rep: -12, cash: -80 }],
    ['Refuser poliment', { rep: 2 }],
    ['Le signaler publiquement', { rep: 4, cash: -20 }],
  ], { rep: -1 }),
  T('pdg_sponsor', 'PDG', 'routine', 'Un événement local cherche un sponsor', 'Le maire de {ville} vous demande de soutenir un grand événement local.', [
    ['Sponsor principal', { cash: -80, rep: 5, attract: 2 }],
    ['Petite contribution', { cash: -20, rep: 1 }],
    ['Décliner', { rep: -1 }],
  ], {}),
  T('pdg_conflit', 'PDG', 'urgent', 'Deux directeurs s’affrontent', 'Un conflit ouvert oppose deux de vos directeurs et paralyse un projet.', [
    ['Trancher fermement', { climate: -2 }, { cost: -2 }],
    ['Médiation externe', { cash: -40, climate: 3 }],
    ['Laisser le conflit se régler seul', {}, { climate: -6 }],
  ], { climate: -5, cost: 2 }),
  T('pdg_export', 'PDG', 'piege', 'Un contrat à l’export très alléchant', 'Un acheteur étranger promet un contrat de {x} millions, avec des délais très serrés.', [
    ['Signer immédiatement', { cash: 200, attract: 3 }, { cost: 6, rep: -3 }],
    ['Négocier les délais', { cash: 90 }],
    ['Refuser', {}],
  ], {}),

  T('rh_greve', 'Ressources humaines', 'urgent', 'Menace de grève', 'Le syndicat de {ville} réclame une prime et menace d’arrêter le travail.', [
    ['Accorder la prime', { cash: -120, climate: 6 }],
    ['Négocier une prime réduite', { cash: -40, climate: 2 }, { climate: -2 }],
    ['Refuser', { climate: -8, attract: -3 }],
  ], { climate: -8, attract: -3 }),
  T('rh_depart', 'Ressources humaines', 'urgent', 'Un cadre clé veut partir', '{nom}, responsable d’un atelier, a reçu une offre concurrente.', [
    ['Faire une contre-offre', { cash: -60, climate: 1 }],
    ['Le laisser partir', { attract: -3 }, { cost: 2 }],
    ['Promouvoir un cadre interne', { cash: -30, climate: 2 }],
  ], { attract: -3, climate: -2 }),
  T('rh_plainte', 'Ressources humaines', 'urgent', 'Plainte pour harcèlement', 'Une salariée dépose une plainte contre un chef d’équipe.', [
    ['Ouvrir une enquête indépendante', { cash: -30, climate: 3, rep: 1 }],
    ['Classer sans suite', { climate: -6 }, { rep: -6 }],
    ['Sanctionner immédiatement', { climate: 1 }],
  ], { climate: -8, rep: -4 }),
  T('rh_accident', 'Ressources humaines', 'urgent', 'Accident du travail', 'Un ouvrier est blessé sur la ligne de production.', [
    ['Indemniser et sécuriser le poste', { cash: -90, climate: 4, rep: 2 }],
    ['Minimiser l’incident', { rep: -6, climate: -5 }],
    ['Faire appel à un expert sécurité', { cash: -50, climate: 2 }, { cost: -1 }],
  ], { climate: -6, rep: -5 }),
  T('rh_recrutement', 'Ressources humaines', 'strategique', 'Pénurie de techniciens', 'Vous manquez de {x} techniciens qualifiés.', [
    ['Recruter à l’extérieur', { cash: -70, staff: 4 }, { attract: 2 }],
    ['Former du personnel interne', { cash: -50 }, { cost: -2 }],
    ['Externaliser la tâche', { cost: 3 }],
  ], { attract: -2 }),
  T('rh_horaires', 'Ressources humaines', 'routine', 'Demande d’horaires flexibles', 'Les salariés demandent des horaires plus souples.', [
    ['Accepter pour tous', { climate: 4 }],
    ['Lancer un pilote', { cash: -10, climate: 2 }],
    ['Refuser', { climate: -3 }],
  ], { climate: -2 }),

  T('it_intrusion', 'Informatique', 'urgent', 'Intrusion détectée', 'Un accès suspect a été repéré sur votre réseau.', [
    ['Audit complet et verrouillage', { cash: -80, rep: 1 }],
    ['Correctif rapide', { cash: -20 }, { cash: -150 }],
    ['Ne rien faire', { rep: -4, cash: -100 }],
  ], { rep: -4, cash: -100 }),
  T('it_erp', 'Informatique', 'strategique', 'Logiciel de gestion obsolète', 'Votre ERP a plus de dix ans et plante de plus en plus.', [
    ['Migrer vers un nouveau système', { cash: -150 }, { cost: -4 }],
    ['Patcher l’existant', { cash: -30 }, { cost: 2 }],
    ['Reporter', { cost: 2 }],
  ], { cost: 3 }),
  T('it_panne', 'Informatique', 'urgent', 'Panne de serveur', 'Le serveur principal est hors service au pire moment.', [
    ['Basculer sur la sauvegarde', { cash: -40 }],
    ['Cloud d’urgence', { cash: -80, rep: 1 }],
    ['Attendre la réparation', { attract: -5 }],
  ], { attract: -5 }),
  T('it_fuite', 'Informatique', 'piege', 'Fuite de données clients', 'Des données de {x} 000 clients ont été exposées.', [
    ['Informer les clients tout de suite', { rep: -3 }, { rep: 2 }],
    ['Garder le silence', {}, { rep: -15 }],
    ['Informer et offrir une protection', { cash: -60, rep: 1 }],
  ], { rep: -10 }),
  T('it_appli', 'Informatique', 'strategique', 'Application mobile pour les clients', 'Vos clients réclament une application mobile.', [
    ['Développer en interne', { cash: -100 }, { attract: 4 }],
    ['Confier à un prestataire', { cash: -60 }, { attract: 2 }],
    ['Pas maintenant', {}],
  ], {}),
  T('it_licences', 'Informatique', 'piege', 'Licences logicielles non régularisées', 'Plusieurs postes utilisent des logiciels sans licence valide.', [
    ['Régulariser', { cash: -50 }],
    ['Ignorer', {}, { cash: -120, rep: -4 }],
    ['Passer au logiciel libre', { cash: -25 }, { cost: -1 }],
  ], { cash: -120, rep: -4 }),

  T('mk_rival', 'Marketing', 'urgent', 'Campagne agressive d’un concurrent', 'Un concurrent inonde le marché de publicités.', [
    ['Contre-attaquer', { cash: -100, attract: 4 }],
    ['Promotion ciblée', { cash: -30, attract: 3, cost: 2 }],
    ['Maintenir le cap', { attract: -3 }],
  ], { attract: -3 }),
  T('mk_influence', 'Marketing', 'piege', 'Partenariat avec un influenceur', 'Un influenceur très suivi propose de présenter vos produits.', [
    ['Signer', { cash: -50, attract: 3, rep: 1 }, { rep: -6 }],
    ['Contrat court et encadré', { cash: -25, attract: 1 }],
    ['Refuser', {}],
  ], {}),
  T('mk_polemique', 'Marketing', 'urgent', 'Polémique sur les réseaux', 'Une publication critique contre vous devient virale.', [
    ['Excuses publiques', { rep: 2, cash: -20 }],
    ['Nier les faits', { rep: -5 }, { rep: -3 }],
    ['Contre-campagne', { cash: -60, rep: 3 }],
  ], { rep: -6 }),
  T('mk_etude', 'Marketing', 'routine', 'Étude de marché', 'Un cabinet propose une étude sur les attentes des clients.', [
    ['Acheter l’étude', { cash: -40 }, { attract: 2 }],
    ['Faire une enquête interne', { cash: -10 }, { attract: 1 }],
    ['Ignorer', {}],
  ], {}),
  T('mk_salon', 'Marketing', 'routine', 'Salon professionnel à {ville}', 'Un grand salon réunit vos clients et vos concurrents.', [
    ['Stand premium', { cash: -90, attract: 4 }],
    ['Stand simple', { cash: -30, attract: 1 }],
    ['Ne pas participer', { attract: -2 }],
  ], { attract: -2 }),
  T('mk_emballage', 'Marketing', 'strategique', 'Emballage écologique', 'Vos clients demandent un emballage plus respectueux de l’environnement.', [
    ['Changer tous les emballages', { cash: -60, rep: 3, cost: 1 }, { cost: -1 }],
    ['Gamme limitée', { cash: -25, rep: 1 }],
    ['Ne rien changer', {}],
  ], {}),

  T('fi_credit', 'Finance', 'strategique', 'Ligne de crédit proposée', 'Votre banque propose une ligne de crédit.', [
    ['Accepter le montant maximal', { cash: 250 }, { cash: -40 }],
    ['Négocier un montant réduit', { cash: 150 }, { cash: -15 }],
    ['Refuser', {}],
  ], {}),
  T('fi_impaye', 'Finance', 'urgent', 'Un gros client ne paie pas', 'Un client important a {x} mois de retard de paiement.', [
    ['Accorder un délai', { cash: -60 }, { cash: 100 }],
    ['Lancer une procédure', { cash: -30, rep: -2 }, { cash: 120 }],
    ['Relancer simplement', {}, { cash: 40 }],
  ], { cash: -50 }),
  T('fi_fiscal', 'Finance', 'urgent', 'Contrôle fiscal', 'L’administration fiscale annonce un contrôle.', [
    ['Coopérer pleinement', { cash: -40 }],
    ['Contester les redressements', { cash: -80 }, { cash: 60 }],
    ['Se faire assister par un cabinet', { cash: -60, rep: 1 }],
  ], { cash: -150, rep: -3 }),
  T('fi_change', 'Finance', 'strategique', 'Variation des devises', 'Vos matières importées sont payées en devises étrangères.', [
    ['Acheter une couverture', { cash: -35 }, { cost: -3 }],
    ['Ne rien faire', {}, { cost: 4 }],
    ['Constituer un stock', { cash: -70 }, { cost: -2 }],
  ], { cost: 4 }),
  T('fi_dividendes', 'Finance', 'routine', 'Les actionnaires réclament un dividende', 'Les actionnaires veulent être rémunérés.', [
    ['Verser un dividende', { cash: -150, rep: 3 }],
    ['Dividende réduit', { cash: -60 }],
    ['Refuser', { rep: -3 }],
  ], { rep: -3 }),
  T('fi_placement', 'Finance', 'piege', 'Placement « à rendement garanti »', 'Un courtier propose un rendement de 25 % garanti.', [
    ['Investir', { cash: -100 }, { cash: -180 }],
    ['Refuser', {}],
    ['Demander une contre-expertise', { cash: -10 }],
  ], {}),

  T('pr_machine', 'Production', 'urgent', 'Machine critique en panne', 'Une machine essentielle s’est arrêtée.', [
    ['Réparer en urgence', { cash: -90 }],
    ['Remplacer la machine', { cash: -200, attract: 1 }, { cost: -5 }],
    ['Produire avec une seule ligne', { attract: -6 }],
  ], { attract: -6 }),
  T('pr_fournisseur', 'Production', 'routine', 'Un fournisseur augmente ses tarifs', 'Votre principal fournisseur relève ses prix.', [
    ['Accepter', { cost: 4 }],
    ['Changer de fournisseur', { cash: -60, cost: 1 }, { cost: -2 }],
    ['Constituer un stock', { cash: -80 }, { cost: -3 }],
  ], { cost: 4 }),
  T('pr_lot', 'Production', 'piege', 'Lot défectueux', 'Un lot important présente un défaut de qualité.', [
    ['Rappeler et remplacer', { cash: -100 }, { rep: 1 }],
    ['Expédier quand même', {}, { rep: -14 }],
    ['Détruire le lot', { cash: -60 }],
  ], { rep: -8 }),
  T('pr_securite', 'Production', 'routine', 'Inspection de sécurité', 'Une inspection est prévue sur le site.', [
    ['Investir dans la sécurité', { cash: -90, climate: 3 }],
    ['Se mettre au minimum', { cash: -20 }, { climate: -4 }],
    ['Ne rien faire', {}],
  ], { climate: -4, cash: -60 }),
  T('pr_energie', 'Production', 'strategique', 'Coût de l’énergie', 'Les coupures et le prix de l’énergie pèsent sur l’usine.', [
    ['Installer du solaire', { cash: -140 }, { cost: -5 }],
    ['Groupe électrogène', { cash: -30, cost: 3 }],
    ['Réduire les horaires', { attract: -2 }],
  ], { cost: 2 }),
  T('pr_maintenance', 'Production', 'routine', 'Arrêt de maintenance planifié', 'La maintenance annuelle approche.', [
    ['Arrêter et entretenir', { cash: -50, attract: -1 }, { cost: -3 }],
    ['Reporter', {}, { cost: 5 }],
    ['Maintenance partielle', { cash: -25 }, { cost: 1 }],
  ], { cost: 3 }),

  T('co_remise', 'Commercial', 'strategique', 'Un gros client exige une remise', 'Un grand client réclame {x} % de remise pour un contrat important.', [
    ['Accepter', { cash: 180, cost: 2 }],
    ['Contre-proposer', { cash: 90 }],
    ['Refuser', {}],
  ], {}),
  T('co_exclusif', 'Commercial', 'strategique', 'Un distributeur exige l’exclusivité', 'Un distributeur veut la exclusivité sur la région de {ville}.', [
    ['Accepter', { attract: 3 }, { attract: -2 }],
    ['Refuser', {}],
    ['Exclusivité limitée dans le temps', { attract: 1 }],
  ], {}),
  T('co_export', 'Commercial', 'strategique', 'Opportunité d’export', 'Un marché voisin s’ouvre à vos produits.', [
    ['Lancer une prospection', { cash: -70 }, { cash: 160 }],
    ['Passer par un agent', { cash: -30 }, { cash: 70 }],
    ['Ne pas se lancer', {}],
  ], {}),
  T('co_retard', 'Commercial', 'urgent', 'Retards de livraison', 'Plusieurs clients se plaignent de livraisons tardives.', [
    ['Dédommager les clients', { cash: -50, rep: 3 }],
    ['S’excuser par écrit', { rep: 1 }],
    ['Ignorer', { attract: -3 }],
  ], { attract: -3 }),
  T('co_fidelite', 'Commercial', 'routine', 'Programme de fidélité', 'Vous pouvez lancer un programme de fidélité.', [
    ['Lancer pour tous', { cash: -60 }, { attract: 3 }],
    ['Phase de test', { cash: -20 }, { attract: 1 }],
    ['Ne pas lancer', {}],
  ], {}),
  T('co_guerre', 'Commercial', 'urgent', 'Guerre des prix', 'Un concurrent casse ses prix dans votre région.', [
    ['Aligner vos prix', { cash: -80, attract: 3 }],
    ['Maintenir les prix', { attract: -4 }],
    ['Offre groupée', { cash: -30, attract: 2 }],
  ], { attract: -4 }),
];

const byPost = (post) => LIB.filter((t) => t.post === post);

function instantiate(t, r, scale) {
  const x = 3 + Math.floor(r() * 12);
  const nom = NOMS[Math.floor(r() * NOMS.length)];
  const ville = VILLES[Math.floor(r() * VILLES.length)];
  const f = (s) => String(s).replace(/\{x\}/g, x).replace(/\{nom\}/g, nom).replace(/\{ville\}/g, ville);
  const k = scale * (0.8 + 0.4 * r());
  const fx = (o) => {
    const out = {};
    for (const key of Object.keys(o || {})) out[key] = key === 'cash' ? Math.round(o[key] * 1000 * k) : o[key];
    return out;
  };
  return {
    title: f(t.title),
    body: f(t.body),
    options: t.options.map((o) => ({ l: o.l, now: fx(o.now), next: fx(o.next) })),
    ignore: fx(t.ignore),
  };
}

module.exports = { LIB, byPost, instantiate };
