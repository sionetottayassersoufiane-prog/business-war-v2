#!/usr/bin/env bash
set -euo pipefail

version="$1"
work="$2"
base="Business-War-Arena-$version"
for arch in Apple-Silicon Intel; do
  archive="$base-Mac-$arch.zip"
  gh release download "$SOURCE_TAG" --pattern "$archive" --dir "$work"
  ditto -x -k "$work/$archive" "$work/$arch"
done

mkdir "$work/volume"
ditto "$work/Apple-Silicon/Business War.app" "$work/volume/Business War.app"
resources="$work/volume/Business War.app/Contents/Resources"
runtime="$resources/runtime"
intel="$work/Intel/Business War.app/Contents/Resources/runtime"
mkdir "$runtime/arm64" "$runtime/x86_64"
for executable in node cloudflared; do
  mv "$runtime/$executable" "$runtime/arm64/$executable"
  cp -p "$intel/$executable" "$runtime/x86_64/$executable"
  lipo "$runtime/arm64/$executable" -verify_arch arm64
  lipo "$runtime/x86_64/$executable" -verify_arch x86_64
  cat > "$runtime/$executable" <<'LAUNCHER'
#!/bin/sh
set -eu
directory="$(cd "$(/usr/bin/dirname "$0")" && /bin/pwd -P)"
architecture="$(/usr/bin/uname -m)"
case "$architecture" in arm64|x86_64) ;; *) exit 1 ;; esac
exec "$directory/$architecture/${0##*/}" "$@"
LAUNCHER
  chmod 755 "$runtime/$executable"
done

python3 - "$resources/Lancer Business War.command" <<'PY'
from pathlib import Path
import sys

script = Path(sys.argv[1])
text = script.read_text(encoding="utf-8")
text = text.replace("Décompresse à nouveau l’archive complète pour ton Mac.",
                    "Recopie Business War.app depuis l’image disque dans Applications.")
text = text.replace("Vérifie que le fichier téléchargé correspond à la puce de ton Mac.",
                    "Consulte le message affiché dans cette fenêtre.")
script.write_text(text, encoding="utf-8")
PY
ln -s /Applications "$work/volume/Applications"
image="$work/$base-Mac.dmg"
hdiutil create -fs HFS+ -volname 'Business War Arena' -srcfolder "$work/volume" -format UDZO "$image"
hdiutil verify "$image"
