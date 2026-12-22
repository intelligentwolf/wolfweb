#!/usr/bin/env bash
# Build and GPG-sign the complete WolfWeb hashed Linux package repositories:
#   - APT:    pool/main/w/wolfweb/, Packages{,.gz,.xz}, Release (Acquire-By-Hash: yes),
#             by-hash/{MD5Sum,SHA1,SHA256,SHA512}/<digest>, InRelease, Release.gpg
#   - RPM:    rpmsign'd .rpm + createrepo_c --checksum sha256 --unique-md-filenames + repomd.xml.{asc,key}
#   - Pacman: .pkg.tar.zst.sig + repo-add --sign (SigLevel = Required DatabaseRequired)
#   - AUR:    wolfweb-bin/{PKGBUILD,.SRCINFO,wolfweb.install} -> wolfweb-bin.tar.gz + .sig
#   - Root:   public keys, stamped setup.sh/wolfweb.repo, .htaccess, .nojekyll, signed SHA256SUMS
#
# Usage:
#   packaging/linux/build-linux-repos.sh <pkg-dir> <version, e.g. 0.1.3> <stage-dir> [--ephemeral-test-key]
#
# Environment:
#   GNUPGHOME / FPR         GPG keyring and signing key fingerprint (required unless --ephemeral-test-key)
#   WOLFWEB_LINUX_REPO_URL  Public base URL (default: https://intelligentwolf.github.io/wolfweb/linux)
#   WOLFWEB_TARBALL_URL     AUR source URL (default: GitHub release WolfWeb-v<ver>-linux-x86_64.tar.gz)
#   KEEP_POOL_DIR           Optional directory of older .deb/.rpm/.pkg.tar.zst files to keep in the repo
set -euo pipefail

PKGDIR_IN="${1:?package dir}"
VERSION="${2:?version (e.g. 0.1.3)}"
STAGE_IN="${3:?stage dir}"
MODE="${4:-}"

[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "Bad version '$VERSION'" >&2; exit 1; }
[[ -d "$PKGDIR_IN" ]] || { echo "Package dir not found: $PKGDIR_IN" >&2; exit 1; }

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PKGDIR="$(cd "$PKGDIR_IN" && pwd)"
mkdir -p "$STAGE_IN"
STAGE="$(cd "$STAGE_IN" && pwd)"
URLBASE="${WOLFWEB_LINUX_REPO_URL:-https://intelligentwolf.github.io/wolfweb/linux}"
URLBASE="${URLBASE%/}"
TARBALL_URL="${WOLFWEB_TARBALL_URL:-https://github.com/intelligentwolf/wolfweb/releases/download/v${VERSION}/WolfWeb-v${VERSION}-linux-x86_64.tar.gz}"

DEB_NAME="wolfweb_${VERSION}_amd64.deb"
RPM_NAME="wolfweb-${VERSION}-1.x86_64.rpm"
ARCH_NAME="wolfweb-${VERSION}-1-x86_64.pkg.tar.zst"

DEB="$PKGDIR/$DEB_NAME"
RPM="$PKGDIR/$RPM_NAME"
ARCHPKG="$PKGDIR/$ARCH_NAME"

if [[ -s "$PKGDIR/WolfWeb-v${VERSION}-linux-x86_64.tar.gz" ]]; then
  TGZ="$PKGDIR/WolfWeb-v${VERSION}-linux-x86_64.tar.gz"
elif [[ -s "$PKGDIR/WolfWeb-${VERSION}-linux-x86_64.tar.gz" ]]; then
  TGZ="$PKGDIR/WolfWeb-${VERSION}-linux-x86_64.tar.gz"
else
  echo "MISSING Linux tarball for version $VERSION in $PKGDIR" >&2
  exit 1
fi
for f in "$DEB" "$RPM" "$ARCHPKG" "$TGZ"; do
  [[ -s "$f" ]] || { echo "MISSING $f" >&2; exit 1; }
done

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if [[ "$MODE" == "--ephemeral-test-key" ]]; then
  export GNUPGHOME="$WORK/gnupg"
  mkdir -p "$GNUPGHOME"
  chmod 700 "$GNUPGHOME"
  gpg --batch --generate-key <<'KEYSPEC'
