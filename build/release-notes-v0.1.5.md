**WolfWeb v0.1.5** introduces **WolfWeb TV (Entertainment Mode)** with 37 official brand logos, distinct right-hand **WolfNews** and **WolfWeb TV** toolbar buttons that keep you in the same tab, cleaner built-in page URLs, and a fix so closed pinned tabs stay closed across restarts.

## What's changed

- **WolfWeb TV (Entertainment Mode)** — a Firestick-style 10-foot TV launcher with 37 official brand logos across popular subscription services (Prime Video, Netflix, Disney+, Apple TV+, Paramount+, NOW, Crunchyroll, discovery+, MUBI) and free live TV & movie channels (Pluto TV, Plex Free TV, Tubi, Rakuten TV Free, ARTE.tv, YouTube Free Movies, NASA+, Internet Archive Films, BBC iPlayer, ITVX, Channel 4, U, 5, Sky News Live, France 24, DW, NHK World, Red Bull TV, Twitch, YouTube, Radio Garden, and more), 2D keyboard/remote navigation, custom channels, persistent full-screen window mode, and an auto-hiding top-edge bar.
- **Right-hand WolfNews & WolfWeb TV toolbar buttons** — distinct icon+text pill buttons on the right-hand side of the main toolbar (outside the bookmarks bar), keeping navigation in the same unpinned tab when switching between channels and the WolfWeb TV launcher while protecting pinned tabs. Includes fallback buttons for stock-engine builds and removes legacy bookmarks-bar shortcuts automatically.
- **Clean built-in page URLs** — hides `chrome-extension://…` addresses and the plugin chip on WolfWeb's built-in pages (WolfWeb TV, WolfNews, settings, import, and command chains).
- **Pinned tab persistence fix** — explicitly closed pinned tabs stay closed across restarts instead of reopening, while tabs open when a window closes still restore next time.
- **Native installers, packages & signed Linux repositories** — Windows NSIS Setup (`WolfWeb-v0.1.5-windows-x86_64-Setup.exe`) & `.zip`, macOS `.dmg` & `.zip`, Linux `.deb` (`wolfweb_0.1.5_amd64.deb`), `.rpm` (`wolfweb-0.1.5-1.x86_64.rpm`), Arch `.pkg.tar.zst` (`wolfweb-0.1.5-1-x86_64.pkg.tar.zst`) & portable `.tar.gz`, and signed, content-hashed APT/RPM/Pacman/AUR repositories at `https://intelligentwolf.github.io/wolfweb/linux`:

  ```bash
  sudo bash -c "$(curl -fsSL https://intelligentwolf.github.io/wolfweb/linux/setup.sh)"
  ```

## Checking your download

Every file has a SHA-256 checksum in `SHA256SUMS` / `SHA256SUMS.txt`, a keyless cosign signature (`*.cosign.bundle`) and GitHub SLSA build provenance.

Built by CodeWolf & IntelligentWolf Ltd
