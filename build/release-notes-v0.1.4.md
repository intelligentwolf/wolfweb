**WolfWeb v0.1.4** adds native installers and packages across every platform (Windows NSIS Setup, macOS `.dmg`, and Linux `.deb`, `.rpm`, and Arch `.pkg.tar.zst`) along with signed, content-hashed Linux package repositories, pinned-tab import from Chromium-family browsers, and an optional icons-only bookmarks bar.

## What's changed

- **Windows installer (`WolfWeb-v0.1.4-windows-x86_64-Setup.exe`)** — NSIS installer alongside the portable `.zip`. Installs to `%ProgramFiles%\WolfWeb` (upgrading in place), creates Start Menu and optional Desktop shortcuts, adds Add/Remove Programs metadata, and registers WolfWeb in Windows Default Apps (`http`, `https`, and HTML/web file types).
- **macOS disk image (`WolfWeb-v0.1.4-macos-arm64.dmg`)** — drag-to-Applications `.dmg` alongside the `.zip`, preserving `Chromium Embedded Framework.framework` symlinks and ad-hoc signed for Apple Silicon.
- **Linux packages & signed hashed repositories** — native `.deb` (`wolfweb_0.1.4_amd64.deb`), `.rpm` (`wolfweb-0.1.4-1.x86_64.rpm`), and Arch `.pkg.tar.zst` (`wolfweb-0.1.4-1-x86_64.pkg.tar.zst`) alongside the portable `.tar.gz`, with setuid `chrome-sandbox`, full hicolor icon set, `LICENSE`, and `etc/wolfweb-package` marker. Signed, content-hashed repositories — APT with `Acquire-By-Hash` (`by-hash/{MD5Sum,SHA1,SHA256,SHA512}`), RPM with SHA-256 `createrepo_c --unique-md-filenames`, Pacman (`repo-add --sign`), and AUR `wolfweb-bin` — are published at `https://intelligentwolf.github.io/wolfweb/linux`:

  ```bash
  sudo bash -c "$(curl -fsSL https://intelligentwolf.github.io/wolfweb/linux/setup.sh)"
  ```

- **Pinned tabs** — import pinned tabs from Vivaldi, Chrome, Chromium, Brave, Edge and Opera, and keep pinned tabs coming back at the page you pinned them on.
- **Icons-only bookmarks bar** — WolfWeb settings can display the bookmarks bar as page icons only with each name in its tooltip (on WolfWeb's own engine).

## Checking your download

Every file has a SHA-256 checksum in `SHA256SUMS` / `SHA256SUMS.txt`, a keyless cosign signature (`*.cosign.bundle`) and GitHub SLSA build provenance.

Built by CodeWolf & IntelligentWolf Ltd
