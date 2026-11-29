const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFile } = require('child_process');
const db = require('./db');
const { slug } = require('./util');
const extras = require('./extras');

const STATUS = { draft: 'En préparation', running: 'Année en cours', paused: 'En pause', between: 'Année terminée', finished: 'Partie terminée' };
const TIER = { or: 'Or', argent: 'Argent', bronze: 'Bronze', special: 'Distinction' };
const LEVEL = { decouverte: 'Découverte', complet: 'Complet' };

const grp = (n) => {
  const neg = n < 0;
  const s = Math.abs(Math.round(n)).toString();
  let out = '';
  for (let i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 === 0) out += ' ';
    out += s[i];
  }
  return (neg ? '-' : '') + out;
};
const f1 = (n) => (n === null || n === undefined ? '-' : Number(n).toFixed(1).replace('.', ','));
const f0 = (n) => (n === null || n === undefined ? '-' : grp(n));

function collect(gid, opts = {}) {
  const g = db.prepare('SELECT * FROM games WHERE id=?').get(gid);
  const companies = db.prepare('SELECT * FROM companies WHERE game_id=? ORDER BY id').all(gid);
  const results = db
    .prepare('SELECT r.*, c.name AS company FROM results r JOIN companies c ON c.id=r.company_id WHERE c.game_id=? ORDER BY r.year, r.pos')
    .all(gid)
    .map((r) => ({ ...r, breakdown: r.breakdown ? JSON.parse(r.breakdown) : null }));
  let events = db.prepare('SELECT * FROM events WHERE game_id=? ORDER BY year, id').all(gid).map((e) => ({ ...e, effects: JSON.parse(e.effects || '{}') }));
  if (opts.forPlayer) {
    events = events.filter((e) => (!e.company_id || e.company_id === opts.companyId) && (e.announced ? e.year <= g.year : e.year < g.year || g.status === 'between' || g.status === 'finished'));
  }
  const medals = db
    .prepare('SELECT m.*, c.name AS company FROM medals m JOIN companies c ON c.id=m.company_id WHERE m.game_id=? ORDER BY m.year, m.id')
    .all(gid);
  const macros = db.prepare('SELECT * FROM macros WHERE game_id=? ORDER BY year').all(gid);
  const settlements = db
    .prepare('SELECT s.*, c.name AS company FROM settlements s JOIN companies c ON c.id=s.company_id WHERE s.game_id=? ORDER BY s.final_net DESC')
    .all(gid);
  const grades = !opts.forPlayer && !opts.companyId ? extras.grades(g) : null;
  return { g, companies, results, events, medals, macros, settlements, grades, companyId: opts.companyId || null, forPlayer: !!opts.forPlayer };
}