%no-protection
Key-Type: RSA
Key-Length: 3072
Subkey-Type: RSA
Subkey-Length: 3072
Name-Real: WolfWeb CI Test Repo Key
Name-Email: ci-test@intelligentwolf.invalid
Expire-Date: 7d
%commit
KEYSPEC
  FPR="$(gpg --batch --with-colons --list-secret-keys | awk -F: '/^fpr/{print $10; exit}')"
  echo "== Using ephemeral test GPG key: $FPR"
else
  [[ -n "${GNUPGHOME:-}" ]] || { echo "GNUPGHOME is required (or pass --ephemeral-test-key)" >&2; exit 1; }
  [[ -n "${FPR:-}" ]] || { echo "FPR is required (or pass --ephemeral-test-key)" >&2; exit 1; }
fi
[[ "$FPR" =~ ^[0-9A-Fa-f]{40}$ ]] || { echo "Invalid GPG fingerprint: '$FPR'" >&2; exit 1; }
FPR="${FPR^^}"

UID_GID="$(id -u):$(id -g)"
AUR_ROOT="$WORK/aur"
AURSRC="$AUR_ROOT/wolfweb-bin"

rm -rf "$STAGE"/* "$STAGE"/.htaccess "$STAGE"/.nojekyll
mkdir -p "$STAGE"/{apt/pool/main/w/wolfweb,apt/dists/stable/main/binary-amd64,rpm,arch/x86_64,aur} "$AURSRC"

echo "== Exporting GPG public keys & stamping setup files (key $FPR)"
gpg --batch --export --armor "$FPR" > "$STAGE/wolfweb-archive-key.asc"
gpg --batch --export "$FPR" > "$STAGE/wolfweb-archive-keyring.gpg"
sed -e "s|__WOLFWEB_REPO_URL__|${URLBASE}|g" -e "s|__WOLFWEB_REPO_FPR__|${FPR}|g" \
  "$SCRIPT_DIR/setup.sh" > "$STAGE/setup.sh"
sed -e "s|https://intelligentwolf.github.io/wolfweb/linux|${URLBASE}|g" \
  "$SCRIPT_DIR/wolfweb.repo" > "$STAGE/wolfweb.repo"
cp "$SCRIPT_DIR/linux.htaccess" "$STAGE/.htaccess"
: > "$STAGE/.nojekyll"
chmod 755 "$STAGE/setup.sh"
chmod 644 "$STAGE/wolfweb.repo" "$STAGE/.htaccess" "$STAGE/.nojekyll" "$STAGE/"*.asc "$STAGE/"*.gpg

if [[ -n "${KEEP_POOL_DIR:-}" && -d "$KEEP_POOL_DIR" ]]; then
  echo "== Retaining prior packages from $KEEP_POOL_DIR"
  find "$KEEP_POOL_DIR" -maxdepth 1 -type f -name 'wolfweb_*_amd64.deb' -exec cp -n {} "$STAGE/apt/pool/main/w/wolfweb/" \;
  find "$KEEP_POOL_DIR" -maxdepth 1 -type f -name 'wolfweb-*-1.x86_64.rpm' -exec cp -n {} "$STAGE/rpm/" \;
  find "$KEEP_POOL_DIR" -maxdepth 1 -type f -name 'wolfweb-*-1-x86_64.pkg.tar.zst' -exec cp -n {} "$STAGE/arch/x86_64/" \;
fi

echo "== Building & signing hashed APT repository (Acquire-By-Hash: yes)"
cp -f "$DEB" "$STAGE/apt/pool/main/w/wolfweb/"
docker run --rm -v "$STAGE/apt:/repo" ubuntu:22.04 bash -c "set -euo pipefail
  export DEBIAN_FRONTEND=noninteractive
  for try in 1 2 3; do
    apt-get -o Acquire::Retries=5 -o Acquire::By-Hash=yes update >/dev/null && break
    rm -rf /var/lib/apt/lists/*
    sleep 10
    [ \$try -lt 3 ]
  done
  apt-get -o Acquire::Retries=5 -o Acquire::By-Hash=yes install -y --no-install-recommends apt-utils gzip xz-utils >/dev/null
  cd /repo
  rm -rf dists/stable/main/binary-amd64/by-hash dists/stable/Release dists/stable/InRelease dists/stable/Release.gpg
  LC_ALL=C apt-ftparchive packages pool > dists/stable/main/binary-amd64/Packages
  gzip -9kf dists/stable/main/binary-amd64/Packages
  xz -9kf dists/stable/main/binary-amd64/Packages
  LC_ALL=C apt-ftparchive \
    -o APT::FTPArchive::Release::Origin='IntelligentWolf Ltd' \
    -o APT::FTPArchive::Release::Label='WolfWeb' \
    -o APT::FTPArchive::Release::Suite=stable \
    -o APT::FTPArchive::Release::Codename=stable \
    -o APT::FTPArchive::Release::Architectures=amd64 \
    -o APT::FTPArchive::Release::Components=main \
    -o APT::FTPArchive::Release::Description='WolfWeb Browser' \
    -o APT::FTPArchive::Release::Acquire-By-Hash=yes \
    release dists/stable > /tmp/Release
  mv /tmp/Release dists/stable/Release
  chown -R $UID_GID /repo"

# Materialize by-hash/{MD5Sum,SHA1,SHA256,SHA512}/<digest> as real regular files after Release is finalized.
IDX_DIR="$STAGE/apt/dists/stable/main/binary-amd64"
for algo in MD5Sum SHA1 SHA256 SHA512; do
  mkdir -p "$IDX_DIR/by-hash/$algo"
done
for idx in Packages Packages.gz Packages.xz; do
  src="$IDX_DIR/$idx"
  cp -f "$src" "$IDX_DIR/by-hash/MD5Sum/$(md5sum "$src" | awk '{print $1}')"
  cp -f "$src" "$IDX_DIR/by-hash/SHA1/$(sha1sum "$src" | awk '{print $1}')"
  cp -f "$src" "$IDX_DIR/by-hash/SHA256/$(sha256sum "$src" | awk '{print $1}')"
  cp -f "$src" "$IDX_DIR/by-hash/SHA512/$(sha512sum "$src" | awk '{print $1}')"
done

python3 - "$STAGE/apt/dists/stable" <<'PYEOF'
import hashlib, pathlib, sys
stable = pathlib.Path(sys.argv[1])
release = (stable / "Release").read_text(encoding="utf-8")
if "Acquire-By-Hash: yes" not in release.splitlines():
    raise SystemExit("Release is missing Acquire-By-Hash: yes")
algos = {
    "MD5Sum": hashlib.md5,
    "SHA1": hashlib.sha1,
    "SHA256": hashlib.sha256,
    "SHA512": hashlib.sha512,
}
section = None
checked = 0
for raw in release.splitlines():
    if raw.endswith(":") and not raw.startswith(" "):
        key = raw[:-1]
        section = key if key in algos else None
        continue
    if section and raw.startswith(" "):
        parts = raw.split()
        if len(parts) != 3:
            continue
        digest, size_s, rel = parts
        if not rel.startswith("main/binary-amd64/"):
            continue
        by_hash = stable / "main/binary-amd64/by-hash" / section / digest
        if not by_hash.is_file() or by_hash.is_symlink():
            raise SystemExit(f"Missing regular by-hash file: {by_hash}")
        data = by_hash.read_bytes()
        if len(data) != int(size_s):
            raise SystemExit(f"Size mismatch for {by_hash}: {len(data)} != {size_s}")
        got = algos[section](data).hexdigest()
        if got != digest:
            raise SystemExit(f"Digest mismatch for {by_hash}: {got} != {digest}")
        checked += 1
if checked != 12:
    raise SystemExit(f"Expected 12 by-hash checks (3 index files x 4 algos), got {checked}")
print(f"APT by-hash verified: {checked} hashed index files match Release.")
PYEOF

gpg --batch --yes --local-user "$FPR" --clearsign -o "$STAGE/apt/dists/stable/InRelease" "$STAGE/apt/dists/stable/Release"
gpg --batch --yes --local-user "$FPR" --armor --detach-sign -o "$STAGE/apt/dists/stable/Release.gpg" "$STAGE/apt/dists/stable/Release"
gpg --batch --verify "$STAGE/apt/dists/stable/InRelease" 2>/dev/null
gpg --batch --verify "$STAGE/apt/dists/stable/Release.gpg" "$STAGE/apt/dists/stable/Release" 2>/dev/null

echo "== Signing RPM package & building SHA-256 content-hashed createrepo_c metadata"
cp -f "$RPM" "$STAGE/rpm/"
GNUPG_TMP="$WORK/gnupg-rpm"
rm -rf "$GNUPG_TMP"
cp -a "$GNUPGHOME/." "$GNUPG_TMP/"
rm -f "$GNUPG_TMP"/S.* "$GNUPG_TMP"/.#lk*
cp "$STAGE/wolfweb-archive-key.asc" "$GNUPG_TMP/wolfweb-archive-key.asc"
chmod -R a+rX "$GNUPG_TMP"
docker run --rm -v "$STAGE/rpm:/rpm" -v "$GNUPG_TMP:/gnupg-src:ro" fedora:latest bash -c "set -euo pipefail
  dnf --setopt=retries=5 -y -q install rpm-sign createrepo_c >/dev/null
  cp -a /gnupg-src /tmp/gnupg
  chmod 700 /tmp/gnupg
  export GNUPGHOME=/tmp/gnupg
  for pkg in /rpm/*.rpm; do
    rpmsign --define '_gpg_name $FPR' --define '__gpg /usr/bin/gpg' --addsign \"\$pkg\"
  done
  rpm --import /tmp/gnupg/wolfweb-archive-key.asc
  for pkg in /rpm/*.rpm; do
    rpm -K \"\$pkg\"
  done
  rm -rf /rpm/repodata
  createrepo_c --checksum sha256 --unique-md-filenames -q /rpm
  chown -R $UID_GID /rpm"
rm -rf "$GNUPG_TMP"

python3 - "$STAGE/rpm" <<'PYEOF'
import hashlib, pathlib, sys, xml.etree.ElementTree as ET
rpm_dir = pathlib.Path(sys.argv[1])
repomd = rpm_dir / "repodata/repomd.xml"
root = ET.parse(repomd).getroot()
ns = {"r": "http://linux.duke.edu/metadata/repo"}
data_elems = root.findall("r:data", ns)
if not data_elems:
    raise SystemExit("repomd.xml has no <data> entries")
for elem in data_elems:
    cs = elem.find("r:checksum", ns)
    loc = elem.find("r:location", ns)
    if cs is None or loc is None:
        raise SystemExit("repomd.xml entry missing checksum or location")
    if cs.attrib.get("type") != "sha256":
        raise SystemExit(f"Expected sha256 checksum in repomd.xml, got {cs.attrib.get('type')}")
    href = loc.attrib["href"]
    fpath = rpm_dir / href
    if not fpath.is_file():
        raise SystemExit(f"Missing repodata file: {fpath}")
    got = hashlib.sha256(fpath.read_bytes()).hexdigest()
    if got != cs.text.strip():
        raise SystemExit(f"SHA-256 mismatch for {href}: {got} != {cs.text.strip()}")
    if not pathlib.Path(href).name.startswith(got + "-"):
        raise SystemExit(f"repodata filename is not SHA-256 prefixed: {href}")
print(f"RPM repomd.xml verified: {len(data_elems)} SHA-256 content-hashed metadata files.")
PYEOF

gpg --batch --yes --local-user "$FPR" --armor --detach-sign -o "$STAGE/rpm/repodata/repomd.xml.asc" "$STAGE/rpm/repodata/repomd.xml"
cp "$STAGE/wolfweb-archive-key.asc" "$STAGE/rpm/repodata/repomd.xml.key"
gpg --batch --verify "$STAGE/rpm/repodata/repomd.xml.asc" "$STAGE/rpm/repodata/repomd.xml" 2>/dev/null

echo "== Building & signing Pacman repository (package .sig + repo-add --sign)"
cp -f "$ARCHPKG" "$STAGE/arch/x86_64/"
for pkg in "$STAGE/arch/x86_64/"*.pkg.tar.zst; do
  gpg --batch --yes --local-user "$FPR" --detach-sign -o "${pkg}.sig" "$pkg"
  gpg --batch --verify "${pkg}.sig" "$pkg" 2>/dev/null
done
if command -v repo-add >/dev/null 2>&1; then
  (cd "$STAGE/arch/x86_64" && repo-add --quiet --sign --key "$FPR" wolfweb.db.tar.gz ./*.pkg.tar.zst)
else
  GNUPG_TMP="$WORK/gnupg-arch"
  rm -rf "$GNUPG_TMP"
  cp -a "$GNUPGHOME/." "$GNUPG_TMP/"
  rm -f "$GNUPG_TMP"/S.* "$GNUPG_TMP"/.#lk*
  chmod -R a+rX "$GNUPG_TMP"
  docker run --rm -v "$STAGE/arch/x86_64:/arch" -v "$GNUPG_TMP:/gnupg-src:ro" archlinux:latest bash -c "set -euo pipefail
    cp -a /gnupg-src /tmp/gnupg
    chmod 700 /tmp/gnupg
    export GNUPGHOME=/tmp/gnupg
    cd /arch
    repo-add --quiet --sign --key '$FPR' wolfweb.db.tar.gz ./*.pkg.tar.zst
    chown -R $UID_GID /arch"
  rm -rf "$GNUPG_TMP"
fi
# Replace symlinks with regular files so static web hosts & GitHub Pages serve them reliably.
(cd "$STAGE/arch/x86_64" && for l in wolfweb.db wolfweb.db.sig wolfweb.files wolfweb.files.sig; do
  [[ -L "$l" ]] && cp --remove-destination "$(readlink "$l")" "$l"
done)
gpg --batch --verify "$STAGE/arch/x86_64/wolfweb.db.sig" "$STAGE/arch/x86_64/wolfweb.db" 2>/dev/null
gpg --batch --verify "$STAGE/arch/x86_64/wolfweb.files.sig" "$STAGE/arch/x86_64/wolfweb.files" 2>/dev/null

echo "== Building & signing AUR makepkg bundle (wolfweb-bin.tar.gz + .sig)"
TGZ_SHA256="$(sha256sum "$TGZ" | awk '{print $1}')"
ARCH_DEPS="$(tar --zstd -xOf "$ARCHPKG" .PKGINFO | sed -n 's/^depend = //p' | sort -u | sed "s/.*/'&'/" | paste -sd' ')"
[[ -n "$ARCH_DEPS" ]] || { echo "Could not extract depends=() from $ARCHPKG" >&2; exit 1; }

