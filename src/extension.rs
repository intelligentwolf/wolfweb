//! The built-in WolfWeb extension (folder `extension/`): new-tab page, import, quick commands, notes panel, mouse
//! gestures. It is loaded into Chromium with `--load-extension` at every start.

use std::path::PathBuf;

/// Fixed by the public key in extension/manifest.json ("key"): Chromium derives an extension's id from the first
/// 128 bits of SHA-256 over that DER public key, written with the letters a–p. Checked at runtime: WolfWeb's
/// background service worker runs as chrome-extension://fhmfanjkjkjnbognbfdiegdineklmkjm/background.js.
pub const ID: &str = "fhmfanjkjkjnbognbfdiegdineklmkjm";

pub fn origin() -> String {
    format!("chrome-extension://{ID}")
}

/// Built-in WolfWeb pages that should render via `chrome://newtab/?wolfweb=<page>` so the omnibox hides both
/// `chrome-extension://<ID>/...` and the plugin chip while keeping WolfWeb's page content and footer behaviour.
const CLEAN_URL_PAGES: &[&str] = &[
    "entertainment.html",
    "daily.html",
    "settings.html",
    "import.html",
    "chains.html",
];

/// If `url` is a direct navigation to one of WolfWeb's built-in UI pages, return its clean `chrome://newtab/?wolfweb=…`
/// address (preserving any query string or fragment). Returns `None` for `newtab.html`, `do.html`, popups, side panels,
/// external sites, and other extensions.
pub fn builtin_page_target(url: &str) -> Option<String> {
    let prefix = format!("{}/", origin());
    let rest = url.strip_prefix(&prefix)?;
    let (before_hash, hash) = match rest.split_once('#') {
        Some((b, h)) => (b, Some(h)),
        None => (rest, None),
    };
    let (file, query) = match before_hash.split_once('?') {
        Some((f, q)) => (f, Some(q)),
        None => (before_hash, None),
    };
    if !CLEAN_URL_PAGES.contains(&file) {
        return None;
    }
    let mut target = file.to_string();
    if let Some(q) = query {
        target.push('?');
        target.push_str(q);
    }
    if let Some(h) = hash {
        target.push('#');
        target.push_str(h);
    }
    let encoded: String = url::form_urlencoded::byte_serialize(target.as_bytes()).collect();
    Some(format!("chrome://newtab/?wolfweb={encoded}"))
}

/// Read the bundled extension's `"version"` string from `extension/manifest.json`.
fn bundled_version() -> Option<String> {
    let text = std::fs::read_to_string(dir()?.join("manifest.json")).ok()?;
    let v: serde_json::Value = serde_json::from_str(&text).ok()?;
    v.get("version")?.as_str().map(ToOwned::to_owned)
}

/// Where the extension's files are: `extension/` beside the executable (Linux, Windows bundles), in the app's
/// Contents/Resources (macOS bundle — xtask puts it there), else the source tree (`cargo run`).
pub fn dir() -> Option<PathBuf> {
    let exe_dir = std::env::current_exe().ok()?.parent()?.to_path_buf();
    let candidates = [
        exe_dir.join("extension"),
        exe_dir.join("../Resources/extension"),
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("extension"),
    ];
    candidates.into_iter().find(|d| d.join("manifest.json").is_file()).and_then(|d| d.canonicalize().ok())
}

/// `--load-extension` value: ours plus any the user passed (comma-separated list).
pub fn load_extension_value(existing: &str) -> Option<String> {
    let ours = dir()?.to_string_lossy().to_string();
    let existing = existing.trim();
    if existing.split(',').any(|p| p == ours) {
        return None;
    }
    Some(if existing.is_empty() { ours } else { format!("{existing},{ours}") })
}

/// Source: chromium extensions/common/mojom/manifest.mojom:38 — ManifestLocation::kCommandLine = 8 (--load-extension).
const LOCATION_COMMAND_LINE: i64 = 8;

/// Source: chromium chrome/browser/ui/extensions/settings_api_bubble_helpers.cc:69 kNtpOverridingExtensionAcknowledged
/// = "ack_ntp_bubble" — set when the user keeps an extension's new-tab page (extension_settings_overridden_dialog.cc
/// AcknowledgeControllingExtension); the dialog doesn't show again once it is true (:148-170).
const ACK_NTP: &str = "ack_ntp_bubble";