function outline(d) {
  const { g, companies, results, events, medals, macros, companyId, settlements, grades } = d;
  const me = companyId ? companies.find((c) => c.id === companyId) : null;
  const blocks = [];
  const date = new Date().toLocaleDateString('fr-FR');
  blocks.push({ t: 'title', text: 'BUSINESS WAR', sub: me ? `Rapport de l’entreprise ${me.name}` : 'Rapport de la partie', line: g.name });
  blocks.push({ t: 'h', level: 1, text: 'Informations générales' });
  blocks.push({
    t: 'table',
    head: ['Élément', 'Valeur'],
    align: 'll',
    rows: [
      ['Partie', g.name],
      ['Thème', g.theme || 'Libre'],
      ['Niveau', LEVEL[g.level] || g.level],
      ['État', STATUS[g.status] || g.status],
      ['Année en cours', `${g.year} sur ${g.years}`],
      ['Durée d’une année', `${Math.round(g.year_seconds / 60)} minutes`],
      ['Nombre d’entreprises', String(companies.length)],
      ['Rapport généré le', date],
    ],
  });

  const years = [...new Set(results.map((r) => r.year))];
  const lastYear = years.length ? Math.max(...years) : 0;
  if (lastYear) {
    blocks.push({ t: 'h', level: 1, text: `Classement après l’année ${lastYear}` });
    blocks.push({
      t: 'table',
      head: ['Rang', 'Entreprise', 'Valeur nette', 'Trésorerie', 'Dette', 'Part de marché', 'Réputation', 'Climat social'],
      align: 'rlrrrrrr',
      rows: results
        .filter((r) => r.year === lastYear)
        .map((r) => [String(r.pos), r.company, f0(r.net), f0(r.cash), f0(r.debt), f1(r.share) + ' %', f1(r.reputation), f1(r.climate)]),
    });
  }

  const mySet = (settlements || []).filter((s) => !me || s.company_id === me.id);
  if (mySet.length) {
    blocks.push({ t: 'h', level: 1, text: 'Règlement final' });
    blocks.push({
      t: 'table',
      head: ['Entreprise', 'Trésorerie finale', 'Dette payée', 'Actifs vendus', 'Part des fondateurs', 'Valeur des participations', 'Valeur finale', 'Faillite'],
      align: 'lrrrrrrl',
      rows: mySet.map((s) => [s.company, f0(s.cash), f0(s.bank_paid), f0(s.assets_sold), f1(s.founder_share * 100) + ' %', f0(s.holdings_value), f0(s.final_net), s.bankrupt ? 'Oui' : 'Non']),
    });
  }
  if (grades && grades.companies.length) {
    blocks.push({ t: 'h', level: 1, text: 'Notation' });
    blocks.push({
      t: 'table',
      head: ['Entreprise', 'Rang', 'Résultats', 'Progression', 'Social', 'Régularité', 'Stratégie', 'Conseil', 'Note /20'],
      align: 'lrrrrrrrr',
      rows: grades.companies.map((x) => [x.company, String(x.rank), x.parts.results + ' %', x.parts.progression + ' %', x.parts.social + ' %', x.parts.regularity + ' %', x.parts.strategy + ' %', x.parts.board + ' %', f1(x.grade)]),
    });
    for (const x of grades.companies) {
      blocks.push({ t: 'h', level: 2, text: `Notes individuelles : ${x.company}` });
      blocks.push({ t: 'table', head: ['Membre', 'Poste', 'Activité', 'Évaluation des pairs', 'Oral', 'Note /20'], align: 'llrrrr', rows: x.members.map((m) => [m.name, m.post || '', m.activity + ' %', m.peer === null ? '-' : f1(m.peer) + ' / 5', m.oral === null ? '-' : f1(m.oral), f1(m.grade)]) });
    }
  }

  const shownMedals = medals.filter((m) => !me || m.company_id === me.id);
  if (shownMedals.length) {
    blocks.push({ t: 'h', level: 1, text: me ? 'Médailles de l’entreprise' : 'Médailles et distinctions' });
    blocks.push({
      t: 'table',
      head: ['Année', 'Distinction', 'Niveau', 'Entreprise', 'Précision'],
      align: 'rllll',
      rows: shownMedals.map((m) => [String(m.year), m.title, TIER[m.tier] || m.tier, m.company, m.note || '']),
    });
  }

  const listed = me ? [me] : companies;
  if (years.length) {
    blocks.push({ t: 'h', level: 1, text: me ? 'Trajectoire de l’entreprise' : 'Trajectoire de chaque entreprise' });
    for (const c of listed) {
      const rows = results.filter((r) => r.company_id === c.id);
      if (!rows.length) continue;
      blocks.push({ t: 'h', level: 2, text: c.name });
      blocks.push({
        t: 'table',
        head: ['Année', 'Rang', 'Chiffre d’affaires', 'Charges', 'Résultat net', 'Trésorerie', 'Dette', 'Part', 'Effectif', 'Réput.', 'Climat'],
        align: 'rrrrrrrrrrr',
        rows: rows.map((r) => [String(r.year), String(r.pos), f0(r.revenue), f0(r.costs), f0(r.profit), f0(r.cash), f0(r.debt), f1(r.share) + ' %', String(r.workforce ?? '-'), f1(r.reputation), f1(r.climate)]),
      });
    }
  }

  if (!me && years.length) {
    blocks.push({ t: 'h', level: 1, text: 'Résultats année par année' });
    for (const y of years) {
      blocks.push({ t: 'h', level: 2, text: `Année ${y}` });
      blocks.push({
        t: 'table',
        head: ['Rang', 'Entreprise', 'Chiffre d’affaires', 'Résultat net', 'Trésorerie', 'Part', 'Valeur nette'],
        align: 'rlrrrrr',
        rows: results.filter((r) => r.year === y).map((r) => [String(r.pos), r.company, f0(r.revenue), f0(r.profit), f0(r.cash), f1(r.share) + ' %', f0(r.net)]),
      });
    }
  }

  if (macros.length) {
    blocks.push({ t: 'h', level: 1, text: 'Environnement économique' });
    blocks.push({
      t: 'table',
      head: ['Année', 'Taux (variation)', 'Impôt', 'Demande', 'Coût des matières', 'Salaires', 'Crédit', 'Note'],
      align: 'rrrrrrll',
      rows: macros.map((m) => [
        String(m.year),
        `${m.interest_add >= 0 ? '+' : ''}${f1(m.interest_add * 100)} pt`,
        f1(m.tax_rate * 100) + ' %',
        'x ' + f1(m.demand_mult),
        'x ' + f1(m.cogs_mult),
        'x ' + f1(m.wage_mult),
        m.loans_blocked ? 'Bloqué' : 'Ouvert',
        m.note || '',
      ]),
    });
  }

  if (events.length) {
    blocks.push({ t: 'h', level: 1, text: 'Événements et crises' });
    blocks.push({
      t: 'table',
      head: ['Année', 'Cible', 'Événement', 'Description'],
      align: 'rlll',
      rows: events.map((e) => [String(e.year), e.company_id ? (companies.find((c) => c.id === e.company_id) || {}).name || '' : 'Tout le marché', e.title, e.description || '']),
    });
  }

  if (g.help) {
    const withB = results.filter((r) => r.breakdown && (!me || r.company_id === me.id));
    if (withB.length) {
      blocks.push({ t: 'h', level: 1, text: 'Lecture des résultats' });
      blocks.push({ t: 'p', text: 'Chaque facteur est comparé à la moyenne des entreprises encore en jeu (1,00 correspond à la moyenne). Un facteur supérieur à 1 a joué en faveur de l’entreprise cette année-là.' });
      blocks.push({
        t: 'table',
        head: ['Année', 'Entreprise', 'Qualité', 'Marketing', 'Distribution', 'Prix', 'Réputation', 'Remarques'],
        align: 'rlrrrrrl',
        rows: withB.map((r) => {
          const b = r.breakdown;
          const notes = [];
          if (b.capacityLimited) notes.push('production limitée');
          if (b.strike) notes.push('grève');
          if (b.layoffs) notes.push(`${b.layoffs} départs`);
          if (b.hires) notes.push(`${b.hires} embauches`);
          return [String(r.year), r.company, ...['quality', 'marketing', 'distribution', 'price', 'reputation'].map((k) => String(b.factors[k]).replace('.', ',')), notes.join(', ')];
        }),
      });
    }
  }
  return blocks;
}

