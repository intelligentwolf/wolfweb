#!/usr/bin/env bash
# Publish signed WolfWeb hashed Linux package repositories (APT by-hash, RPM SHA-256, Pacman, AUR).
# Modeled on WolfViewer's ~/wolfviewer-releases/publish_linux_repos.sh and WolfBasic's publisher.
#
# Usage:
#   packaging/linux/publish-linux-repos.sh <version, e.g. 0.1.3> [options]
#
# Options:
#   --pkg-dir <dir>         Use local packages instead of downloading from GitHub Release v<version>
#   --release-home <dir>    Signing key & staging root (default: ~/wolfweb-releases)
#   --target <mode>         stage-only (default) | pages (alias: gh-pages) | ssh | ftps
#
# Environment for targets:
#   pages:    uses GitHub Pages workflow artifacts (pages-linux-repo.yml) to avoid Git's 100 MB blob limit;
#             uploads wolfweb-linux-repo-meta-v<ver>.tar.gz + signed RPM/.sig to the GitHub Release first.
#   ssh:      SSH_HOST, REMOTE_DIR, optional SSH_OPTS, WOLFWEB_LINUX_REPO_URL
#   ftps:     FTP_HOST, FTP_USER, FTP_PASS, optional REMOTE_LIVE (/public_html/linux), WOLFWEB_LINUX_REPO_URL
#   common:   GNUPGHOME (default: <release-home>/keys/gnupg), FPR (default: <release-home>/keys/linux-repo-key.fpr)
#             SKIP_GH_RELEASE_UPLOAD=1 to skip uploading rpmsign'd .rpm and .pkg.tar.zst.sig to GitHub
set -euo pipefail

VERSION="${1:?version (e.g. 0.1.3)}"
shift
[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "Bad version '$VERSION'" >&2; exit 1; }

PKGDIR=""
REL_HOME="$HOME/wolfweb-releases"
TARGET="stage-only"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --pkg-dir)      PKGDIR="${2:?missing dir}"; shift 2 ;;
    --release-home) REL_HOME="${2:?missing dir}"; shift 2 ;;
    --target)       TARGET="${2:?missing target}"; shift 2 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

case "$TARGET" in
  stage-only|pages|gh-pages|ssh|ftps) ;;
  *) echo "Invalid --target '$TARGET' (expected stage-only|pages|gh-pages|ssh|ftps)" >&2; exit 1 ;;
esac

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
GH_REPO="${GITHUB_REPOSITORY:-intelligentwolf/wolfweb}"
export GNUPGHOME="${GNUPGHOME:-$REL_HOME/keys/gnupg}"
if [[ -z "${FPR:-}" ]]; then
  FPR_FILE="$REL_HOME/keys/linux-repo-key.fpr"
  [[ -f "$FPR_FILE" ]] || { echo "Missing signing key fingerprint file: $FPR_FILE (or set FPR)" >&2; exit 1; }
  FPR="$(tr -d '[:space:]' < "$FPR_FILE")"
fi
export FPR

mkdir -p "$REL_HOME"
STAGE="$REL_HOME/linux-repo-staging"
URLBASE="${WOLFWEB_LINUX_REPO_URL:-https://intelligentwolf.github.io/wolfweb/linux}"
URLBASE="${URLBASE%/}"
export WOLFWEB_LINUX_REPO_URL="$URLBASE"

DEB_NAME="wolfweb_${VERSION}_amd64.deb"
RPM_NAME="wolfweb-${VERSION}-1.x86_64.rpm"
ARCH_NAME="wolfweb-${VERSION}-1-x86_64.pkg.tar.zst"
TGZ_NAME="WolfWeb-v${VERSION}-linux-x86_64.tar.gz"

if [[ -z "$PKGDIR" ]]; then
  PKGDIR="$REL_HOME/packages/$VERSION"
  mkdir -p "$PKGDIR"
  echo "== Downloading v${VERSION} Linux assets from $GH_REPO"
  gh release download "v${VERSION}" --repo "$GH_REPO" \
    --dir "$PKGDIR" --clobber \
    -p "$DEB_NAME" -p "$RPM_NAME" -p "$ARCH_NAME" -p "$TGZ_NAME"
