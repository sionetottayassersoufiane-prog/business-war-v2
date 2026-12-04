#!/bin/bash
set -eu
umask 077

resources="$(cd "$(/usr/bin/dirname "$0")" && /bin/pwd -P)"
runtime="$resources/runtime/node"
if [[ ! -x "$runtime" ]]; then
  printf 'Le moteur est introuvable. Décompresse à nouveau l’archive complète pour ton Mac.\n' >&2
  exit 1
fi

unset NODE_OPTIONS NODE_PATH PROFESSOR_PASSWORD JWT_SECRET BUSINESS_WAR_HOSTED TRUST_PROXY
export DATA_DIR="$HOME/Library/Application Support/Business War/Données"
"$runtime" "$resources/lancer.cjs" || {
  printf 'Arena s’est arrêté. Vérifie que le fichier téléchargé correspond à la puce de ton Mac.\n' >&2
  if [[ -t 0 ]]; then read -r -p 'Appuie sur Entrée pour fermer. ' _ || true; fi
  exit 1
}
