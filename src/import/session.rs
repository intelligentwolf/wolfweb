//! A Chromium-family browser's pinned tabs, read from its last session file — so Vivaldi's (or Chrome's) pinned tabs
//! can be brought into WolfWeb (import.html → pinned.js adopt()).
//!
//! Every format detail below is Chromium 156's (the source WolfWeb's engine is built from,
//! ~/wolfweb-cef-build/download/chromium/src), checked against Paul's Vivaldi profile on 9 Nov 2026 (version 3 file,
//! 31 pinned tabs):
//! - Where: `<profile>/Sessions/Session_<timestamp>` — components/sessions/core/session_constants.cc:9-24
//!   (kSessionsDirectory "Sessions", kSessionFileNamePrefix "Session", kTimestampSeparator "_"). The last session is
//!   the file with the highest timestamp (command_storage_backend.cc:564-580 TimestampFromPath — the part after "_"
//!   as an int64; :785-808 FindLastSessionFile; :823-840 newest first). "Sessions_Encrypted" (version 5) needs the
//!   browser's OS key and isn't read.
//! - Header: int32 signature 0x53534E53 ("SNSS"), int32 version (command_storage_backend.cc:47-66; 3 =
//!   kFileVersionWithMarker, 5 = kFileVersionEncryptedWithOSCrypt). Then commands to the end of the file.
//! - Command: uint16 size, then `size` bytes — a uint8 id and its contents (session_command.h:45-48 id_type uint8_t,
//!   size_type uint16_t; session_command.cc:121-170 GetSerializedSize / DeserializeCleartext). Id 255 is the
//!   initial-state marker (command_storage_backend.cc:68), skipped as Read() does (:257-270). A short last command is
//!   a write that was cut off (:363-391) — what came before it stands.
//! - Commands used (session_service_commands.cc:60-112 ids, :570-870 how restore reads them; payloads are fixed-size
//!   structs copied whole, session_command.cc:48-54, so a size mismatch means "not this command"):
//!   0 SetTabWindow {int32 window_id, int32 tab_id}; 2 SetTabIndexInWindow {int32 id, int32 index} (:144-149
//!   IDAndIndexPayload); 7 SetSelectedNavigationIndex (IDAndIndexPayload); 12 SetPinnedState {int32 tab_id, bool}
//!   (:187-190, 8 bytes with padding); 16 TabClosed / 17 WindowClosed {int32 id, int64 close_time} (:119-122, 16
//!   bytes); 6 UpdateTabNavigation, a Pickle (base_session_service_commands.cc:181-189): int32 tab_id, then
//!   SerializedNavigationEntry (serialized_navigation_entry.cc:173-182): int32 index, string url, ….
//! - Pickle (base/pickle.cc:158-183 WithData): uint32 payload_size header; the payload is the last payload_size
//!   bytes; each int32 is 4 bytes and a string is int32 length + bytes, padded to a multiple of 4 (:71-146).
//! - Ints are native-endian (base::U16FromNativeEndian, ReadNativeEndian); every platform WolfWeb runs on is
//!   little-endian.

use std::collections::{BTreeMap, HashMap, HashSet};
use std::path::{Path, PathBuf};

/// Source: command_storage_backend.cc:58 kFileSignature.
const FILE_SIGNATURE: i32 = 0x5353_4E53;
/// Source: command_storage_backend.cc:51 kFileVersionWithMarker.
const FILE_VERSION_WITH_MARKER: i32 = 3;
/// Source: command_storage_backend.cc:54 kFileVersionEncryptedWithOSCrypt.
const FILE_VERSION_ENCRYPTED: i32 = 5;

/// Source: session_service_commands.cc:60-87.
const CMD_SET_TAB_WINDOW: u8 = 0;
const CMD_SET_TAB_INDEX_IN_WINDOW: u8 = 2;
const CMD_UPDATE_TAB_NAVIGATION: u8 = 6;
const CMD_SET_SELECTED_NAVIGATION_INDEX: u8 = 7;
const CMD_SET_PINNED_STATE: u8 = 12;
const CMD_TAB_CLOSED: u8 = 16;
const CMD_WINDOW_CLOSED: u8 = 17;

