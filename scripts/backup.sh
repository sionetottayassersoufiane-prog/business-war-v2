#!/usr/bin/env bash
set -euo pipefail
: "${BW_DATABASE_URL:?Variable BW_DATABASE_URL requise}"
: "${BW_BACKUP_RECIPIENT:?Clé publique age requise}"

destination="${1:?Indiquez le chemin de l’archive .age}"
umask 077
staging="$(mktemp -d)"
trap 'rm -rf -- "$staging"' EXIT

supabase db dump --db-url "$BW_DATABASE_URL" --role-only -f "$staging/roles.sql"
supabase db dump --db-url "$BW_DATABASE_URL" -f "$staging/schema.sql"
supabase db dump --db-url "$BW_DATABASE_URL" --data-only --use-copy -f "$staging/data.sql"

for sql in roles schema data; do
  test -s "$staging/$sql.sql"
done
tar -C "$staging" -czf - roles.sql schema.sql data.sql | age -r "$BW_BACKUP_RECIPIENT" -o "$destination"
test -s "$destination"
printf '%s\n' 'Archive chiffrée créée.'