fi

"$SCRIPT_DIR/build-linux-repos.sh" "$PKGDIR" "$VERSION" "$STAGE"
cp "$STAGE/SHA256SUMS" "$REL_HOME/linux-repo.sha256"

if [[ "$TARGET" != "stage-only" && "${SKIP_GH_RELEASE_UPLOAD:-0}" != "1" ]]; then
  echo "== Uploading signed RPM & Arch .sig back to GitHub Release v${VERSION}"
  gh release upload "v${VERSION}" \
    "$STAGE/rpm/$RPM_NAME" \
    "$STAGE/arch/x86_64/${ARCH_NAME}.sig" \
    --repo "$GH_REPO" --clobber
fi

VERIFY_TMP=""
cleanup() {
  [[ -n "$VERIFY_TMP" ]] && rm -rf "$VERIFY_TMP" || true
}
trap cleanup EXIT

case "$TARGET" in
stage-only)
  echo "Repository staged and verified at: $STAGE"
  exit 0
  ;;

pages|gh-pages)
  # Pack only the signed metadata (~100 KB) — the .deb/.rpm/.pkg.tar.zst (>100 MB each) already live on the
  # GitHub Release and are reassembled & verified by pages-linux-repo.yml before deploying to GitHub Pages.
  META_TAR="$REL_HOME/wolfweb-linux-repo-meta-v${VERSION}.tar.gz"
  echo "== Packing signed repository metadata -> $META_TAR"
  tar -C "$STAGE" \
    --exclude='apt/pool/main/w/wolfweb/*.deb' \
    --exclude='rpm/*.rpm' \
    --exclude='arch/x86_64/*.pkg.tar.zst' \
    -czf "$META_TAR" .
  ls -lh "$META_TAR"
  echo "== Uploading metadata archive to GitHub Release v${VERSION}"
  gh release upload "v${VERSION}" "$META_TAR" --repo "$GH_REPO" --clobber

  echo "== Ensuring GitHub Pages is configured for workflow artifact deployment"
  PAGES_TYPE="$(gh api "repos/$GH_REPO/pages" --jq .build_type 2>/dev/null || true)"
  if [[ -z "$PAGES_TYPE" ]]; then
    gh api "repos/$GH_REPO/pages" -X POST -f build_type=workflow >/dev/null
  elif [[ "$PAGES_TYPE" != "workflow" ]]; then
    gh api "repos/$GH_REPO/pages" -X PUT -f build_type=workflow >/dev/null
  fi

  echo "== Dispatching pages-linux-repo.yml for v${VERSION}"
  BEFORE_ID="$(gh run list --repo "$GH_REPO" --workflow pages-linux-repo.yml --limit 1 --json databaseId --jq '.[0].databaseId // 0')"
  gh workflow run pages-linux-repo.yml --repo "$GH_REPO" -f "tag=v${VERSION}"
  PAGES_RUN_ID=""
  for _ in $(seq 1 20); do
    CAND="$(gh run list --repo "$GH_REPO" --workflow pages-linux-repo.yml --limit 1 --json databaseId --jq '.[0].databaseId // 0')"
    if [[ "$CAND" != "0" && "$CAND" != "$BEFORE_ID" ]]; then
      PAGES_RUN_ID="$CAND"
      break
    fi
    sleep 3
  done
  [[ -n "$PAGES_RUN_ID" ]] || { echo "Could not find dispatched pages-linux-repo.yml run ID" >&2; exit 1; }
  echo "== Watching pages-linux-repo.yml run $PAGES_RUN_ID"
  gh run watch "$PAGES_RUN_ID" --repo "$GH_REPO" --exit-status
  ;;

