const fs = require('fs');
const path = require('path');
const bcrypt = require('bcryptjs');
const db = require('./db');
const { randomPassword } = require('./util');
const ownerPasswordFile = path.join(db.dataDir, 'PREMIER-MOT-DE-PASSE.txt');

function ensureOwner() {
  const owner = db.prepare("SELECT id FROM users WHERE role='professor'").get();
  if (owner) return;
  const hosted = process.env.BUSINESS_WAR_HOSTED === '1';
  const configured = process.env.PROFESSOR_PASSWORD;
  if (hosted && (!configured || configured.length < 12)) {
    throw new Error('Configure PROFESSOR_PASSWORD avec au moins 12 caractères pour créer le compte professeur.');
  }
  const pw = configured || randomPassword(12);
  if (!hosted) {
    fs.writeFileSync(ownerPasswordFile, `Identifiant : professeur\nMot de passe provisoire : ${pw}\n\nChange-le dès la première connexion.\n`, { mode: 0o600 });
  }
  db.prepare("INSERT INTO users(username,hash,role,name,must_change,created_at) VALUES('professeur',?,'professor','Professeur',1,?)").run(bcrypt.hashSync(pw, 10), Date.now());
  if (hosted) {
    console.log('Compte professeur créé. Le mot de passe initial est celui configuré chez l’hébergeur.');
    return;
  }
  console.log('\n=== Premier démarrage ===');
  console.log('Compte propriétaire créé.');
  console.log('Identifiant : professeur');
  console.log(`Mot de passe provisoire : ${pw}`);
  console.log(`(également enregistré dans ${ownerPasswordFile})\n`);
}

function removeOwnerPasswordFile() {
  try {
    fs.rmSync(ownerPasswordFile, { force: true });
  } catch (error) {
    console.error('Impossible de supprimer le fichier de mot de passe provisoire :', error.message);
  }
}

module.exports = { ensureOwner, removeOwnerPasswordFile };