cat > "$AURSRC/PKGBUILD" <<EOF
# Maintainer: IntelligentWolf Ltd <paul@wolf.uk.com>
pkgname=wolfweb-bin
pkgver=${VERSION}
pkgrel=1
pkgdesc="A fast, private web browser that runs Chrome extensions"
arch=('x86_64')
url="https://github.com/intelligentwolf/wolfweb"
license=('GPL-3.0-or-later')
depends=(${ARCH_DEPS})
provides=('wolfweb')
conflicts=('wolfweb')
options=('!strip' '!debug' '!lto' '!emptydirs')
install=wolfweb.install
source=("WolfWeb-v\${pkgver}-linux-x86_64.tar.gz::${TARBALL_URL}")
sha256sums=('${TGZ_SHA256}')

package() {
  local top
  top="\$(find "\$srcdir" -mindepth 1 -maxdepth 1 -type d | head -1)"
  install -dm755 "\$pkgdir/opt"
  cp -a "\$top" "\$pkgdir/opt/wolfweb"
  chmod -R go-w "\$pkgdir/opt/wolfweb"
  chmod 0755 "\$pkgdir/opt/wolfweb/wolfweb"
  chmod 4755 "\$pkgdir/opt/wolfweb/chrome-sandbox"
  install -dm755 "\$pkgdir/opt/wolfweb/etc"
  printf 'Installed from wolfweb-bin (AUR). Update it the same way.\n' > "\$pkgdir/opt/wolfweb/etc/wolfweb-package"
  install -Dm755 /dev/stdin "\$pkgdir/usr/bin/wolfweb" <<'SH'
#!/bin/sh
exec /opt/wolfweb/wolfweb "\$@"
SH
  install -Dm644 /dev/stdin "\$pkgdir/usr/share/applications/wolfweb.desktop" <<'DE'
[Desktop Entry]
Type=Application
Name=WolfWeb
GenericName=Web Browser
Comment=A fast, private web browser that runs Chrome extensions
Exec=/usr/bin/wolfweb %U
Icon=wolfweb
Terminal=false
Categories=Network;WebBrowser;
MimeType=text/html;application/xhtml+xml;x-scheme-handler/http;x-scheme-handler/https;
StartupWMClass=wolfweb
StartupNotify=true
DE
  for sz in 16 24 32 48 64 128 256; do
    if [ -f "\$pkgdir/opt/wolfweb/icons/wolf-\${sz}.png" ]; then
      install -Dm644 "\$pkgdir/opt/wolfweb/icons/wolf-\${sz}.png" "\$pkgdir/usr/share/icons/hicolor/\${sz}x\${sz}/apps/wolfweb.png"
    fi
  done
  if [ -f "\$pkgdir/opt/wolfweb/LICENSE" ]; then
    install -Dm644 "\$pkgdir/opt/wolfweb/LICENSE" "\$pkgdir/usr/share/licenses/wolfweb-bin/LICENSE"
  fi
}
EOF