ssh)
  SSH_HOST="${SSH_HOST:?SSH_HOST is required for --target ssh}"
  REMOTE_DIR="${REMOTE_DIR:?REMOTE_DIR is required for --target ssh}"
  REMOTE_DIR="${REMOTE_DIR%/}"
  SSH_OPTS="${SSH_OPTS:--o ConnectTimeout=20 -o ServerAliveInterval=15}"
  echo "== Staging atomically to ${SSH_HOST}:${REMOTE_DIR}.new and swapping live"
  # shellcheck disable=SC2086
  ssh $SSH_OPTS "$SSH_HOST" "rm -rf '${REMOTE_DIR}.new' && mkdir -p '${REMOTE_DIR}.new'"
  rsync -e "ssh $SSH_OPTS" -a --delete --partial "$STAGE/" "${SSH_HOST}:${REMOTE_DIR}.new/"
  # Verify every file except SHA256SUMS* matches SHA256SUMS byte-for-byte before swapping.
  # shellcheck disable=SC2086
  ssh $SSH_OPTS "$SSH_HOST" "cd '${REMOTE_DIR}.new' && sha256sum -c --quiet SHA256SUMS" \
    || { echo "UPLOAD SHA256 MISMATCH — live repository untouched" >&2; exit 1; }
  # shellcheck disable=SC2086
  ssh $SSH_OPTS "$SSH_HOST" "set -e
    find '${REMOTE_DIR}.new' -type d -exec chmod 755 {} +
    find '${REMOTE_DIR}.new' -type f ! -name 'setup.sh' -exec chmod 644 {} +
    chmod 755 '${REMOTE_DIR}.new/setup.sh'
    rm -rf '${REMOTE_DIR}.old'
    [ -d '${REMOTE_DIR}' ] && mv '${REMOTE_DIR}' '${REMOTE_DIR}.old'
    mv '${REMOTE_DIR}.new' '${REMOTE_DIR}'
    rm -rf '${REMOTE_DIR}.old'"
  ;;

ftps)
  FTP_HOST="${FTP_HOST:?FTP_HOST is required for --target ftps}"
  FTP_USER="${FTP_USER:?FTP_USER is required for --target ftps}"
  : "${FTP_PASS:?FTP_PASS is required for --target ftps}"
  REMOTE_LIVE="${REMOTE_LIVE:-/public_html/linux}"
  REMOTE_LIVE="${REMOTE_LIVE%/}"
  echo "== Staging atomically to ${FTP_HOST}:${REMOTE_LIVE}.new and swapping live"
  STAGE_DIR="$STAGE" FTP_HOST="$FTP_HOST" FTP_USER="$FTP_USER" REMOTE_LIVE="$REMOTE_LIVE" \
    python3 -B - <<'PYEOF'
import ftplib, os, posixpath
from pathlib import Path

host = os.environ["FTP_HOST"]
user = os.environ["FTP_USER"]
passwd = os.environ["FTP_PASS"]
stage = Path(os.environ["STAGE_DIR"])
remote_live = os.environ["REMOTE_LIVE"]
remote_new = f"{remote_live}.new"
remote_old = f"{remote_live}.old"
parent_dir = posixpath.dirname(remote_live) or "/"

ftps = ftplib.FTP_TLS()
ftps.connect(host, 21, timeout=30)
ftps.login(user, passwd)
ftps.prot_p()
ftps.set_pasv(True)
ftps.voidcmd("TYPE I")

def rm_tree(ftp_obj, path):
    try:
        entries = list(ftp_obj.mlsd(path))
    except ftplib.error_perm:
        return
    for name, facts in entries:
        if name in (".", ".."):
            continue
        full = f"{path}/{name}"
        if facts.get("type") == "dir":
            rm_tree(ftp_obj, full)
            ftp_obj.rmd(full)
        else:
            ftp_obj.delete(full)

def dir_exists(ftp_obj, path):
    try:
        ftp_obj.cwd(path)
        return True
    except ftplib.error_perm:
        return False

def ensure_dir(ftp_obj, path):
    cur = ""
    for part in [p for p in path.split("/") if p]:
        cur += "/" + part
        try:
            ftp_obj.cwd(cur)
        except ftplib.error_perm:
            ftp_obj.mkd(cur)
            ftp_obj.cwd(cur)

for d in (remote_new, remote_old):
    if dir_exists(ftps, d):
        rm_tree(ftps, d)
        ftps.rmd(d)

