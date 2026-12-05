#!/usr/bin/env bash
set -euo pipefail

launcher="$1"
version="$2"
scratch="$(mktemp -d)"
mkdir "$scratch/home"
mkfifo "$scratch/stdin"
tail -f /dev/null > "$scratch/stdin" &
feeder=$!
HOME="$scratch/home" XDG_DATA_HOME="$scratch/home/data" BUSINESS_WAR_HOST=127.0.0.1 \
  "$launcher" < "$scratch/stdin" > "$scratch/arena.log" 2>&1 &
arena=$!
trap 'kill "$arena" "$feeder" 2>/dev/null || true; cat "$scratch/arena.log"' EXIT

base="http://127.0.0.1:3000"
curl --fail --silent --retry 20 --retry-delay 1 --retry-connrefused "$base/health" | jq -e '.ok == true'
curl --fail --silent "$base/version.json" | jq -e --arg version "$version" '.version == $version'
curl --fail --silent "$base/api/setup/first-access" | jq -e '.username == "professeur"'
login="$(curl --fail --silent "$base/api/setup/first-access" \
  -H "Origin: $base" -H 'Content-Type: application/json' \
  --data '{"password":"Arena-Test-Installation-2026"}')"
token="$(jq -er 'select(.user.role == "professor" and .user.mustChange == false) | .token' <<< "$login")"
curl --fail --silent "$base/api/games" -H "Authorization: Bearer $token" | jq -e '.games == []'
curl --fail --silent "$base/manifest.json" | jq -e '.display == "standalone"'

IFS=. read -r major minor remainder <<< "$version"
if (( major > 1 || (major == 1 && minor >= 4) )); then
  class="http://127.0.0.1:39172"
  curl --fail --silent "$class/health" | jq -e '.ok == true'
  curl --fail --silent "$class/api/setup/first-access" | jq -e '. == {}'
  test "$(curl --silent --output /dev/null --write-out '%{http_code}' \
    -H "Authorization: Bearer $token" "$class/api/class-link")" = 403
fi