#[derive(Default)]
struct Tab {
    window: i32,
    visual_index: i32,
    pinned: bool,
    navigations: BTreeMap<i32, String>,
    current: i32,
}

/// The pinned tabs (their current addresses) of the profile's last session, in window then tab order. Pages that
/// aren't web pages (the other browser's own start page, for one) are left out.
pub fn pinned_tabs(profile: &Path) -> Result<Vec<String>, String> {
    let Some(file) = last_session_file(&profile.join("Sessions")) else {
        if profile.join("Sessions_Encrypted").is_dir() {
            return Err("That browser keeps its open tabs encrypted, so WolfWeb can't read its pinned tabs.".into());
        }
        return Err("That browser has no saved session, so there are no pinned tabs to bring over.".into());
    };
    let bytes = std::fs::read(&file).map_err(|e| format!("Couldn't read that browser's session: {e}"))?;
    parse_pinned(&bytes)
}

/// The `Session_<timestamp>` file with the highest timestamp (command_storage_backend.cc TimestampFromPath).
fn last_session_file(dir: &Path) -> Option<PathBuf> {
    std::fs::read_dir(dir)
        .ok()?
        .filter_map(|e| e.ok())
        .filter_map(|e| {
            let name = e.file_name().into_string().ok()?;
            let parts: Vec<&str> = name.split('_').filter(|p| !p.is_empty()).collect();
            if parts.len() != 2 || parts[0] != "Session" {
                return None;
            }
            let stamp: i64 = parts[1].parse().ok()?;
            e.path().is_file().then(|| (stamp, e.path()))
        })
        .max_by_key(|(stamp, _)| *stamp)
        .map(|(_, path)| path)
}

fn i32_at(b: &[u8], at: usize) -> Option<i32> {
    Some(i32::from_le_bytes(b.get(at..at + 4)?.try_into().ok()?))
}

/// Pickle payload of an UpdateTabNavigation command → (tab id, navigation index, url).
fn read_navigation(contents: &[u8]) -> Option<(i32, i32, String)> {
    let payload_size = u32::from_le_bytes(contents.get(0..4)?.try_into().ok()?) as usize;
    let header_size = contents.len().checked_sub(payload_size)?;
    if header_size < 4 || !header_size.is_multiple_of(4) {
        return None;
    }
    let p = &contents[header_size..];
    let tab = i32_at(p, 0)?;
    let index = i32_at(p, 4)?;
    let len = usize::try_from(i32_at(p, 8)?).ok()?;
    let url = p.get(12..12 + len)?;
    Some((tab, index, String::from_utf8_lossy(url).into_owned()))
}

