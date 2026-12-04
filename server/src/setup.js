const fs = require('fs');
const path = require('path');
const bcrypt = require('bcryptjs');
const db = require('./db');
const { randomPassword } = require('./util');
const ownerPasswordFile = path.join(db.dataDir, 'PREMIER-MOT-DE-PASSE.txt');

function ensureOwner() {
  const owner = primaryProfessor();
  if (owner) return;
  const hosted = process.env.BUSINESS_WAR_HOSTED === '1';
  const configured = process.env.PROFESSOR_PASSWORD;
  if (hosted && (!configured || configured.length < 12)) {
    throw new Error('Configure PROFESSOR_PASSWORD avec au moins 12 caractères pour créer le compte professeur.');
  }
  const pw = hosted ? configured : randomPassword(32);
  db.prepare("INSERT INTO users(username,hash,role,name,must_change,created_at) VALUES('professeur',?,'professor','Professeur',1,?)").run(bcrypt.hashSync(pw, 10), Date.now());
  if (hosted) {
    console.log('Compte professeur créé. Le mot de passe initial est celui configuré chez l’hébergeur.');
    return;
  }
  console.log('Premier accès : ouvre Arena sur cet appareil et choisis le mot de passe du compte professeur.');
}

function primaryProfessor() {
  return db.prepare("SELECT * FROM users WHERE role='professor' ORDER BY id LIMIT 1").get();
}

function removeOwnerPasswordFile() {
  try {
    fs.rmSync(ownerPasswordFile, { force: true });
  } catch (error) {
    console.error('Impossible de supprimer le fichier de mot de passe provisoire :', error.message);
  }
}

module.exports = { ensureOwner, primaryProfessor, removeOwnerPasswordFile };
