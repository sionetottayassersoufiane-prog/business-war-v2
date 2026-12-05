#!/usr/bin/env bash
set -euo pipefail

version="$1"
work="$2"
base="Business-War-Arena-$version"
reference="$base-Mac-Apple-Silicon.zip"
package="$work/package"
install_dir="$package/opt/business-war-arena"
runtime="$install_dir/runtime"
mkdir -p "$package/DEBIAN" "$package/usr/bin" "$package/usr/share/applications" \
  "$package/usr/share/icons/hicolor/192x192/apps" "$runtime"

# The server and its dependencies in the Mac bundle are platform-independent.
gh release download "$SOURCE_TAG" --pattern "$reference" --dir "$work"
unzip -q "$work/$reference" 'Business War.app/Contents/Resources/server/*' \
  'Business War.app/Contents/Resources/lancer.cjs' \
  'Business War.app/Contents/Resources/runtime/LICENSE-cloudflared.txt' -d "$work/reference"
resources="$work/reference/Business War.app/Contents/Resources"
if find "$resources/server" -type f \( -name '*.node' -o -name '*.dylib' -o -name '*.so' \) | grep -q .; then
  echo 'Module natif incompatible dans le serveur de référence.' >&2
  exit 1
fi
mv "$resources/server" "$install_dir/server"
cp "$resources/runtime/LICENSE-cloudflared.txt" "$runtime/"
python3 - "$resources/lancer.cjs" "$install_dir/lancer.cjs" <<'PY'
from pathlib import Path
import sys

source, target = map(Path, sys.argv[1:])
launcher = source.read_text(encoding="utf-8")
mac_open = "spawn('/usr/bin/open', [url]"
if launcher.count(mac_open) != 1:
    raise RuntimeError("Point de lancement du navigateur introuvable.")
target.write_text(launcher.replace(mac_open, "spawn('/usr/bin/xdg-open', [url]"), encoding="utf-8")
PY

node_dist=node-v26.13.0-linux-x64
curl --fail --silent --show-error --location --retry 3 --output "$work/$node_dist.tar.xz" \
  "https://nodejs.org/dist/v26.13.0/$node_dist.tar.xz"
curl --fail --silent --show-error --location --retry 3 --output "$work/SHASUMS256.txt" \
  'https://nodejs.org/dist/v26.13.0/SHASUMS256.txt'
(
  cd "$work"
  awk -v name="$node_dist.tar.xz" '$2 == name { print }' SHASUMS256.txt | sha256sum --check
  tar -xJf "$node_dist.tar.xz" "$node_dist/bin/node" "$node_dist/LICENSE"
)
install -m 755 "$work/$node_dist/bin/node" "$runtime/node"
install -m 644 "$work/$node_dist/LICENSE" "$runtime/LICENSE-node"
gh release download 2026.12.0 --repo cloudflare/cloudflared --pattern cloudflared-linux-amd64 --dir "$work"
(
  cd "$work"
  printf '%s  %s\n' '55a73f40dfac9bee4a3bde83d8e8ff9364ba35816c4921adca949dc4fb9ba3ef' cloudflared-linux-amd64 | sha256sum --check
)
install -m 755 "$work/cloudflared-linux-amd64" "$runtime/cloudflared"

cat > "$package/DEBIAN/control" <<CONTROL
Package: business-war-arena
Version: $version
Section: education
Priority: optional
Architecture: amd64
Depends: libc6 (>= 2.28), libstdc++6, ca-certificates, xdg-utils
Maintainer: SIONE Totta Yasser Soufiane <246844087+sionetottayassersoufiane-prog@users.noreply.github.com>
Homepage: https://github.com/sionetottayassersoufiane-prog/business-war-v2
Description: Business War Arena
 Simulation de gestion d'entreprise pour les classes et les équipes étudiantes.
CONTROL
cat > "$package/usr/bin/business-war-arena" <<'LAUNCHER'
#!/bin/sh
set -eu
umask 077
unset NODE_OPTIONS NODE_PATH PROFESSOR_PASSWORD JWT_SECRET BUSINESS_WAR_HOSTED TRUST_PROXY
export DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/business-war-arena"
exec /opt/business-war-arena/runtime/node /opt/business-war-arena/lancer.cjs
LAUNCHER
chmod 755 "$package/usr/bin/business-war-arena"
cat > "$package/usr/share/applications/business-war-arena.desktop" <<'DESKTOP'
[Desktop Entry]
Name=Business War Arena
Comment=Simulation de gestion d’entreprise
Exec=business-war-arena
Icon=business-war-arena
Type=Application
Terminal=true
Categories=Education;
DESKTOP
install -m 644 "$install_dir/server/public/icons/Icon-192.png" \
  "$package/usr/share/icons/hicolor/192x192/apps/business-war-arena.png"

dpkg-deb --build --root-owner-group "$package" "$work/$base-Linux-amd64.deb"