fn parse_pinned(bytes: &[u8]) -> Result<Vec<String>, String> {
    if i32_at(bytes, 0) != Some(FILE_SIGNATURE) {
        return Err("That browser's session file isn't one WolfWeb can read.".into());
    }
    match i32_at(bytes, 4) {
        Some(FILE_VERSION_WITH_MARKER) => {}
        Some(FILE_VERSION_ENCRYPTED) => {
            return Err("That browser keeps its open tabs encrypted, so WolfWeb can't read its pinned tabs.".into())
        }
        _ => return Err("That browser's session file is a version WolfWeb can't read.".into()),
    }
    let mut tabs: HashMap<i32, Tab> = HashMap::new();
    let mut closed_windows: HashSet<i32> = HashSet::new();
    let mut at = 8;
    while let Some(size) = bytes.get(at..at + 2).map(|s| u16::from_le_bytes([s[0], s[1]]) as usize) {
        at += 2;
        let Some(command) = bytes.get(at..at + size) else { break }; // cut off mid-write: what came before stands
        at += size;
        let Some((&id, c)) = command.split_first() else { break };
        match (id, c.len()) {
            (CMD_SET_TAB_WINDOW, 8) => {
                let (w, t) = (i32_at(c, 0).unwrap_or(0), i32_at(c, 4).unwrap_or(0));
                tabs.entry(t).or_default().window = w;
            }
            (CMD_SET_TAB_INDEX_IN_WINDOW, 8) => {
                tabs.entry(i32_at(c, 0).unwrap_or(0)).or_default().visual_index = i32_at(c, 4).unwrap_or(0);
            }
            (CMD_SET_SELECTED_NAVIGATION_INDEX, 8) => {
                tabs.entry(i32_at(c, 0).unwrap_or(0)).or_default().current = i32_at(c, 4).unwrap_or(0);
            }
            (CMD_SET_PINNED_STATE, 8) => {
                tabs.entry(i32_at(c, 0).unwrap_or(0)).or_default().pinned = c[4] != 0;
            }
            (CMD_TAB_CLOSED, 16) => {
                tabs.remove(&i32_at(c, 0).unwrap_or(0));
            }
            (CMD_WINDOW_CLOSED, 16) => {
                closed_windows.insert(i32_at(c, 0).unwrap_or(0));
            }
            (CMD_UPDATE_TAB_NAVIGATION, _) => {
                if let Some((t, index, url)) = read_navigation(c) {
                    tabs.entry(t).or_default().navigations.insert(index, url);
                }
            }
            _ => {}
        }
    }
    let mut pinned: Vec<&Tab> = tabs.values().filter(|t| t.pinned && !closed_windows.contains(&t.window)).collect();
    pinned.sort_by_key(|t| (t.window, t.visual_index));
    Ok(pinned
        .into_iter()
        .filter_map(|t| t.navigations.get(&t.current).cloned())
        .filter(|u| {
            let u = u.to_ascii_lowercase();
            u.starts_with("https://") || u.starts_with("http://")
        })
        .collect())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn command(out: &mut Vec<u8>, id: u8, contents: &[u8]) {
        out.extend_from_slice(&((contents.len() + 1) as u16).to_le_bytes());
        out.push(id);
        out.extend_from_slice(contents);
    }

    fn ints(v: &[i32]) -> Vec<u8> {
        v.iter().flat_map(|i| i.to_le_bytes()).collect()
    }

    fn pinned_state(tab: i32, on: bool) -> Vec<u8> {
        let mut c = ints(&[tab]);
        c.extend_from_slice(&[on as u8, 0, 0, 0]);
        c
    }

    fn closed(id: i32) -> Vec<u8> {
        let mut c = ints(&[id, 0]);
        c.extend_from_slice(&0i64.to_le_bytes());
        c
    }

    fn navigation(tab: i32, index: i32, url: &str) -> Vec<u8> {
        let mut payload = ints(&[tab, index, url.len() as i32]);
        payload.extend_from_slice(url.as_bytes());
        while !payload.len().is_multiple_of(4) {
            payload.push(0);
        }
        payload.extend_from_slice(&ints(&[0])); // title (empty string16) and the rest, as a real entry carries
        let mut c = (payload.len() as u32).to_le_bytes().to_vec();
        c.extend_from_slice(&payload);
        c
    }

    fn file(commands: impl FnOnce(&mut Vec<u8>)) -> Vec<u8> {
        let mut out = ints(&[FILE_SIGNATURE, FILE_VERSION_WITH_MARKER]);
        command(&mut out, 255, &[]);
        commands(&mut out);
        out
    }

    #[test]
    fn pinned_tabs_in_order_at_their_current_page() {
        let bytes = file(|o| {
            for (tab, index) in [(11, 1), (12, 0), (13, 2)] {
                command(o, CMD_SET_TAB_WINDOW, &ints(&[1, tab]));
                command(o, CMD_SET_TAB_INDEX_IN_WINDOW, &ints(&[tab, index]));
            }
            command(o, CMD_UPDATE_TAB_NAVIGATION, &navigation(11, 0, "https://a.example/"));
            command(o, CMD_UPDATE_TAB_NAVIGATION, &navigation(11, 1, "https://a.example/later"));
            command(o, CMD_SET_SELECTED_NAVIGATION_INDEX, &ints(&[11, 1]));
            command(o, CMD_UPDATE_TAB_NAVIGATION, &navigation(12, 0, "https://b.example/"));
            command(o, CMD_UPDATE_TAB_NAVIGATION, &navigation(13, 0, "https://c.example/"));
            command(o, CMD_SET_PINNED_STATE, &pinned_state(11, true));
            command(o, CMD_SET_PINNED_STATE, &pinned_state(12, true));
            // 13 is not pinned.
        });
        assert_eq!(parse_pinned(&bytes).unwrap(), vec!["https://b.example/", "https://a.example/later"]);
    }

    #[test]
    fn unpinned_closed_and_non_web_tabs_are_left_out() {
        let bytes = file(|o| {
            for tab in [21, 22, 23, 24] {
                command(o, CMD_SET_TAB_WINDOW, &ints(&[tab / 10, tab]));
                command(o, CMD_SET_PINNED_STATE, &pinned_state(tab, true));
            }
            command(o, CMD_SET_TAB_WINDOW, &ints(&[3, 24])); // tab 24 moves to window 3, which then closes
            command(o, CMD_UPDATE_TAB_NAVIGATION, &navigation(21, 0, "https://kept.example/"));
            command(o, CMD_UPDATE_TAB_NAVIGATION, &navigation(22, 0, "https://closed-tab.example/"));
            command(o, CMD_UPDATE_TAB_NAVIGATION, &navigation(23, 0, "chrome://vivaldi-webui/startpage"));
            command(o, CMD_UPDATE_TAB_NAVIGATION, &navigation(24, 0, "https://closed-window.example/"));
            command(o, CMD_TAB_CLOSED, &closed(22));
            command(o, CMD_WINDOW_CLOSED, &closed(3));
        });
        assert_eq!(parse_pinned(&bytes).unwrap(), vec!["https://kept.example/"]);

        let unpinned = file(|o| {
            command(o, CMD_SET_TAB_WINDOW, &ints(&[1, 5]));
            command(o, CMD_UPDATE_TAB_NAVIGATION, &navigation(5, 0, "https://x.example/"));
            command(o, CMD_SET_PINNED_STATE, &pinned_state(5, true));
            command(o, CMD_SET_PINNED_STATE, &pinned_state(5, false));
        });
        assert!(parse_pinned(&unpinned).unwrap().is_empty());
    }

    #[test]
    fn a_cut_off_last_command_keeps_what_came_before() {
        let mut bytes = file(|o| {
            command(o, CMD_SET_TAB_WINDOW, &ints(&[1, 7]));
            command(o, CMD_UPDATE_TAB_NAVIGATION, &navigation(7, 0, "https://whole.example/"));
            command(o, CMD_SET_PINNED_STATE, &pinned_state(7, true));
        });
        bytes.extend_from_slice(&40u16.to_le_bytes());
        bytes.extend_from_slice(&[CMD_UPDATE_TAB_NAVIGATION, 1, 2, 3]);
        assert_eq!(parse_pinned(&bytes).unwrap(), vec!["https://whole.example/"]);
    }

    #[test]
    fn other_files_and_versions_are_refused() {
        assert!(parse_pinned(b"not a session").is_err());
        assert!(parse_pinned(&ints(&[FILE_SIGNATURE, FILE_VERSION_ENCRYPTED])).unwrap_err().contains("encrypted"));
        assert!(parse_pinned(&ints(&[FILE_SIGNATURE, 1])).is_err());
    }

    #[test]
    fn the_newest_session_file_is_read() {
        let dir = tempfile::tempdir().unwrap();
        let sessions = dir.path().join("Sessions");
        std::fs::create_dir(&sessions).unwrap();
        for name in ["Session_13438194910629350", "Session_13438198716509218", "Tabs_13438198717192376", "Session_x"] {
            std::fs::write(sessions.join(name), b"").unwrap();
        }
        assert_eq!(last_session_file(&sessions).unwrap().file_name().unwrap(), "Session_13438198716509218");
        assert!(pinned_tabs(&dir.path().join("nowhere")).is_err());
    }
}
