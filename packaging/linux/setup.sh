#!/bin/bash
# WolfWeb — add the IntelligentWolf Linux package repository and install WolfWeb.
#
#   sudo bash -c "$(curl -fsSL https://intelligentwolf.github.io/wolfweb/linux/setup.sh)"
#
# Supported: Debian, Ubuntu, Linux Mint, Pop!_OS (apt); Fedora, Nobara, RHEL, Rocky, Alma (dnf);
# openSUSE (zypper); Arch Linux, Manjaro, EndeavourOS, Omarchy (pacman). 64-bit x86 (x86_64) only.
# Signing key fingerprint: __WOLFWEB_REPO_FPR__
set -euo pipefail

BASE="${WOLFWEB_REPO_URL:-__WOLFWEB_REPO_URL__}"
FPR="__WOLFWEB_REPO_FPR__"

say() { printf '\033[1m%s\033[0m\n' "$*"; }
die() { printf '\033[31m%s\033[0m\n' "$*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "Run this as root: sudo bash -c \"\$(curl -fsSL $BASE/setup.sh)\""
[ "$(uname -m)" = x86_64 ] || die "WolfWeb binary packages require 64-bit x86 (x86_64); this machine is $(uname -m)."
command -v curl >/dev/null || die "curl is required."

if [[ "$FPR" == __*__ ]]; then
  die "This setup.sh template has not been stamped with a repository signing key fingerprint yet."
fi

. /etc/os-release
FAMILY=""
for id in ${ID:-} ${ID_LIKE:-}; do
  case "$id" in
    debian|ubuntu|linuxmint|pop)                 FAMILY=apt; break ;;
    fedora|nobara|rhel|centos|rocky|almalinux)   FAMILY=dnf; break ;;
    opensuse*|suse|sles)                         FAMILY=zypper; break ;;
    arch|archlinux|manjaro|endeavouros|omarchy)  FAMILY=pacman; break ;;
  esac
done
[ -n "$FAMILY" ] || die "No package repository for ${PRETTY_NAME:-this system}. Download the tarball from https://github.com/intelligentwolf/wolfweb/releases/latest instead."
say "Setting up WolfWeb repository for ${PRETTY_NAME:-$ID} ($FAMILY)"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
curl -fsSL "$BASE/wolfweb-archive-key.asc" -o "$TMP/key.asc"
if command -v gpg >/dev/null; then
  got="$(gpg --batch --with-colons --show-keys "$TMP/key.asc" 2>/dev/null | awk -F: '/^fpr/{print $10; exit}')" || true
  [ "$got" = "$FPR" ] || die "Downloaded signing key fingerprint '$got' does not match expected '$FPR'. Aborting."
fi

case "$FAMILY" in
apt)
  install -d -m 0755 /etc/apt/keyrings
  if command -v gpg >/dev/null; then
    gpg --batch --yes --dearmor -o /etc/apt/keyrings/wolfweb.gpg "$TMP/key.asc"
  else
    curl -fsSL "$BASE/wolfweb-archive-keyring.gpg" -o /etc/apt/keyrings/wolfweb.gpg
  fi
  chmod 0644 /etc/apt/keyrings/wolfweb.gpg
  cat > /etc/apt/sources.list.d/wolfweb.sources <<EOF
Types: deb
URIs: $BASE/apt
Suites: stable
Components: main
Architectures: amd64
Signed-By: /etc/apt/keyrings/wolfweb.gpg
EOF
  apt-get -o Acquire::By-Hash=yes update
  apt-get install -y wolfweb
  ;;
dnf)
  cat > /etc/yum.repos.d/wolfweb.repo <<EOF
[wolfweb]
name=WolfWeb (IntelligentWolf Ltd)
baseurl=$BASE/rpm
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=$BASE/wolfweb-archive-key.asc
EOF
  rpm --import "$TMP/key.asc"
  dnf install -y wolfweb
  ;;
zypper)
  rpm --import "$TMP/key.asc"
  zypper --non-interactive removerepo wolfweb >/dev/null 2>&1 || true
  zypper --non-interactive addrepo --refresh --check "$BASE/rpm" wolfweb
  zypper --non-interactive --gpg-auto-import-keys refresh wolfweb
  zypper --non-interactive install wolfweb
  ;;
pacman)
  if [ ! -d /etc/pacman.d/gnupg ]; then
    pacman-key --init
  fi
  pacman-key --add "$TMP/key.asc"
  pacman-key --lsign-key "$FPR"
  if ! grep -q '^\[wolfweb\]' /etc/pacman.conf; then
    cat >> /etc/pacman.conf <<EOF

[wolfweb]
SigLevel = Required DatabaseRequired
Server = $BASE/arch/\$arch
EOF
  fi
  # Full upgrade, not -Sy alone: Arch does not support partial upgrades.
  pacman -Syu --noconfirm --needed wolfweb
  ;;
esac

say "WolfWeb is installed. Launch it from your applications menu, or run: wolfweb"
say "Updates now come with your system's other updates."