/// Before Chromium starts, keep WolfWeb's built-in extension working:
/// - Mark Chromium's "an extension changed your new-tab page — keep it?" question as answered. WolfWeb's new-tab page
///   *is* WolfWeb, not something that took it over; answering "change it back" disables the whole built-in extension
///   (extension_settings_overridden_dialog.cc:330-334 DISABLE_USER_ACTION) and with it import, quick commands, notes…
///   (observed: disable_reasons [1] after that prompt).
/// - On a brand-new profile (no Preferences yet), answer it before Chromium's first run: without this the question
///   came up on a new install, and "change it back" turned WolfWeb's own pages off (observed on a fresh Nobara
///   install, 2026-11-04: disable_reasons [1], the Daily and settings "blocked"). An entry with no "location" is
///   skipped when Chromium loads extensions (extension_prefs.cc:1574-1576 GetInstalledInfoHelper), and installing
///   from --load-extension updates that same entry, keeping what's already in it (extension_prefs.cc:1498-1512
///   OnExtensionInstalled, ScopedExtensionPrefUpdate).
/// - Re-enable it if it was disabled anyway.
/// - Forget the entry if it was re-registered as an unpacked extension (pressing Reload in chrome://extensions does
///   that), which Chromium disables outside developer mode (chrome/browser/extensions/extension_management.cc:437-456,
///   DISABLE_UNSUPPORTED_DEVELOPER_EXTENSION); Chromium then registers it afresh from --load-extension.
pub fn repair_profile(root: &std::path::Path) {
    // Another WolfWeb owns the profile right now (Chromium's process-singleton lock): leave its files alone.
    if crate::profile::in_use(root) {
        return;
    }
    let prefs = root.join("Default").join("Preferences");
    if !prefs.exists() {
        let seeded = std::fs::create_dir_all(root.join("Default")).and_then(|_| std::fs::write(&prefs, fresh_prefs()));
        if seeded.is_err() {
            eprintln!("wolfweb: couldn't prepare the new profile; Chromium may ask about WolfWeb's new-tab page");
        }
        return;
    }
    let Ok(text) = std::fs::read_to_string(&prefs) else { return };
    let version = bundled_version();
    if let Some(fixed) = repaired_prefs_with_version(&text, version.as_deref()) {
        let tmp = prefs.with_extension("wolfweb-tmp");
        if std::fs::write(&tmp, fixed).is_ok() {
            let _ = std::fs::rename(&tmp, &prefs);
        }
    }
}

/// A new profile's Preferences: only the built-in extension's new-tab question, answered.
fn fresh_prefs() -> String {
    serde_json::json!({ "extensions": { "settings": { ID: { ACK_NTP: true } } } }).to_string()
}

/// The repaired Preferences JSON, or None when nothing needs changing.
#[cfg(test)]
fn repaired_prefs(text: &str) -> Option<String> {
    repaired_prefs_with_version(text, None)
}

/// Same as `repaired_prefs`, and also clears Chromium's cached `service_worker_registration_info` when its recorded
/// version differs from the bundled `extension/manifest.json` version so an updated WolfWeb always boots its new
/// background service worker (observed 2026-12-28: Preferences stayed on 0.1.307.497 while 0.1.361.504 was deployed).
fn repaired_prefs_with_version(text: &str, current_version: Option<&str>) -> Option<String> {
    let mut v: serde_json::Value = serde_json::from_str(text).ok()?;
    let settings = v.pointer_mut("/extensions/settings")?.as_object_mut()?;
    let entry = settings.get_mut(ID)?.as_object_mut()?;
    // Not registered yet (only fresh_prefs' answer so far): nothing to repair.
    let location = entry.get("location")?;
    if location.as_i64() != Some(LOCATION_COMMAND_LINE) {
        settings.remove(ID);
        return serde_json::to_string(&v).ok();
    }
    let disabled = entry.get("disable_reasons").and_then(|d| d.as_array()).is_some_and(|d| !d.is_empty());
    let acked = entry.get(ACK_NTP).and_then(|a| a.as_bool()) == Some(true);
    let sw_stale = current_version.is_some_and(|cur| {
        entry
            .get("service_worker_registration_info")
            .and_then(|info| info.get("version"))
            .and_then(|ver| ver.as_str())
            .is_some_and(|reg_ver| reg_ver != cur)
    });
    if !disabled && acked && !sw_stale {
        return None;
    }
    if disabled {
        entry.remove("disable_reasons");
    }
    if !acked {
        entry.insert(ACK_NTP.to_string(), serde_json::Value::Bool(true));
    }
    if sw_stale {
        entry.remove("service_worker_registration_info");
        entry.remove("has_started_service_worker");
    }
    serde_json::to_string(&v).ok()
}

#[cfg(test)]
mod tests {
    use super::*;
    use sha2::{Digest, Sha256};

