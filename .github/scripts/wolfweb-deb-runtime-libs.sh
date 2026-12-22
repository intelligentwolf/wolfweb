#!/bin/bash
# Install, on a Debian/Ubuntu build container, the system packages owning every shared library
# the WolfWeb bundle needs but does not carry, so dpkg-shlibdeps can name each dependency.
# Ported from WolfViewer's .github/scripts/wolfviewer-deb-runtime-libs.sh.
#
#   wolfweb-deb-runtime-libs.sh <WolfWeb-*-linux-x86_64.tar.gz>
set -euo pipefail

TARBALL="$(readlink -f "${1:?bundle tarball}")"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
tar -C "$WORK" -xzf "$TARBALL"

declare -A BUNDLED=()
while IFS= read -r s; do BUNDLED["$s"]=1; done < <(
  find "$WORK" \( -type f -o -type l \) -name '*.so*' -printf '%f\n'
  find "$WORK" -type f -name '*.so*' -print0 | while IFS= read -r -d '' f; do
    readelf -d "$f" 2>/dev/null | sed -n 's/.*(SONAME).*\[\(.*\)\]/\1/p'
  done
)

declare -A NEED=()
while IFS= read -r -d '' f; do
  case "$(file -b "$f")" in ELF\ 64-bit*) ;; *) continue ;; esac
  while read -r so; do
    [ -n "$so" ] && [ -z "${BUNDLED[$so]:-}" ] && NEED["$so"]=1
  done < <(readelf -d "$f" 2>/dev/null | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p')
done < <(find "$WORK" -type f -print0)

KNOWN="$(ldconfig -p)"
MISSING=()
for so in "${!NEED[@]}"; do
  awk -v n="$so" '$1 == n && $2 ~ /x86-64/ { found = 1 } END { exit !found }' <<<"$KNOWN" || MISSING+=("$so")
done
echo "system libraries needed: ${#NEED[@]}, not installed: ${#MISSING[@]}"
[ "${#MISSING[@]}" -eq 0 ] && exit 0

apt-get -o Acquire::Retries=5 -o Acquire::By-Hash=yes install -y --no-install-recommends apt-file >/dev/null
for try in 1 2 3; do
  apt-file update >/dev/null && break
  [ "$try" -lt 3 ] || exit 1
  sleep 10
done

ALT_RE=""
for so in "${MISSING[@]}"; do
  re="$(printf '%s' "$so" | sed 's/[][\\.*^$+?(){}|]/\\&/g')"
  ALT_RE+="${ALT_RE:+|}${re}"
done
MATCHES="$(apt-file search -x "^/(usr/)?lib/x86_64-linux-gnu/(${ALT_RE})\$" || true)"

declare -A OWNER_OF=()
while IFS= read -r line; do
  [ -n "$line" ] || continue
  pkg="${line%%: *}"
  path="${line#*: }"
  base="${path##*/}"
  if [ -n "$pkg" ] && [ -n "$base" ] && [ -z "${OWNER_OF[$base]:-}" ]; then
    OWNER_OF["$base"]="$pkg"
  fi
done <<<"$MATCHES"

declare -A PKGS=()
UNKNOWN=()
for so in "${MISSING[@]}"; do
  owner="${OWNER_OF[$so]:-}"
  if [ -n "$owner" ]; then
    PKGS["$owner"]=1
    echo "  $so <- $owner"
  else
    UNKNOWN+=("$so")
  fi
done
[ "${#UNKNOWN[@]}" -eq 0 ] || { echo "no package provides: ${UNKNOWN[*]}" >&2; exit 1; }
apt-get -o Acquire::Retries=5 -o Acquire::By-Hash=yes install -y --no-install-recommends "${!PKGS[@]}"