const esc = (s) =>
  String(s ?? '')
    .replace(/\\/g, '\\textbackslash{}')
    .replace(/([&%$#_{}])/g, '\\$1')
    .replace(/~/g, '\\textasciitilde{}')
    .replace(/\^/g, '\\textasciicircum{}')
    .replace(/(\d) (?=\d{3}(\D|$))/g, '$1\\,')
    .replace(/ %/g, '\\,\\%');

function toLatex(d, opts = {}) {
  const color = opts.color !== false;
  const blocks = outline(d);
  const c = (name, text) => (color ? `\\textcolor{${name}}{${text}}` : text);
  let s = `\\documentclass[12pt,a4paper]{article}
\\usepackage[utf8]{inputenc}
\\IfFileExists{lmodern.sty}{\\usepackage[T1]{fontenc}\\usepackage{lmodern}}{}
\\IfFileExists{frenchb.ldf}{\\usepackage[french]{babel}}{}
\\usepackage[margin=2cm]{geometry}
\\usepackage{booktabs,array,xcolor,fancyhdr,graphicx}
\\definecolor{bwnavy}{HTML}{1B3A5C}
\\definecolor{bwgold}{HTML}{B8860B}
\\setlength{\\parindent}{0pt}
\\setlength{\\parskip}{6pt}
\\pagestyle{fancy}
\\fancyhf{}
\\fancyhead[L]{${c('bwnavy', '\\textbf{BUSINESS WAR}')}}
\\fancyhead[R]{${esc(d.g.name)}}
\\fancyfoot[C]{\\thepage}
\\begin{document}
`;
  for (const b of blocks) {
    if (b.t === 'title') {
      s += `\\begin{center}
{\\Huge\\bfseries ${c('bwnavy', esc(b.text))}\\par}
\\vspace{4pt}
{\\Large ${esc(b.sub)}\\par}
\\vspace{2pt}
{\\large ${c('bwgold', esc(b.line))}\\par}
\\vspace{6pt}
\\rule{0.8\\linewidth}{0.8pt}
\\end{center}
`;
    } else if (b.t === 'h') {
      s += b.level === 1 ? `\\section*{${c('bwnavy', esc(b.text))}}\n` : `\\subsection*{${esc(b.text)}}\n`;
    } else if (b.t === 'p') {
      s += `${esc(b.text)}\n\n`;
    } else if (b.t === 'table') {
      const spec = b.align.split('').join(' ');
      s += `\\begin{center}\\small\\setlength{\\tabcolsep}{4pt}\\renewcommand{\\arraystretch}{1.15}
\\resizebox{\\ifdim\\width>\\linewidth\\linewidth\\else\\width\\fi}{!}{%
\\begin{tabular}{${spec}}
\\toprule
${b.head.map((h) => c('bwnavy', `\\textbf{${esc(h)}}`)).join(' & ')} \\\\
\\midrule
${b.rows.map((r) => r.map((x) => esc(x)).join(' & ') + ' \\\\').join('\n')}
\\bottomrule
\\end{tabular}}
\\end{center}
`;
    }
  }
  return s + '\\end{document}\n';
}

function compileLatex(tex) {
  return new Promise((resolve, reject) => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'bw-'));
    fs.writeFileSync(path.join(dir, 'rapport.tex'), tex, 'utf8');
    execFile('pdflatex', ['-interaction=nonstopmode', '-halt-on-error', 'rapport.tex'], { cwd: dir, timeout: 90000 }, (err, stdout) => {
      try {
        if (err && err.code === 'ENOENT') {
          const e = new Error('pdflatex est introuvable sur le serveur. Installe TeX Live (paquets latex-base, latex-recommended, lang-french) ou télécharge le fichier .tex.');
          e.code = 'NOLATEX';
          return reject(e);
        }
        const pdf = path.join(dir, 'rapport.pdf');
        if (!fs.existsSync(pdf)) {
          const e = new Error('La compilation LaTeX a échoué.');
          e.code = 'LATEXFAIL';
          e.log = String(stdout || '').slice(-1500);
          return reject(e);
        }
        resolve(fs.readFileSync(pdf));
      } finally {
        fs.rmSync(dir, { recursive: true, force: true });
      }
    });
  });
}

