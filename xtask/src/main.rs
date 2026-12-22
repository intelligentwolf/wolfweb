//! `cargo run -p xtask -- bundle [--release]` — build WolfWeb and assemble a runnable bundle in dist/:
//! - Linux:   dist/wolfweb-linux-<arch>/   (wolfweb + the CEF runtime beside it + extension/)
//! - Windows: dist/wolfweb-windows-<arch>/ (wolfweb.exe = CEF's bootstrap.exe, wolfweb.dll, CEF runtime, extension\)
//! - macOS:   dist/WolfWeb.app             (helper apps, framework, Info.plists — via cef-rs's bundler)
//!
//! The CEF runtime comes from $CEF_PATH (scripts/fetch-cef.sh puts it in third_party/cef; .cargo/config.toml sets
//! CEF_PATH to that).

use anyhow::{bail, Context, Result};
use std::path::{Path, PathBuf};
use std::process::Command;

#[cfg(any(target_os = "windows", test))]
mod win_icon;

fn main() -> Result<()> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    match args.first().map(String::as_str) {
        Some("bundle") => {
            let release = args.iter().any(|a| a == "--release");
            let out = bundle(release)?;
            println!("Run WolfWeb: {}", out.display());
            Ok(())
        }
        _ => bail!("usage: cargo run -p xtask -- bundle [--release]"),
    }
}

fn root() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).parent().expect("xtask lives inside the WolfWeb repo").to_path_buf()
}

fn cef_dir(root: &Path) -> Result<PathBuf> {
    let dir = std::env::var_os("CEF_PATH").map(PathBuf::from).unwrap_or_else(|| root.join("third_party/cef"));
    let dir = if dir.is_absolute() { dir } else { root.join(dir) };
    if !dir.join("archive.json").is_file() {
        bail!("no CEF runtime in {} — run scripts/fetch-cef.sh first", dir.display());
    }
    Ok(dir)
}

fn cargo_build(root: &Path, release: bool, what: &[&str]) -> Result<()> {
    let cargo = std::env::var_os("CARGO").unwrap_or_else(|| "cargo".into());
    let mut cmd = Command::new(cargo);
    cmd.current_dir(root).args(["build", "-p", "wolfweb"]).args(what);
    if release {
        cmd.arg("--release");
    }
    let status = cmd.status().context("couldn't run cargo")?;
    if !status.success() {
        bail!("cargo build failed");
    }
    Ok(())
}

fn target_dir(root: &Path, release: bool) -> PathBuf {
    let base = std::env::var_os("CARGO_TARGET_DIR").map(PathBuf::from).unwrap_or_else(|| root.join("target"));
    base.join(if release { "release" } else { "debug" })
}

/// Copy a directory tree (files and folders).
/// The built-in extension, stamped per build so an updated WolfWeb runs its updated background worker:
/// - its version becomes "<major>.<minor>.<days since 2026-01-01>.<minute of the day, UTC>" from the source
///   manifest's major.minor (Chrome's manifest "version" is one to four dot-separated integers, each 0-65535 —
///   developer.chrome.com/docs/extensions/reference/manifest/version; the days stay under that until the 2190s);
/// - background.js is shipped as background-<version>.js. Registering a service worker whose script address is
///   unchanged returns the existing registration without fetching the script (the Service Worker spec's Register
///   algorithm), so Chromium kept running the first background.js it ever installed (observed: Version ID 0 in
///   chrome://serviceworker-internals after several updates). A new address installs the new code.
fn copy_extension(root: &Path, dst: &Path) -> Result<()> {
    copy_tree(&root.join("extension"), dst)?;
    let path = dst.join("manifest.json");
    let text = std::fs::read_to_string(&path).context("extension/manifest.json")?;
    let key = "\"version\": \"";
    let start = text.find(key).context("no \"version\" in extension/manifest.json")? + key.len();
    let end = start + text[start..].find('"').context("unterminated \"version\" in extension/manifest.json")?;
    let mut parts = text[start..end].split('.');
    let (major, minor) = (parts.next().unwrap_or("0"), parts.next().unwrap_or("0"));
    let secs = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH)?.as_secs();
    // 2026-01-01T00:00:00Z = 1767225600 s after the Unix epoch.
    let since = secs.checked_sub(1_767_225_600).context("the clock is before 2026")?;
    let (days, minute) = (since / 86_400, (since % 86_400) / 60);
    let version = format!("{major}.{minor}.{days}.{minute}");
    let worker = format!("background-{version}.js");
    let text = format!("{}{version}{}", &text[..start], &text[end..]);
    let from = "\"service_worker\": \"background.js\"";
    if !text.contains(from) {
        bail!("extension/manifest.json has no {from}");
    }
    std::fs::write(&path, text.replacen(from, &format!("\"service_worker\": \"{worker}\""), 1))?;
    std::fs::rename(dst.join("background.js"), dst.join(&worker)).context("extension/background.js")?;
    Ok(())
}