cat > "$AURSRC/wolfweb.install" <<'EOF'
post_install() {
  if [ -f /opt/wolfweb/chrome-sandbox ]; then
    chown root:root /opt/wolfweb/chrome-sandbox 2>/dev/null || true
    chmod 4755 /opt/wolfweb/chrome-sandbox 2>/dev/null || true
  fi
  update-desktop-database -q /usr/share/applications 2>/dev/null || true
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor 2>/dev/null || true
}
post_upgrade() { post_install; }
post_remove() { post_install; }
EOF

if command -v makepkg >/dev/null 2>&1; then
  (cd "$AURSRC" && makepkg --printsrcinfo > .SRCINFO)
else
  docker run --rm -v "$AURSRC:/aur" archlinux:latest bash -c "set -euo pipefail
    useradd -m b
    chown -R b:b /aur
    su b -c 'cd /aur && makepkg --printsrcinfo > .SRCINFO'
    chown -R $UID_GID /aur"
fi
cp "$AURSRC/PKGBUILD" "$STAGE/aur/PKGBUILD"
tar -C "$AUR_ROOT" --sort=name --owner=0 --group=0 --numeric-owner --mtime="@0" \
  -czf "$STAGE/aur/wolfweb-bin.tar.gz" wolfweb-bin/PKGBUILD wolfweb-bin/.SRCINFO wolfweb-bin/wolfweb.install