async function toDocx(d) {
  const { Document, Packer, Paragraph, TextRun, HeadingLevel, Table, TableRow, TableCell, WidthType, AlignmentType } = require('docx');
  const blocks = outline(d);
  const children = [];
  const cell = (text, bold, right) =>
    new TableCell({
      children: [new Paragraph({ alignment: right ? AlignmentType.RIGHT : AlignmentType.LEFT, children: [new TextRun({ text: String(text), bold, size: 17 })] })],
    });
  for (const b of blocks) {
    if (b.t === 'title') {
      children.push(new Paragraph({ alignment: AlignmentType.CENTER, children: [new TextRun({ text: b.text, bold: true, size: 56, color: '1B3A5C' })] }));
      children.push(new Paragraph({ alignment: AlignmentType.CENTER, children: [new TextRun({ text: b.sub, size: 30 })] }));
      children.push(new Paragraph({ alignment: AlignmentType.CENTER, children: [new TextRun({ text: b.line, size: 26, color: 'B8860B' })] }));
    } else if (b.t === 'h') {
      children.push(new Paragraph({ heading: b.level === 1 ? HeadingLevel.HEADING_1 : HeadingLevel.HEADING_2, children: [new TextRun({ text: b.text })] }));
    } else if (b.t === 'p') {
      children.push(new Paragraph({ children: [new TextRun({ text: b.text })] }));
    } else if (b.t === 'table') {
      const rows = [
        new TableRow({ tableHeader: true, children: b.head.map((h, i) => cell(h, true, b.align[i] === 'r')) }),
        ...b.rows.map((r) => new TableRow({ children: r.map((x, i) => cell(x, false, b.align[i] === 'r')) })),
      ];
      children.push(new Table({ width: { size: 100, type: WidthType.PERCENTAGE }, rows }));
      children.push(new Paragraph({ children: [] }));
    }
  }
  const doc = new Document({ sections: [{ properties: { page: { size: { orientation: 'landscape' } } }, children }] });
  return Packer.toBuffer(doc);
}

