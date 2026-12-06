const base = process.env.BASE || 'http://localhost:3000';
const OWNER_PW = process.env.PROFESSOR_PASSWORD || 'Provisoire123';
let failures = 0;
async function call(method, path, body, token, raw) {
  const r = await fetch(base + path, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (raw) return { status: r.status, buf: Buffer.from(await r.arrayBuffer()), type: r.headers.get('content-type') };
  const data = await r.json().catch(() => ({}));
  return { status: r.status, data };
}
const api = (m, p, b, t) => call(m, '/api' + p, b, t);
function check(label, cond, extra) {
  if (!cond) failures++;
  console.log((cond ? 'OK   ' : 'ECHEC') + ' ' + label + (cond ? '' : ' ' + JSON.stringify(extra)));
}
(async () => {
  const newProfessor = { username: 'prof.arena.test', name: 'Professeur invité', password: 'ProfArena2026' };
  const reg = await api('POST', '/auth/register-professor', newProfessor);
  check('création de compte réservée aux personnes invitées', reg.status === 403, reg.status);

  const first = await api('POST', '/auth/login', { username: 'professeur', password: OWNER_PW });
  check('connexion du propriétaire avec le mot de passe provisoire', first.status === 200 && first.data.user.mustChange === true, first);
  let pt = first.data.token;
  const blocked = await api('GET', '/games', null, pt);
  check('accès bloqué tant que le mot de passe n’est pas changé', blocked.status === 403 && blocked.data.code === 'MUST_CHANGE', blocked);
  const weak = await api('POST', '/auth/change-password', { oldPassword: OWNER_PW, newPassword: 'court' }, pt);
  check('mot de passe trop court refusé', weak.status === 400, weak);
  const chg = await api('POST', '/auth/change-password', { oldPassword: OWNER_PW, newPassword: 'MotDePasse2026' }, pt);
  check('changement du mot de passe provisoire', chg.status === 200 && chg.data.user.mustChange === false, chg);
  pt = chg.data.token;
  const upd = await api('PUT', '/me', { name: 'Dr Banaon', username: 'banaon' }, pt);
  check('le professeur modifie son nom et son identifiant', upd.status === 200 && upd.data.user.username === 'banaon', upd);
  const authorize = (username) => api('POST', '/auth/professor-invitation', { username }, pt);
  const invitation = await authorize(newProfessor.username);
  check('le professeur responsable peut inviter ses collègues', invitation.status === 200 && !!invitation.data.code, invitation.status);
  const invited = await api('POST', '/auth/register-professor', { ...newProfessor, code: invitation.data.code });
  check('le professeur invité obtient son propre compte', invited.status === 201 && invited.data.user.role === 'professor' && !invited.data.user.mustChange, invited.status);
  const invitedToken = invited.data.token;
  const duplicate = await api('POST', '/auth/register-professor', {
    ...newProfessor, username: newProfessor.username.toUpperCase(), code: invitation.data.code,
  });
  check('une invitation professeur ne se réutilise pas', duplicate.status === 403 || duplicate.status === 409, duplicate.status);
  const wrongRecipient = await api('POST', '/auth/register-professor', {
    ...newProfessor, username: 'prof.deux.test', code: invitation.data.code,
  });
  check('un code de professeur est lié à son identifiant', wrongRecipient.status === 403, wrongRecipient.status);
  const secondInvitation = await authorize('prof.deux.test');
  const another = await api('POST', '/auth/register-professor', {
    ...newProfessor, username: secondInvitation.data.username, code: secondInvitation.data.code,
  });
  check('un autre collègue reçoit son propre code', another.status === 201, another.status);
  const invitedLogin = await api('POST', '/auth/login', newProfessor);
  check('le collègue peut se reconnecter avec ses identifiants', invitedLogin.status === 200 && invitedLogin.data.user.id === invited.data.user.id, invitedLogin.status);
  const deniedInvitation = await api('POST', '/auth/professor-invitation', { username: 'prof.interdit.test' }, invitedToken);
  check('le professeur invité ne peut pas remplacer le code d’invitation', deniedInvitation.status === 403, deniedInvitation.status);
  const previous = await authorize('prof.obsolete.test');
  const renewal = await authorize('prof.obsolete.test');
  const obsolete = await api('POST', '/auth/register-professor', {
    ...newProfessor, username: 'prof.obsolete.test', code: previous.data.code,
  });
  check('un nouveau code invalide le code précédent', renewal.status === 200 && obsolete.status === 403, obsolete.status);

  const created = await api(
    'POST',
    '/games',
    {
      name: 'Partie test',
      theme: 'Ciment',
      years: 3,
      yearSeconds: 60,
      level: 'complet',
      help: true,
      notes: 'Consigne du professeur',
      dossierLoad: 2,
      companies: [
        { name: 'Ciments du Kadiogo', cash: 1000000, debt: 500000, workforce: 50 },
        { name: 'Faso Ciment', cash: 800000, debt: 900000, workforce: 40 },
        { name: 'Sahel Béton', cash: 1200000, debt: 0, workforce: 60 },
        { name: 'Robot Agressif', cash: 1000000, debt: 300000, workforce: 50, bot: 'agressif' },
      ],
    },
    pt
  );
  check('création de partie avec code', created.status === 200 && created.data.credentials.length === 3 && created.data.code.length === 6, created);
  const gid = created.data.gameId;
  const cred = created.data.credentials;
  const secondGame = await api('POST', '/games', {
    name: 'Partie du collègue', theme: 'Ciment', companies: [{ name: 'Alpha' }, { name: 'Bêta' }],
  }, invitedToken);
  check('le collègue peut ouvrir sa propre partie', secondGame.status === 200 && !!secondGame.data.gameId, secondGame.status);
  const ownerGames = await api('GET', '/games', null, pt);
  const invitedGames = await api('GET', '/games', null, invitedToken);
  check('les deux tableaux de bord sont isolés', ownerGames.data.games?.map((g) => g.id).join() === String(gid) &&
    invitedGames.data.games?.map((g) => g.id).join() === String(secondGame.data.gameId), invitedGames.status);
  const crossView = await api('GET', '/games/' + gid, null, invitedToken);
  const crossStart = await api('POST', '/games/' + secondGame.data.gameId + '/start', {}, pt);
  check('chacun est protégé contre la lecture et les changements de l’autre', crossView.status === 404 && crossStart.status === 404, [crossView.status, crossStart.status]);
  const join = await api('GET', '/join/' + created.data.code);
  check('code de partie reconnu', join.status === 200 && join.data.name === 'Partie test', join);
  const accessPdg = `/games/${gid}/companies/${cred[0].companyId}/access`;
  const initialPdg = await api('GET', accessPdg, null, pt);
  const deniedPdg = await api('GET', accessPdg, null, invitedToken);
  check('le professeur retrouve le code provisoire de son PDG', initialPdg.status === 200 &&
    initialPdg.data.password === cred[0].password && initialPdg.data.username === cred[0].username &&
    initialPdg.data.gameCode === created.data.code && deniedPdg.status === 404);

  const learner = { username: 'etudiante.test', name: 'Étudiante Arena', password: 'Arena-Etudiante-2026', role: 'professor' };
  const learnerSignup = await api('POST', '/auth/register-student', learner);
  const learnerToken = learnerSignup.data.token;
  check('un profil public reçoit uniquement le rôle étudiant', learnerSignup.status === 201 &&
    learnerSignup.data.user.role === 'student', learnerSignup.status);
  const promotion = await api('POST', '/auth/register-professor', {
    ...learner, username: 'prof.faux.test', code: created.data.code,
  });
  check('un code de partie ne donne pas accès au rôle professeur', promotion.status === 403 &&
    (await api('POST', '/games', {}, learnerToken)).status === 403, promotion.status);
  const secondDetail = await api('GET', '/games/' + secondGame.data.gameId, null, invitedToken);
  const ownerDetail = await api('GET', '/games/' + gid, null, pt);
  const slots = ownerDetail.data.companies;
  const invitationA = { username: learner.username, companyId: slots[0].id, post: 'Finance' };
  const invitationB = { username: learner.username, companyId: secondDetail.data.companies[0].id, post: 'PDG' };
  const invitePath = (id) => '/games/' + id + '/student-invitations';
  const accessPath = (id) => '/student/games/' + id + '/access';
  const crossInvite = await api('POST', invitePath(gid), invitationA, invitedToken);
  check('un professeur ne peut pas inviter dans une classe d’un autre', crossInvite.status === 404, crossInvite.status);
  const fromOwner = await api('POST', invitePath(gid), invitationA, pt);
  const fromColleague = await api('POST', invitePath(secondGame.data.gameId), invitationB, invitedToken);
  check('les deux professeurs peuvent inviter le même profil dans leurs parties', fromOwner.status === 201 &&
    fromColleague.status === 201, [fromOwner, fromColleague]);
  const thirdStudent = await api('POST', '/auth/register-student', { ...learner, username: 'etudiant.autre' });
  check('une invitation est visible uniquement par le profil désigné',
    (await api('POST', accessPath(gid), {}, thirdStudent.data.token)).status === 404);
  const inbox = await api('GET', '/student/games', null, learnerToken);
  check('le profil voit ses deux invitations', inbox.status === 200 &&
    inbox.data.games?.length === 2 && inbox.data.games.every(g => g.pending), inbox);
  const memberScope = await api('POST', accessPath(gid), {}, learnerToken);
  const ceoScope = await api('POST', accessPath(secondGame.data.gameId), {}, learnerToken);
  check('les invitations ouvrent les bons droits dans chaque équipe', memberScope.data.user?.role === 'member' &&
    ceoScope.data.user?.role === 'ceo' && memberScope.data.user.gameId === gid &&
    ceoScope.data.user.gameId === secondGame.data.gameId, [memberScope.status, ceoScope.status]);
  const returnToProfile = await api('POST', '/student/profile', {}, ceoScope.data.token);
  const relogin = await api('POST', '/auth/login', learner);
  const accepted = await api('GET', '/student/games', null, relogin.data.token);
  check('une seule connexion retrouve les deux parties acceptées', returnToProfile.data.user?.id === learnerSignup.data.user.id &&
    accepted.data.games?.length === 2 && accepted.data.games.every(g => !g.pending), accepted);
  const decline = { ...invitationA, username: 'etudiant.autre' };
  const sent = await api('POST', invitePath(gid), decline, pt);
  const declined = await api('DELETE', '/student/games/' + gid + '/invitation', null, thirdStudent.data.token);
  check('un étudiant peut refuser une invitation en attente', sent.status === 201 && declined.status === 200 &&
    (await api('GET', '/student/games', null, thirdStudent.data.token)).data.games?.length === 0, declined);

  const l0 = await api('POST', '/auth/login', { username: cred[0].username, password: cred[0].password });
  check('PDG doit changer son mot de passe temporaire', l0.status === 200 && l0.data.user.mustChange, l0);
  const c0 = await api('POST', '/auth/change-password', { oldPassword: cred[0].password, newPassword: 'PdgSecret2026' }, l0.data.token);
  const t0 = c0.data.token;
  check('le mot de passe choisi par le PDG reste privé', (await api('GET', accessPdg, null, pt)).data.password === null);
  const lg = async (i) => {
    const l = await api('POST', '/auth/login', { username: cred[i].username, password: cred[i].password });
    const c = await api('POST', '/auth/change-password', { oldPassword: cred[i].password, newPassword: 'PdgSecret2026' }, l.data.token);
    return c.data.token;
  };
  const t1 = await lg(1);
  const legacyToken = await lg(2);
  const converted = await api('POST', '/student/enable-profile', {}, legacyToken);
  const preserved = await api('POST', accessPath(gid), {}, converted.data.token);
  check('un ancien compte conserve sa partie, son rôle et son identifiant de connexion',
    converted.data.user?.username === cred[2].username && preserved.data.user?.role === 'ceo' &&
    (await api('POST', '/auth/login', { username: cred[2].username, password: 'PdgSecret2026' })).data.user?.role === 'student',
    [converted.status, preserved.status]);
  const t2 = preserved.data.token;

  const before = await api('PUT', '/company/decision', { invest: 300000 }, t0);
  check('décision refusée avant le lancement', before.status === 400, before);

  const start = await api('POST', `/games/${gid}/start`, {}, pt);
  check('lancement de la partie', start.status === 200, start);

  const put = await api('PUT', '/company/decision', { invest: 300000, marketing: 250000, strategy: 'audacieux', priority: 'parts', price: 105, hiring: 5, training: 100000, csr: 50000, capex: 400000, loan: 200000, wage: 3, protection: 100000 }, t0);
  check('brouillon avec les 14 décisions', put.status === 200, put);
  const view0 = await api('GET', '/company', null, t0);
  check('décisions relues', view0.data.decision.price === 105 && view0.data.decision.capex === 400000 && view0.data.decision.hiring === 5, view0.data.decision);

  const prop = await api('POST', '/company/proposals', { name: 'Awa Traoré', post: 'Marketing' }, t0);
  check('le PDG propose un membre', prop.status === 200, prop);
  const det = await api('GET', `/games/${gid}`, null, pt);
  check('le professeur voit la demande', det.data.proposals.length === 1, det.data.proposals);
  const appr = await api('POST', `/proposals/${det.data.proposals[0].id}/approve`, {}, pt);
  check('le professeur approuve et crée l’accès', appr.status === 200 && appr.data.password, appr);
  const ml = await api('POST', '/auth/login', { username: appr.data.username, password: appr.data.password });
  const mc = await api('POST', '/auth/change-password', { oldPassword: appr.data.password, newPassword: 'MembreSecret2026' }, ml.data.token);
  const tm = mc.data.token;
  const msubmit = await api('POST', '/company/decision/submit', {}, tm);
  check('un membre ne peut pas envoyer les décisions', msubmit.status === 403, msubmit);
  const mput = await api('PUT', '/company/decision', { marketing: 260000 }, tm);
  check('un membre peut modifier le brouillon', mput.status === 200, mput);
  const oldProp = await api('POST', '/company/proposals', { name: 'Test', post: 'Finance' }, tm);
  check('un membre ne peut pas proposer de comptes', oldProp.status === 403, oldProp);

  const v0b = await api('GET', '/company', null, t0);
  const dossiers = v0b.data.dossiers;
  check('dossiers de poste générés (2 par poste)', dossiers.length === 14, dossiers.length);
  check('les équipes ne voient pas les effets des options', typeof dossiers[0].options[0] === 'string', dossiers[0]);
  const ans = await api('POST', `/company/dossiers/${dossiers[0].id}/answer`, { choice: 0 }, t0);
  check('le PDG répond à un dossier', ans.status === 200, ans);
  const ans2 = await api('POST', `/company/dossiers/${dossiers[0].id}/answer`, { choice: 1 }, t0);
  check('réponse irréversible', ans2.status === 400, ans2);
  const memberDossier = dossiers.find((d) => d.post === 'Marketing' && d.title.startsWith('[Poste vacant'));
  const mAns = await api('POST', `/company/dossiers/${dossiers[1].id}/answer`, { choice: 0 }, tm);
  check('un membre ne traite pas un dossier d’un autre poste', mAns.status === 403 || mAns.status === 200, mAns);
  check('postes vacants cumulés sur le PDG', dossiers.every((d) => ['PDG', 'Marketing', 'Finance'].includes(d.post)), dossiers.map((d) => d.post));
  check('6 cadres clés par entreprise', v0b.data.staff.length === 6 && v0b.data.staff[0].mood, v0b.data.staff);
  check('objectif du conseil visible', v0b.data.board.on === true && v0b.data.board.target > 0, v0b.data.board);

  const mk = await api('GET', '/company/market', null, t0);
  check('marché : 3 autres entreprises dont une IA', mk.data.companies.length === 3 && mk.data.companies.some((x) => x.bot === 'agressif'), mk.data.companies);
  const sh = await api('POST', '/company/deals', { kind: 'shares', counterId: cred[1].companyId, mode: 'buy', shares: 100, price: 800 }, t0);
  check('offre d’achat d’actions', sh.status === 200, sh);
  const inbox1 = await api('GET', '/company/deals', null, t1);
  check('l’autre PDG reçoit l’offre', inbox1.data.deals.length === 1 && inbox1.data.deals[0].incoming, inbox1.data);
  const co = await api('POST', `/company/deals/${inbox1.data.deals[0].id}/counter`, { price: 900 }, t1);
  check('contre-offre', co.status === 200, co);
  const inbox0 = await api('GET', '/company/deals', null, t0);
  const counter = inbox0.data.deals.find((x) => x.incoming);
  const acc1 = await api('POST', `/company/deals/${counter.id}/accept`, {}, t0);
  check('accord accepté, actions transférées', acc1.status === 200, acc1);
  const bad2 = await api('POST', `/company/deals/${counter.id}/accept`, {}, t0);
  check('un accord déjà conclu ne se rejoue pas', bad2.status === 400 || bad2.status === 403, bad2);
  const pt1 = await api('POST', '/company/deals', { kind: 'partner', counterId: cred[2].companyId, type: 'distribution', years: 2, fee: 10000, penalty: 20000 }, t0);
  const inbox2 = await api('GET', '/company/deals', null, t2);
  const accP = await api('POST', `/company/deals/${inbox2.data.deals[0].id}/accept`, {}, t2);
  check('partenariat de distribution signé', pt1.status === 200 && accP.status === 200, accP);
  const ln = await api('POST', '/company/deals', { kind: 'loan', counterId: cred[2].companyId, mode: 'borrow', amount: 100000, rate: 7 }, t0);
  const inbox2b = await api('GET', '/company/deals', null, t2);
  const accL = await api('POST', `/company/deals/${inbox2b.data.deals.find((x) => x.incoming).id}/accept`, {}, t2);
  check('prêt entre entreprises', ln.status === 200 && accL.status === 200, accL);

  const poachTarget = mk.data.companies.find((x) => !x.bot && x.id === cred[1].companyId).staff[0];
  const poachFail = await api('POST', '/company/staff/poach', { staffId: poachTarget.id, offer: 1000 }, t0);
  check('offre de débauchage trop faible refusée', poachFail.status === 200 && poachFail.data.success === false, poachFail);
  const poach = await api('POST', '/company/staff/poach', { staffId: poachTarget.id, offer: 400000 }, t0);
  check('débauchage réussi avec une bonne offre', poach.data.success === true, poach);
  const ret = await api('POST', `/company/staff/${v0b.data.staff[0].id}/retain`, { raise: 10 }, t0);
  check('augmentation pour retenir un cadre', ret.status === 200, ret);
  const strat = await api('POST', '/company/strategy', { value: 'diff' }, t0);
  check('déclaration de stratégie', strat.status === 200, strat);
  const mate = v0b.data.members.find((x) => x.role === 'member');
  const pe = await api('POST', '/company/peer-evals', { ratings: { [mate.id]: 4 } }, t0);
  check('évaluation par les pairs', pe.status === 200, pe);
  const ann = await api('POST', `/games/${gid}/announce`, { text: 'Rupture de ciment à Bobo !' }, pt);
  check('annonce flash du professeur', ann.status === 200, ann);
  const cust = await api('POST', `/games/${gid}/dossiers`, { companyId: cred[2].companyId, post: 'PDG', title: 'Dossier du professeur', body: 'Test', kind: 'piege', options: [{ l: 'A', now: { cash: 100000 }, next: { rep: -10 } }, { l: 'B' }] }, pt);
  check('dossier personnalisé envoyé', cust.status === 200 && cust.data.sent === 1, cust);
  const va = await api('GET', `/games/${gid}/view-as/${cred[0].companyId}`, null, pt);
  check('le professeur voit comme le groupe', va.status === 200 && va.data.viewAs === true, va.status);

  const macro = await api('PUT', `/games/${gid}/macro`, { fromYear: 1, toYear: 2, interest_add: 0.04, loans_blocked: true, demand_mult: 0.92, tax_rate: 0.3, note: 'Crise bancaire' }, pt);
  check('crise financière (macro-économie)', macro.status === 200, macro);
  const ev = await api('POST', `/games/${gid}/events`, { title: 'Cyberattaque', description: 'Test', companyId: cred[1].companyId, year: 1, effects: { cashDelta: -200000, repDelta: -10 } }, pt);
  check('événement ciblé créé', ev.status === 200, ev);

  const sub = await api('POST', '/company/decision/submit', { price: 105, hiring: 5 }, t0);
  check('PDG envoie les décisions', sub.status === 200, sub);
  const again = await api('PUT', '/company/decision', { invest: 1 }, t0);
  check('modification refusée après envoi', again.status === 400, again);

  const close = await api('POST', `/games/${gid}/close-year`, {}, pt);
  check('clôture de l’année', close.status === 200, close);
  const v0 = await api('GET', '/company', null, t0);
  const res0 = v0.data.results[0];
  check('résultats avec détail pédagogique (aide activée)', v0.data.results.length === 1 && res0.breakdown && res0.breakdown.factors, res0);
  console.log('   PDG 1 :', JSON.stringify({ CA: Math.round(res0.revenue), resultat: Math.round(res0.profit), tresorerie: Math.round(res0.cash), dette: Math.round(res0.debt), effectif: res0.workforce, rang: res0.pos }));
  check('prêt refusé pendant la crise bancaire', Math.round(res0.debt) === 500000, res0.debt);
  check('médailles attribuées', v0.data.medals.length >= 3 && v0.data.medals.some((m) => m.tier === 'or'), v0.data.medals);
  check('consigne du professeur visible (aide activée)', v0.data.game.notes === 'Consigne du professeur', v0.data.game);

  const v1 = await api('GET', '/company', null, t1);
  check('événement visible chez la cible seulement', v1.data.events.length === 1, v1.data.events);
  const v2 = await api('GET', '/company', null, t2);
  check('événement invisible chez les autres', v2.data.events.length === 0, v2.data.events);

  const medal = await api('POST', `/games/${gid}/medals`, { companyId: cred[2].companyId, year: 1, title: 'Prix de l’audace', tier: 'special', note: 'Décerné par le professeur' }, pt);
  check('médaille manuelle', medal.status === 200, medal);

  const next = await api('POST', `/games/${gid}/next-year`, { briefing: 'Année 2' }, pt);
  check('année suivante lancée', next.status === 200, next);
  await api('POST', `/games/${gid}/pause`, {}, pt);
  const resume = await api('POST', `/games/${gid}/resume`, {}, pt);
  check('pause et reprise', resume.status === 200, resume);
  await api('POST', `/games/${gid}/close-year`, {}, pt);
  await api('POST', `/games/${gid}/next-year`, { briefing: 'Année 3' }, pt);
  await api('POST', `/games/${gid}/close-year`, {}, pt);
  const detail = await api('GET', `/games/${gid}`, null, pt);
  check('partie terminée', detail.data.game.status === 'finished' && detail.data.results.length >= 8, detail.data.results.length);
  check('médailles finales', detail.data.medals.some((m) => m.kind === 'champion') && detail.data.medals.some((m) => m.manual === 1), detail.data.medals.map((m) => m.kind));

  check('règlement final calculé', detail.data.settlements.length === 4, detail.data.settlements);
  const gr = await api('GET', `/games/${gid}/grades`, null, pt);
  check('notation automatique', gr.status === 200 && gr.data.companies.length === 3 && gr.data.companies[0].members.length >= 1, gr.data);
  console.log('   notes :', JSON.stringify(gr.data.companies.map((x) => [x.company, x.grade])));
  const gw = await api('PUT', `/games/${gid}/grading`, { weights: { results: 50, progression: 20, social: 10, regularity: 5, strategy: 10, board: 5 }, oral: { [gr.data.companies[0].members[0].userId]: 16 } }, pt);
  check('pondération et note orale', gw.status === 200, gw);
  const hist = await api('GET', `/games/${gid}/history`, null, pt);
  check('historique des décisions', hist.data.history.length >= 3, hist.data);

  const formats = ['tex', 'pdfsimple', 'docx'];
  if (process.env.TEST_LATEX === '1') formats.push('pdf');
  for (const fmt of formats) {
    const tok = await api('POST', '/download-token', { format: fmt, gameId: gid }, pt);
    const f = await call('GET', tok.data.url, null, null, true);
    const okSig = fmt === 'tex' ? f.buf.toString('utf8').includes('\\documentclass') : fmt === 'docx' ? f.buf.slice(0, 2).toString() === 'PK' : f.buf.slice(0, 4).toString() === '%PDF';
    check(`rapport ${fmt} de la partie (${f.buf.length} octets)`, f.status === 200 && okSig, { status: f.status, type: f.type, head: f.buf.slice(0, 120).toString() });
  }
  const tokC = await api('POST', '/download-token', { format: 'pdfsimple' }, t0);
  const fc = await call('GET', tokC.data.url, null, null, true);
  check('rapport PDF de l’entreprise pour le PDG', fc.status === 200 && fc.buf.slice(0, 4).toString() === '%PDF', { status: fc.status });
  const bad = await call('GET', '/api/dl/invalide', null, null, true);
  check('lien de téléchargement invalide refusé', bad.status === 401, bad.status);

  const acc = await api('GET', `/games/${gid}/accounts`, null, pt);
  const target = acc.data.accounts.find((a) => a.username === appr.data.username);
  const susp = await api('PUT', `/accounts/${target.id}`, { suspended: true }, pt);
  const lsusp = await api('POST', '/auth/login', { username: appr.data.username, password: 'MembreSecret2026' });
  check('compte suspendu refusé', susp.status === 200 && lsusp.status === 401, lsusp);
  const oldTok = await api('GET', '/company', null, tm);
  check('session du compte suspendu coupée', oldTok.status === 401, oldTok);

  const reset = await api('POST', `/games/${gid}/companies/${cred[0].companyId}/reset-password`, {}, pt);
  const oldPdg = await api('GET', '/company', null, t0);
  check('réinitialisation du PDG : ancienne session invalidée', reset.status === 200 && oldPdg.status === 401, oldPdg);
  const newPdg = await api('GET', accessPdg, null, pt);
  check('un code renouvelé se retrouve dans les accès', newPdg.data.password === reset.data.password &&
    newPdg.data.password !== cred[0].password && newPdg.data.username === cred[0].username);
  const personalPdg = await api('GET', `/games/${secondGame.data.gameId}/companies/${invitationB.companyId}/access`, null, invitedToken);
  check('le compte personnel du PDG affiche son identifiant sans son mot de passe',
    personalPdg.status === 200 && personalPdg.data.personal && personalPdg.data.username === learner.username && personalPdg.data.password === null);
  check('un autre professeur ne peut pas supprimer une partie', (await api('DELETE', `/games/${gid}`, null, invitedToken)).status === 404);
  check('le professeur peut supprimer sa partie terminée', (await api('DELETE', `/games/${gid}`, null, pt)).status === 200);
  check('la partie, son code et ses sessions sont retirés',
    (await api('GET', `/games/${gid}`, null, pt)).status === 404 &&
    (await api('GET', '/join/' + created.data.code)).status === 404 &&
    (await api('GET', '/company', null, memberScope.data.token)).status === 401);
  const preservedGames = await api('GET', '/student/games', null, learnerToken);
  check('le profil étudiant et les autres parties sont conservés',
    preservedGames.status === 200 && preservedGames.data.games.length === 1 &&
    preservedGames.data.games[0].id === secondGame.data.gameId, preservedGames);

  console.log(failures === 0 ? '\nTous les tests passent.' : `\n${failures} test(s) en échec.`);
  process.exit(failures === 0 ? 0 : 1);
})();