local_files = sorted(p for p in stage.rglob("*") if p.is_file())
print(f"Uploading {len(local_files)} files to {remote_new}...")
for lp in local_files:
    rel = lp.relative_to(stage).as_posix()
    rpath = f"{remote_new}/{rel}"
    ensure_dir(ftps, posixpath.dirname(rpath))
    with lp.open("rb") as fh:
        ftps.storbinary(f"STOR {rpath}", fh)
    rsize = ftps.size(rpath)
    lsize = lp.stat().st_size
    if rsize != lsize:
        raise RuntimeError(f"Size mismatch for {rpath}: remote={rsize}, local={lsize}")

ftps.cwd(parent_dir)
if dir_exists(ftps, remote_live):
    ftps.cwd(parent_dir)
    ftps.rename(remote_live, remote_old)
ftps.rename(remote_new, remote_live)
if dir_exists(ftps, remote_old):
    rm_tree(ftps, remote_old)
    ftps.rmd(remote_old)

ftps.quit()
print(f"Atomic swap {remote_new} -> {remote_live} complete.")
PYEOF
  ;;
esac

echo "== Verifying live HTTPS endpoints & GPG signatures at $URLBASE"
VERIFY_TMP="$(mktemp -d)"
for _try in 1 2 3 4 5 6; do
  curl -fsS "$URLBASE/apt/dists/stable/InRelease" >/dev/null 2>&1 && break
  sleep 5
done
curl -fsS "$URLBASE/apt/dists/stable/InRelease" | gpg --batch --verify 2>/dev/null && echo "  [OK] APT InRelease"
curl -fsS "$URLBASE/apt/dists/stable/Release" -o "$VERIFY_TMP/Release"
curl -fsS "$URLBASE/apt/dists/stable/Release.gpg" | gpg --batch --verify - "$VERIFY_TMP/Release" 2>/dev/null && echo "  [OK] APT Release.gpg"
HASH256="$(awk '/^SHA256:/{f=1; next} f && /^ /{if ($3=="main/binary-amd64/Packages.gz"){print $1; exit}} f && /^[^ ]/{f=0}' "$VERIFY_TMP/Release")"
[[ -n "$HASH256" ]] || { echo "No SHA256 for Packages.gz in served Release" >&2; exit 1; }
curl -fsSI "$URLBASE/apt/dists/stable/main/binary-amd64/by-hash/SHA256/$HASH256" >/dev/null && echo "  [OK] APT by-hash/SHA256/$HASH256"
curl -fsS "$URLBASE/rpm/repodata/repomd.xml" -o "$VERIFY_TMP/repomd.xml"
curl -fsS "$URLBASE/rpm/repodata/repomd.xml.asc" | gpg --batch --verify - "$VERIFY_TMP/repomd.xml" 2>/dev/null && echo "  [OK] RPM repomd.xml.asc"
curl -fsS "$URLBASE/arch/x86_64/wolfweb.db" -o "$VERIFY_TMP/wolfweb.db"
curl -fsS "$URLBASE/arch/x86_64/wolfweb.db.sig" | gpg --batch --verify - "$VERIFY_TMP/wolfweb.db" 2>/dev/null && echo "  [OK] Pacman wolfweb.db.sig"
curl -fsS "$URLBASE/aur/wolfweb-bin.tar.gz" -o "$VERIFY_TMP/wolfweb-bin.tar.gz"
curl -fsS "$URLBASE/aur/wolfweb-bin.tar.gz.sig" | gpg --batch --verify - "$VERIFY_TMP/wolfweb-bin.tar.gz" 2>/dev/null && echo "  [OK] AUR wolfweb-bin.tar.gz.sig"
curl -fsS "$URLBASE/SHA256SUMS" -o "$VERIFY_TMP/SHA256SUMS"
curl -fsS "$URLBASE/SHA256SUMS.asc" | gpg --batch --verify - "$VERIFY_TMP/SHA256SUMS" 2>/dev/null && echo "  [OK] SHA256SUMS.asc"
echo "LINUX REPOSITORIES PUBLISHED & VERIFIED: $VERSION ($TARGET)"
