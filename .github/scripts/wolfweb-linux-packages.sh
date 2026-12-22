#!/bin/bash
# Build WolfWeb Linux packages (.deb, .rpm, .pkg.tar.zst) from the linux-x86_64 release tarball.
# Ported from WolfViewer's .github/scripts/wolfviewer-linux-packages.sh.
#
#   wolfweb-linux-packages.sh deb|rpm|arch <WolfWeb-*-linux-x86_64.tar.gz> <version, e.g. 0.1.3> <out-dir>
set -euo pipefail

KIND="${1:?deb|rpm|arch}"
TARBALL="$(readlink -f "${2:?bundle tarball}")"
VERSION="${3:?version}"
OUT="$(mkdir -p "${4:?out dir}" && cd "$4" && pwd)"
[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "bad version '$VERSION'" >&2; exit 1; }

# Runtime libraries/tools loaded dynamically via dlopen() or invoked by WolfWeb at runtime
# (Chromium GTK 3 backend, DRM/GBM, and xdg-settings for default-browser setup).
DEB_EXTRA="libgtk-3-0, libdrm2, xdg-utils"
RPM_EXTRA="Requires:       gtk3
Requires:       libdrm
Requires:       xdg-utils"
ARCH_EXTRA="'gtk3' 'libdrm' 'xdg-utils'"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/x" "$WORK/root/opt"
tar -C "$WORK/x" -xzf "$TARBALL"
shopt -s nullglob
TOPS=("$WORK"/x/*)
shopt -u nullglob
[ "${#TOPS[@]}" -eq 1 ] || { echo "expected one folder in the tarball" >&2; exit 1; }
mv "${TOPS[0]}" "$WORK/root/opt/wolfweb"
APP="$WORK/root/opt/wolfweb"

test -x "$APP/wolfweb"
test -f "$APP/libcef.so"
test -f "$APP/chrome-sandbox"
test -f "$APP/extension/manifest.json"

# Remove any empty runtime extensions directory copied from a developer checkout.
rm -rf "$APP/extensions"

# Normalize permissions and strip group/world write bits across the entire bundle (WolfViewer WV-F007).
find "$APP" -type d -exec chmod 0755 {} +
chmod -R go-w "$APP"
chmod 0755 "$APP/wolfweb"
chmod 04755 "$APP/chrome-sandbox"
bad_perm="$(find "$APP" -not -type l -perm /022 -print -quit)"
if [ -n "$bad_perm" ]; then
  echo "group/world-writable path remains in package tree: $bad_perm" >&2
  exit 1
fi

# Marker read by src/desktop.rs so system-packaged installs do not write a duplicate ~/.local .desktop entry.
mkdir -p "$APP/etc"
cat > "$APP/etc/wolfweb-package" <<'EOF'
Installed from a system package. Your system's package manager
(apt, dnf, zypper or pacman) installs WolfWeb updates.
EOF

install -Dm755 /dev/stdin "$WORK/root/usr/bin/wolfweb" <<'EOF'
#!/bin/sh
exec /opt/wolfweb/wolfweb "$@"
EOF

install -Dm644 /dev/stdin "$WORK/root/usr/share/applications/wolfweb.desktop" <<'EOF'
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
EOF

for sz in 16 24 32 48 64 128 256; do
  if [ -f "$APP/icons/wolf-${sz}.png" ]; then
    install -Dm644 "$APP/icons/wolf-${sz}.png" "$WORK/root/usr/share/icons/hicolor/${sz}x${sz}/apps/wolfweb.png"
  fi
done
if [ ! -f "$WORK/root/usr/share/icons/hicolor/256x256/apps/wolfweb.png" ] && [ -f "$APP/wolfweb.png" ]; then
  install -Dm644 "$APP/wolfweb.png" "$WORK/root/usr/share/icons/hicolor/256x256/apps/wolfweb.png"
fi

if [ -f "$APP/LICENSE" ]; then
  install -Dm644 "$APP/LICENSE" "$WORK/root/usr/share/licenses/wolfweb/LICENSE"
fi

ELF64=()
while IFS= read -r -d '' f; do
  case "$(file -b "$f")" in
    ELF\ 64-bit*) ELF64+=("$f") ;;
  esac
done < <(find "$APP" -type f -print0)

mapfile -t LIBDIRS < <(find "$APP" -type f -name '*.so*' -printf '%h\n' | sort -u)
bundled_sonames() {
  {
    find "$APP" \( -type f -o -type l \) -name '*.so*' -printf '%f\n'
    find "$APP" -type f -name '*.so*' -print0 | while IFS= read -r -d '' f; do
      readelf -d "$f" 2>/dev/null | sed -n 's/.*(SONAME).*\[\(.*\)\]/\1/p'
    done
  } | sort -u
}
echo "ELF 64-bit files: ${#ELF64[@]}"

POSTINST='if [ -f /opt/wolfweb/chrome-sandbox ]; then
    chown root:root /opt/wolfweb/chrome-sandbox || true
    chmod 4755 /opt/wolfweb/chrome-sandbox || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then update-desktop-database -q /usr/share/applications || true; fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true; fi'

DESC_SHORT="A fast, private web browser that runs Chrome extensions"
DESC_LONG="WolfWeb is a fast, private desktop web browser built in Rust on Chromium (CEF) that runs Chrome Web Store extensions and keeps your profile on your own computer."

case "$KIND" in
deb)
  PKG="$WORK/root"
  mkdir -p "$PKG/DEBIAN" "$WORK/shlib/debian"
  printf 'Source: wolfweb\n\nPackage: wolfweb\nArchitecture: amd64\n' > "$WORK/shlib/debian/control"
  LARGS=()
  for d in "${LIBDIRS[@]}"; do LARGS+=("-l$d"); done
  DEPENDS="$(cd "$WORK/shlib" && dpkg-shlibdeps -O --ignore-missing-info "${LARGS[@]}" -e "${ELF64[@]}" 2>"$WORK/shlibdeps.log" \
    | sed -n 's/^shlibs:Depends=//p')" || { cat "$WORK/shlibdeps.log" >&2; exit 1; }
  grep -v "^dpkg-shlibdeps: warning: .*\(binaries to look for\|unused\|useless\)" "$WORK/shlibdeps.log" >&2 || true
  [ -n "$DEPENDS" ] || { echo "dpkg-shlibdeps produced no dependencies" >&2; exit 1; }
  SIZE_KB="$(du -sk --exclude=DEBIAN "$PKG" | cut -f1)"
  cat > "$PKG/DEBIAN/control" <<EOF
Package: wolfweb
Version: ${VERSION}
Architecture: amd64
Maintainer: IntelligentWolf Ltd <paul@wolf.uk.com>
Section: web
Priority: optional
Homepage: https://github.com/intelligentwolf/wolfweb
Installed-Size: ${SIZE_KB}
Depends: ${DEPENDS}, ${DEB_EXTRA}
Description: ${DESC_SHORT}
 ${DESC_LONG}
EOF
  printf '#!/bin/sh\nset -e\n%s\nexit 0\n' "$POSTINST" > "$PKG/DEBIAN/postinst"
  printf '#!/bin/sh\nset -e\n%s\nexit 0\n' "$POSTINST" > "$PKG/DEBIAN/postrm"
  chmod 755 "$PKG/DEBIAN/postinst" "$PKG/DEBIAN/postrm"
  dpkg-deb --root-owner-group -Zxz --build "$PKG" "$OUT/wolfweb_${VERSION}_amd64.deb"
  DEB_CONTENTS="$(dpkg-deb -c "$OUT/wolfweb_${VERSION}_amd64.deb")"
  grep -q '^-rwsr-xr-x root/root .*opt/wolfweb/chrome-sandbox$' <<<"$DEB_CONTENTS" \
    || { echo "deb package missing setuid-root opt/wolfweb/chrome-sandbox" >&2; exit 1; }
  if grep -E '^[^l][-rwx]{4}w|^[^l][-rwx]{7}w' <<<"$DEB_CONTENTS" >/dev/null; then
    echo "deb package contains group/world-writable non-symlink entry" >&2
    grep -E '^[^l][-rwx]{4}w|^[^l][-rwx]{7}w' <<<"$DEB_CONTENTS" | head -n 10 >&2
    exit 1
  fi
  dpkg-deb --info "$OUT/wolfweb_${VERSION}_amd64.deb" | sed -n '/Depends/p'
  ;;

rpm)
  mapfile -t SONAMES < <(bundled_sonames)
  REQ_EXCLUDE="^($(printf '%s\n' "${SONAMES[@]}" | sed -e 's/[.+]/\\\\&/g' | paste -sd'|'))"
  mkdir -p "$WORK/rpm/"{BUILD,RPMS,SOURCES,SPECS,SRPMS,BUILDROOT}
  ICON_FILES=""
  for sz in 16 24 32 48 64 128 256; do
    if [ -f "$WORK/root/usr/share/icons/hicolor/${sz}x${sz}/apps/wolfweb.png" ]; then
      ICON_FILES+="/usr/share/icons/hicolor/${sz}x${sz}/apps/wolfweb.png"$'\n'
    fi
  done
  LICENSE_FILE=""
  if [ -f "$WORK/root/usr/share/licenses/wolfweb/LICENSE" ]; then
    LICENSE_FILE="/usr/share/licenses/wolfweb/LICENSE"
  fi
  cat > "$WORK/rpm/SPECS/wolfweb.spec" <<EOF
%global debug_package %{nil}
%global __os_install_post %{nil}
%global __brp_mangle_shebangs %{nil}
%global _build_id_links none
%global __provides_exclude_from ^/opt/wolfweb/.*\$
%global __requires_exclude ${REQ_EXCLUDE}

Name:           wolfweb
Version:        ${VERSION}
Release:        1
Summary:        ${DESC_SHORT}
License:        GPL-3.0-or-later
URL:            https://github.com/intelligentwolf/wolfweb
ExclusiveArch:  x86_64
${RPM_EXTRA}

%description
${DESC_LONG}

%install
cp -a "${WORK}/root/." "%{buildroot}/"
chmod 4755 "%{buildroot}/opt/wolfweb/chrome-sandbox"

%post
${POSTINST}

%postun
${POSTINST}

%files
/opt/wolfweb
/usr/bin/wolfweb
/usr/share/applications/wolfweb.desktop
${ICON_FILES}${LICENSE_FILE}
EOF
  rpmbuild --define "_topdir $WORK/rpm" -bb "$WORK/rpm/SPECS/wolfweb.spec" >"$WORK/rpmbuild.log" 2>&1 \
    || { tail -40 "$WORK/rpmbuild.log" >&2; exit 1; }
  RPM="$(find "$WORK/rpm/RPMS" -name 'wolfweb-*.rpm' | sed -n 1p)"
  [ -n "$RPM" ] || { echo "rpmbuild made no package" >&2; exit 1; }
  cp "$RPM" "$OUT/"
  echo "Requires:"
  rpm -qp --requires "$RPM" | grep -v '^rpmlib(' | sed -n 1,80p
  ;;

arch)
  mapfile -t SONAMES < <(bundled_sonames)
  declare -A BUNDLED=()
  for s in "${SONAMES[@]}"; do BUNDLED["$s"]=1; done
  declare -A NEED=()
  for f in "${ELF64[@]}"; do
    while read -r so; do
      [ -n "$so" ] && [ -z "${BUNDLED[$so]:-}" ] && NEED["$so"]=1
    done < <(readelf -d "$f" 2>/dev/null | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p')
  done
  declare -A PKGS=()
  MISSING=()
  for so in "${!NEED[@]}"; do
    owner="$(pacman -Fq "usr/lib/$so" 2>/dev/null | sed -n 1p)"
    if [ -z "$owner" ]; then
      owner="$(pacman -Fq "$so" 2>/dev/null | sed -n 1p)"
    fi
    if [ -n "$owner" ]; then PKGS["${owner##*/}"]=1; else MISSING+=("$so"); fi
  done
  [ "${#MISSING[@]}" -eq 0 ] || { echo "no Arch package provides: ${MISSING[*]}" >&2; exit 1; }
  DEPS="$(printf "'%s' " $(printf '%s\n' "${!PKGS[@]}" | sort))"
  mkdir -p "$WORK/arch"
  cat > "$WORK/arch/PKGBUILD" <<EOF
pkgname=wolfweb
pkgver=${VERSION}
pkgrel=1
pkgdesc="${DESC_SHORT}"
arch=('x86_64')
url="https://github.com/intelligentwolf/wolfweb"
license=('GPL-3.0-or-later')
depends=(${DEPS} ${ARCH_EXTRA})
options=('!strip' '!debug' '!lto' '!emptydirs')
install=wolfweb.install
package() {
    cp -a "${WORK}/root/." "\$pkgdir/"
    chmod 4755 "\$pkgdir/opt/wolfweb/chrome-sandbox"
}
EOF
  printf 'post_install() {\n%s\n}\npost_upgrade() {\n  post_install\n}\npost_remove() {\n  post_install\n}\n' "$POSTINST" > "$WORK/arch/wolfweb.install"
  (cd "$WORK/arch" && PKGDEST="$OUT" makepkg --nodeps --noconfirm -f >"$WORK/makepkg.log" 2>&1) \
    || { tail -40 "$WORK/makepkg.log" >&2; exit 1; }
  echo "depends: ${DEPS} ${ARCH_EXTRA}"
  ;;

*)
  echo "unknown kind $KIND" >&2
  exit 1
  ;;
esac
ls -la "$OUT"