fn copy_tree(src: &Path, dst: &Path) -> Result<()> {
    std::fs::create_dir_all(dst)?;
    for entry in std::fs::read_dir(src)? {
        let entry = entry?;
        let to = dst.join(entry.file_name());
        if entry.file_type()?.is_dir() {
            copy_tree(&entry.path(), &to)?;
        } else {
            std::fs::copy(entry.path(), &to).with_context(|| format!("copying {}", entry.path().display()))?;
        }
    }
    Ok(())
}

/// The CEF runtime files (not its headers, CMake files or wrapper sources). (macOS bundles copy the framework via
/// cef-rs's bundler instead.)
#[cfg(not(target_os = "macos"))]
fn copy_cef_runtime(cef: &Path, out: &Path, skip_exe: bool) -> Result<()> {
    for entry in std::fs::read_dir(cef)? {
        let entry = entry?;
        let name = entry.file_name().to_string_lossy().to_string();
        if matches!(name.as_str(), "include" | "cmake" | "libcef_dll" | "CMakeLists.txt" | "archive.json" | "README.txt")
            || name.ends_with(".md")
            || (skip_exe && name.ends_with(".exe"))
        {
            continue;
        }
        let to = out.join(&name);
        if entry.file_type()?.is_dir() {
            copy_tree(&entry.path(), &to)?;
        } else {
            std::fs::copy(entry.path(), &to)?;
        }
    }
    Ok(())
}

#[cfg(not(target_os = "macos"))]
fn fresh(dir: &Path) -> Result<()> {
    if dir.exists() {
        std::fs::remove_dir_all(dir)?;
    }
    std::fs::create_dir_all(dir)?;
    Ok(())
}

#[cfg(target_os = "linux")]
fn bundle(release: bool) -> Result<PathBuf> {
    let root = root();
    let cef = cef_dir(&root)?;
    cargo_build(&root, release, &["--bin", "wolfweb"])?;
    let out = root.join(format!("dist/wolfweb-linux-{}", std::env::consts::ARCH));
    fresh(&out)?;
    copy_cef_runtime(&cef, &out, false)?;
    // CEF's runtime dir may contain an empty mode-0700 `extensions` folder from local runs; don't ship it.
    let extra_ext = out.join("extensions");
    if extra_ext.is_dir() {
        std::fs::remove_dir_all(&extra_ext)?;
    }
    std::fs::copy(target_dir(&root, release).join("wolfweb"), out.join("wolfweb"))?;
    copy_extension(&root, &out.join("extension"))?;
    std::fs::copy(root.join("resources/brand/wolf-256.png"), out.join("wolfweb.png"))?;
    std::fs::copy(root.join("LICENSE"), out.join("LICENSE"))?;
    let icons_out = out.join("icons");
    std::fs::create_dir_all(&icons_out)?;
    for size in [16, 24, 32, 48, 64, 128, 256] {
        let name = format!("wolf-{size}.png");
        std::fs::copy(root.join("resources/brand").join(&name), icons_out.join(&name))
            .with_context(|| format!("copying icon {name}"))?;
    }
    Ok(out.join("wolfweb"))
}