function toPdfSimple(d) {
  const PDFDocument = require('pdfkit');
  const blocks = outline(d);
  return new Promise((resolve) => {
    const doc = new PDFDocument({ size: 'A4', layout: 'landscape', margin: 36 });
    const chunks = [];
    doc.on('data', (x) => chunks.push(x));
    doc.on('end', () => resolve(Buffer.concat(chunks)));
    const W = doc.page.width - 72;
    const bottom = () => doc.page.height - 50;
    for (const b of blocks) {
      if (b.t === 'title') {
        doc.font('Helvetica-Bold').fontSize(26).fillColor('#1B3A5C').text(b.text, { align: 'center' });
        doc.font('Helvetica').fontSize(14).fillColor('#000000').text(b.sub, { align: 'center' });
        doc.fontSize(12).fillColor('#B8860B').text(b.line, { align: 'center' });
        doc.moveDown();
      } else if (b.t === 'h') {
        if (doc.y > bottom() - 60) doc.addPage();
        doc.moveDown(0.5).font('Helvetica-Bold').fontSize(b.level === 1 ? 15 : 12).fillColor('#1B3A5C').text(b.text);
        doc.moveDown(0.3);
      } else if (b.t === 'p') {
        doc.font('Helvetica').fontSize(10).fillColor('#000000').text(b.text, { width: W });
        doc.moveDown(0.5);
      } else if (b.t === 'table') {
        const n = b.head.length;
        const weights = b.head.map((h, i) => {
          const longest = Math.max(h.length, ...b.rows.map((r) => String(r[i] ?? '').length));
          return Math.min(Math.max(longest, 5), 40);
        });
        const sum = weights.reduce((a, x) => a + x, 0);
        const widths = weights.map((w) => (w / sum) * W);
        const drawRow = (cells, bold) => {
          doc.font(bold ? 'Helvetica-Bold' : 'Helvetica').fontSize(8).fillColor(bold ? '#1B3A5C' : '#000000');
          const h = Math.max(...cells.map((x, i) => doc.heightOfString(String(x), { width: widths[i] - 6 }))) + 6;
          if (doc.y + h > bottom()) doc.addPage();
          const y = doc.y;
          let x = 36;
          cells.forEach((t, i) => {
            doc.text(String(t), x + 3, y + 3, { width: widths[i] - 6, align: b.align[i] === 'r' ? 'right' : 'left' });
            x += widths[i];
          });
          doc.moveTo(36, y + h).lineTo(36 + W, y + h).lineWidth(0.3).strokeColor('#999999').stroke();
          doc.y = y + h;
        };
        drawRow(b.head, true);
        b.rows.forEach((r) => drawRow(r, false));
        doc.moveDown(0.6);
      }
    }
    doc.end();
  });
}

const MIME = {
  tex: ['application/x-tex; charset=utf-8', 'tex'],
  pdf: ['application/pdf', 'pdf'],
  pdfsimple: ['application/pdf', 'pdf'],
  docx: ['application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'docx'],
};

async function build(format, d, opts = {}) {
  if (!MIME[format]) throw Object.assign(new Error('Format inconnu'), { code: 'FORMAT' });
  let buffer;
  if (format === 'tex') buffer = Buffer.from(toLatex(d, opts), 'utf8');
  else if (format === 'pdf') buffer = await compileLatex(toLatex(d, opts));
  else if (format === 'docx') buffer = await toDocx(d);
  else buffer = await toPdfSimple(d);
  const company = d.companyId ? (d.companies.find((c) => c.id === d.companyId) || {}).name : '';
  const base = `business-war-${slug(d.g.name)}${company ? '-' + slug(company) : ''}${format === 'pdfsimple' ? '-simple' : ''}`;
  return { buffer, mime: MIME[format][0], filename: `${base}.${MIME[format][1]}` };
}

module.exports = { collect, build, outline, toLatex };