gpg --batch --yes --local-user "$FPR" --detach-sign -o "$STAGE/aur/wolfweb-bin.tar.gz.sig" "$STAGE/aur/wolfweb-bin.tar.gz"
gpg --batch --verify "$STAGE/aur/wolfweb-bin.tar.gz.sig" "$STAGE/aur/wolfweb-bin.tar.gz" 2>/dev/null

echo "== Computing & signing top-level SHA256SUMS manifest"
find "$STAGE" -type d -exec chmod 755 {} +
find "$STAGE" -type f ! -name 'setup.sh' -exec chmod 644 {} +
(cd "$STAGE" && find . -type f ! -name 'SHA256SUMS*' -print0 | LC_ALL=C sort -z | xargs -0 sha256sum) > "$STAGE/SHA256SUMS"
gpg --batch --yes --local-user "$FPR" --armor --detach-sign -o "$STAGE/SHA256SUMS.asc" "$STAGE/SHA256SUMS"
(cd "$STAGE" && sha256sum -c --quiet SHA256SUMS)
gpg --batch --verify "$STAGE/SHA256SUMS.asc" "$STAGE/SHA256SUMS" 2>/dev/null

echo "BUILT & VERIFIED SIGNED HASHED LINUX REPOSITORY: $STAGE (version $VERSION)"