    #[test]
    fn built_in_extension_is_kept_working() {
        let get = |json: &str| -> serde_json::Value { serde_json::from_str(json).unwrap() };
        // Healthy and acknowledged: untouched.
        let ok = format!(r#"{{"extensions":{{"settings":{{"{ID}":{{"location":8,"ack_ntp_bubble":true}}}}}}}}"#);
        assert!(repaired_prefs(&ok).is_none());
        // Never asked yet: acknowledged up front.
        let fresh = format!(r#"{{"extensions":{{"settings":{{"{ID}":{{"location":8}}}}}}}}"#);
        let fixed = get(&repaired_prefs(&fresh).unwrap());
        assert_eq!(fixed["extensions"]["settings"][ID]["ack_ntp_bubble"], true);
        // Turned off by "change it back" (disable reason 1): on again, and acknowledged.
        let off = format!(r#"{{"extensions":{{"settings":{{"{ID}":{{"location":8,"disable_reasons":[1]}}}}}}}}"#);
        let fixed = get(&repaired_prefs(&off).unwrap());
        assert!(fixed["extensions"]["settings"][ID].get("disable_reasons").is_none());
        assert_eq!(fixed["extensions"]["settings"][ID]["ack_ntp_bubble"], true);
        // Re-registered as unpacked: forgotten, other extensions kept.
        // A new profile's seed is left as it is until Chromium registers the extension.
        assert!(repaired_prefs(&fresh_prefs()).is_none());
        let seed: serde_json::Value = serde_json::from_str(&fresh_prefs()).unwrap();
        assert_eq!(seed["extensions"]["settings"][ID]["ack_ntp_bubble"], true);
        let unpacked = format!(r#"{{"extensions":{{"settings":{{"{ID}":{{"location":4}},"other":{{"location":4}}}}}}}}"#);
        let fixed = get(&repaired_prefs(&unpacked).unwrap());
        assert!(fixed["extensions"]["settings"].get(ID).is_none());
        assert!(fixed["extensions"]["settings"].get("other").is_some());
        assert!(repaired_prefs(r#"{"extensions":{"settings":{}}}"#).is_none());
        assert!(repaired_prefs("not json").is_none());
    }

    #[test]
    fn builtin_page_target_routes_only_allowed_pages() {
        let o = origin();
        assert_eq!(builtin_page_target(&format!("{o}/entertainment.html")).as_deref(), Some("chrome://newtab/?wolfweb=entertainment.html"));
        assert_eq!(
            builtin_page_target(&format!("{o}/entertainment.html#fullscreen")).as_deref(),
            Some("chrome://newtab/?wolfweb=entertainment.html%23fullscreen")
        );
        assert_eq!(builtin_page_target(&format!("{o}/daily.html")).as_deref(), Some("chrome://newtab/?wolfweb=daily.html"));
        assert_eq!(builtin_page_target(&format!("{o}/settings.html")).as_deref(), Some("chrome://newtab/?wolfweb=settings.html"));
        assert_eq!(builtin_page_target(&format!("{o}/import.html#welcome")).as_deref(), Some("chrome://newtab/?wolfweb=import.html%23welcome"));
        assert_eq!(builtin_page_target(&format!("{o}/chains.html")).as_deref(), Some("chrome://newtab/?wolfweb=chains.html"));
        // Excluded WolfWeb pages and external URLs stay untouched.
        assert_eq!(builtin_page_target(&format!("{o}/newtab.html")), None);
        assert_eq!(builtin_page_target(&format!("{o}/do.html#cmd=new-tab")), None);
        assert_eq!(builtin_page_target(&format!("{o}/palette.html")), None);
        assert_eq!(builtin_page_target(&format!("{o}/panel.html")), None);
        assert_eq!(builtin_page_target(&format!("{o}/statusstrip.html?window=1")), None);
        assert_eq!(builtin_page_target("https://example.com/entertainment.html"), None);
        assert_eq!(builtin_page_target("chrome-extension://aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/entertainment.html"), None);
    }

    #[test]
    fn stale_service_worker_registration_is_cleared() {
        let stale = format!(
            r#"{{"extensions":{{"settings":{{"{ID}":{{"location":8,"ack_ntp_bubble":true,"has_started_service_worker":true,"service_worker_registration_info":{{"version":"0.1.307.497"}}}}}}}}}}"#
        );
        assert!(repaired_prefs_with_version(&stale, Some("0.1.307.497")).is_none());
        let fixed: serde_json::Value = serde_json::from_str(&repaired_prefs_with_version(&stale, Some("0.1.361.504")).unwrap()).unwrap();
        let entry = &fixed["extensions"]["settings"][ID];
        assert!(entry.get("service_worker_registration_info").is_none());
        assert!(entry.get("has_started_service_worker").is_none());
        assert_eq!(entry["ack_ntp_bubble"], true);
    }

    /// The id must match the manifest key (Chromium: crx_file::id_util::GenerateId — SHA-256 of the key, first 16
    /// bytes, each nibble as 'a' + value).
    #[test]
    fn id_matches_manifest_key() {
        let manifest: serde_json::Value =
            serde_json::from_str(include_str!("../extension/manifest.json")).expect("manifest.json parses");
        let key = manifest["key"].as_str().expect("manifest has a key");
        let der = base64_decode(key);
        let hash = Sha256::digest(&der);
        let id: String = hash[..16].iter().flat_map(|b| [b >> 4, b & 0xf]).map(|n| (b'a' + n) as char).collect();
        assert_eq!(id, ID);
    }

    fn base64_decode(s: &str) -> Vec<u8> {
        const T: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
        let mut out = Vec::new();
        let mut buf = 0u32;
        let mut bits = 0;
        for c in s.bytes().filter(|c| *c != b'=') {
            let v = T.iter().position(|t| *t == c).expect("base64 character") as u32;
            buf = (buf << 6) | v;
            bits += 6;
            if bits >= 8 {
                bits -= 8;
                out.push((buf >> bits) as u8);
                buf &= (1 << bits) - 1;
            }
        }
        out
    }
}