/// Windows with the sandbox (cef-rs cef/src/build_util/win/mod.rs copy_app, sandbox branch): CEF's bootstrap.exe
/// is shipped as wolfweb.exe and loads wolfweb.dll (src/win.rs RunWinMain); the manifest sits beside it.
#[cfg(target_os = "windows")]
fn bundle(release: bool) -> Result<PathBuf> {
    let root = root();
    let cef = cef_dir(&root)?;
    cargo_build(&root, release, &["--lib"])?;
    let out = root.join(format!("dist/wolfweb-windows-{}", std::env::consts::ARCH));
    fresh(&out)?;
    copy_cef_runtime(&cef, &out, true)?;
    std::fs::copy(cef.join("bootstrap.exe"), out.join("wolfweb.exe")).context("CEF's bootstrap.exe")?;
    let ico = std::fs::read(root.join("resources/win/wolfweb.ico")).context("resources/win/wolfweb.ico")?;
    win_icon::replace_exe_icon(&out.join("wolfweb.exe"), &ico)?;
    std::fs::copy(root.join("resources/win/wolfweb.exe.manifest"), out.join("wolfweb.exe.manifest"))?;
    std::fs::copy(target_dir(&root, release).join("wolfweb.dll"), out.join("wolfweb.dll"))?;
    std::fs::copy(root.join("resources/win/wolfweb.ico"), out.join("wolfweb.ico"))?;
    std::fs::copy(root.join("LICENSE"), out.join("LICENSE"))?;
    copy_extension(&root, &out.join("extension"))?;
    Ok(out.join("wolfweb.exe"))
}

/// macOS: cef-rs's bundler (cef/src/build_util/mac.rs bundle) makes wolfweb.app with the framework, the five
/// "wolfweb Helper (…)" apps and the Info.plists, and compiles resources/mac (MainMenu.xib → .nib, the icon).
/// The built-in extension goes in Contents/Resources (src/extension.rs dir() looks there).
#[cfg(target_os = "macos")]
fn bundle(release: bool) -> Result<PathBuf> {
    let root = root();
    cef_dir(&root)?;
    cargo_build(&root, release, &["--bin", "wolfweb", "--bin", "wolfweb_helper"])?;
    let out = root.join("dist");
    std::fs::create_dir_all(&out)?;
    let app = out.join("wolfweb.app");
    if app.exists() {
        std::fs::remove_dir_all(&app)?;
    }
    let version = semver::Version::parse(env!("CARGO_PKG_VERSION"))?;
    let info = cef::build_util::mac::BundleInfo {
        name: "WolfWeb".into(),
        identifier: "uk.co.intelligentwolf.wolfweb".into(),
        display_name: "WolfWeb".into(),
        development_region: "English".into(),
        version,
    };
    let app = cef::build_util::mac::bundle(
        &out,
        &target_dir(&root, release),
        "wolfweb",
        "wolfweb_helper",
        Some(root.join("resources")),
        info,
    )
    .map_err(|e| anyhow::anyhow!("{e:?}"))?;
    copy_extension(&root, &app.join("Contents/Resources/extension"))?;
    std::fs::copy(root.join("LICENSE"), app.join("Contents/Resources/LICENSE"))?;
    // Declare WolfWeb a handler for web addresses, so Launch Services lets it be the default browser
    // (src/default_browser.rs). plutil ships with macOS.
    let status = Command::new("plutil")
        .args(["-insert", "CFBundleURLTypes", "-json", r#"[{"CFBundleURLName":"Web site URL","CFBundleURLSchemes":["http","https"]}]"#])
        .arg(app.join("Contents/Info.plist"))
        .status()
        .context("couldn't run plutil")?;
    if !status.success() {
        bail!("plutil couldn't add the URL types to Info.plist");
    }
    Ok(app)
}
