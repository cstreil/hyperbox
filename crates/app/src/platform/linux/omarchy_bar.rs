//! The widget in Omarchy's bar (docs/adr/fork-0003): a user-only socket in the profile's folder
//! that the widget reads, and the widget's own files, a plugin of the Omarchy shell that the app
//! carries in `data/omarchy-bar`. Only the person puts it on the bar, with the switch in Settings.

use std::hash::{DefaultHasher, Hash, Hasher};
use std::io;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::Arc;
use std::time::Duration;

use tokio::io::{AsyncBufReadExt, AsyncReadExt, AsyncWriteExt, BufReader};
use tokio::net::UnixStream;

use crate::omarchy_bar::{BarWidget, Feed};
use crate::service::service;

/// The plugin's id, and the name of its folder.
const ID: &str = "hyprpost.bar";
const SOCKET: &str = "bar.sock";
/// The longest line a widget sends.
const MAX_LINE: u64 = 1024;

const MANIFEST: &str = include_str!("../../../data/omarchy-bar/manifest.json");
/// The widget's code. The manifest names the first one.
const FILES: [(&str, &str); 5] = [
    (
        "Panel.qml",
        include_str!("../../../data/omarchy-bar/Panel.qml"),
    ),
    (
        "Feed.qml",
        include_str!("../../../data/omarchy-bar/Feed.qml"),
    ),
    (
        "HyperboxIcon.qml",
        include_str!("../../../data/omarchy-bar/HyperboxIcon.qml"),
    ),
    (
        "i18n/en.json",
        include_str!("../../../data/omarchy-bar/i18n/en.json"),
    ),
    (
        "i18n/de.json",
        include_str!("../../../data/omarchy-bar/i18n/de.json"),
    ),
];
/// The start of the name of a folder with one version of the code.
const CODE: &str = "code-";

pub struct OmarchyWidget;

impl BarWidget for OmarchyWidget {
    fn serve(&self, feed: Arc<Feed>) {
        service().spawn(async move {
            let home = hyperbox_core::profile::home();
            let listener = match hyperbox_mcp::server::bind_named(&home, SOCKET) {
                Ok(Some(listener)) => listener,
                Ok(None) => return log::info!("another Hyperbox feeds the bar widget"),
                Err(e) => return log::warn!("no bar widget: {e}"),
            };
            loop {
                match listener.accept().await {
                    Ok((stream, _)) => {
                        tokio::spawn(talk(stream, Arc::clone(&feed)));
                    }
                    // Out of file descriptors, say: wait instead of spinning.
                    Err(e) => {
                        log::warn!("a bar widget could not connect: {e}");
                        tokio::time::sleep(Duration::from_secs(1)).await;
                    }
                }
            }
        });
    }

    fn update(&self) {
        let Some(dir) = plugin_dir().filter(|d| d.is_dir()) else {
            return;
        };
        // Until the shell loads it, the older widget reads this version's feed: the feed only ever
        // gains fields.
        if let Err(e) = write_files(&dir) {
            log::warn!("the bar widget was not updated: {e}");
        }
    }

    fn placed(&self) -> bool {
        plugin_dir().is_some_and(|d| d.is_dir())
            && shell("listPlugins").is_ok_and(|list| enabled(&list, ID))
    }

    fn place(&self, on: bool) -> Result<(), String> {
        let dir = plugin_dir().ok_or("no home folder")?;
        if on {
            write_files(&dir).map_err(|e| e.to_string())?;
            shell("rescanPlugins")?;
            run("omarchy-bar", &["put", ID, "--section", "right"])?;
            // The profile that put it there feeds it.
            let home = hyperbox_core::profile::home().display().to_string();
            run("omarchy-bar", &["set", ID, "home", &home])?;
        } else {
            run("omarchy-plugin-disable", &[ID])?;
            match std::fs::remove_dir_all(&dir) {
                Err(e) if e.kind() != io::ErrorKind::NotFound => return Err(e.to_string()),
                _ => {}
            }
            shell("rescanPlugins")?;
        }
        Ok(())
    }
}

/// One widget: it gets each new line, and its lines are what the person chose.
async fn talk(stream: UnixStream, feed: Arc<Feed>) {
    let (_connected, mut lines) = feed.connect();
    let (read, mut write) = stream.into_split();
    let sends = async {
        loop {
            let line = lines.borrow_and_update().clone();
            if !line.is_empty()
                && write
                    .write_all(format!("{line}\n").as_bytes())
                    .await
                    .is_err()
            {
                return;
            }
            if lines.changed().await.is_err() {
                return;
            }
        }
    };
    let asks = async {
        let mut read = BufReader::new(read);
        let mut line = String::new();
        loop {
            line.clear();
            match (&mut read).take(MAX_LINE).read_line(&mut line).await {
                Ok(n) if n > 0 && line.ends_with('\n') => feed.ask(line.trim_end()),
                _ => return,
            }
        }
    };
    // Each runs until the widget goes; neither is started again, so no half line is lost.
    tokio::select! {
        () = sends => {}
        () = asks => {}
    }
}

fn config_dir() -> Option<PathBuf> {
    let set = |name| {
        std::env::var_os(name)
            .filter(|v| !v.is_empty())
            .map(PathBuf::from)
    };
    set("XDG_CONFIG_HOME").or_else(|| Some(set("HOME")?.join(".config")))
}

fn plugin_dir() -> Option<PathBuf> {
    plugin_dir_for(ID)
}

fn plugin_dir_for(id: &str) -> Option<PathBuf> {
    Some(config_dir()?.join("omarchy/plugins").join(id))
}

/// Moves a widget of the old name (`hyperbox.bar`) to this plugin id: writes the new files,
/// puts the new widget on the bar when the old one was there, disables and removes the old
/// plugin, and rescans. Idempotent: a second call finds no old plugin.
pub(crate) fn migrate_legacy() {
    let old_id = crate::name_migration::OLD_WIDGET_ID;
    let (Some(old_dir), Some(new_dir)) = (plugin_dir_for(old_id), plugin_dir()) else {
        return;
    };
    if old_dir == new_dir || !old_dir.is_dir() {
        return;
    }
    let was_enabled = shell("listPlugins").is_ok_and(|list| enabled(&list, old_id));
    if let Err(e) = write_files(&new_dir) {
        eprintln!("hyprpost: the bar widget was not moved: {e}");
        return;
    }
    let _ = shell("rescanPlugins");
    if was_enabled {
        if let Err(e) = run("omarchy-bar", &["put", ID, "--section", "right"]) {
            eprintln!("hyprpost: the bar widget was not put on the bar: {e}");
        }
        let home = hyperbox_core::profile::home().display().to_string();
        if let Err(e) = run("omarchy-bar", &["set", ID, "home", &home]) {
            eprintln!("hyprpost: the bar widget's profile was not set: {e}");
        }
    }
    let _ = run("omarchy-plugin-disable", &[old_id]);
    match std::fs::remove_dir_all(&old_dir) {
        Err(e) if e.kind() != io::ErrorKind::NotFound => {
            eprintln!("hyprpost: the old bar widget folder stays: {e}");
        }
        _ => {}
    }
    let _ = shell("rescanPlugins");
}

/// Writes this version of the widget. The shell keeps the code of a path that it loaded until it
/// starts again, so each version of the code has a folder of its own, and the manifest names it.
/// The shell watches the folder and loads the new path.
fn write_files(dir: &Path) -> io::Result<()> {
    write_version(dir, &FILES)
}

fn write_version(dir: &Path, files: &[(&str, &str)]) -> io::Result<()> {
    let mut hash = DefaultHasher::new();
    files.hash(&mut hash);
    let code = format!("{CODE}{:016x}", hash.finish());
    for (name, text) in files {
        write_changed(&dir.join(&code).join(name), text)?;
    }
    // After the code: the shell reads the manifest at once.
    let entry = files[0].0;
    let manifest = MANIFEST.replace(&format!("\"{entry}\""), &format!("\"{code}/{entry}\""));
    write_changed(&dir.join("manifest.json"), &manifest)?;
    // The versions before, and the code beside the manifest (2026.12.5 and older).
    for old in std::fs::read_dir(dir)?.flatten() {
        let name = old.file_name();
        let name = name.to_string_lossy();
        let ours =
            name.starts_with(CODE) || name == "i18n" || files.iter().any(|(file, _)| *file == name);
        if !ours || *name == *code {
            continue;
        }
        if old.file_type()?.is_dir() {
            std::fs::remove_dir_all(old.path())?;
        } else {
            std::fs::remove_file(old.path())?;
        }
    }
    Ok(())
}

fn write_changed(path: &Path, text: &str) -> io::Result<()> {
    if std::fs::read(path).is_ok_and(|now| now == text.as_bytes()) {
        return Ok(());
    }
    if let Some(folder) = path.parent() {
        std::fs::create_dir_all(folder)?;
    }
    std::fs::write(path, text)
}

fn enabled(list: &str, id: &str) -> bool {
    let plugins: Vec<serde_json::Value> = serde_json::from_str(list).unwrap_or_default();
    plugins
        .iter()
        .any(|p| p["id"] == id && p["enabled"] == true)
}

/// Asks the running Omarchy shell.
fn shell(call: &str) -> Result<String, String> {
    run("omarchy-shell", &["shell", call])
}

/// Runs one of Omarchy's commands: its output, or why it failed.
fn run(command: &str, args: &[&str]) -> Result<String, String> {
    let done = Command::new(command)
        .args(args)
        .stdin(Stdio::null())
        .output()
        .map_err(|e| format!("{command}: {e}"))?;
    if done.status.success() {
        return Ok(String::from_utf8_lossy(&done.stdout).into_owned());
    }
    let why = String::from_utf8_lossy(&done.stderr);
    Err(format!("{command} {}: {}", args.join(" "), why.trim()))
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The path of the code that the manifest names.
    fn entry(dir: &Path) -> String {
        let manifest = std::fs::read_to_string(dir.join("manifest.json")).unwrap();
        let manifest: serde_json::Value = serde_json::from_str(&manifest).unwrap();
        manifest["entryPoints"]["barWidget"]
            .as_str()
            .unwrap()
            .to_owned()
    }

    #[test]
    fn new_code_has_a_new_path_and_the_old_code_goes() {
        let dir = tempfile::tempdir().unwrap();
        let dir = dir.path().join(ID);
        // As 2026.12.5 left it, with a file of the person.
        std::fs::create_dir_all(dir.join("i18n")).unwrap();
        for name in ["manifest.json", "Panel.qml", "i18n/de.json", "notes.txt"] {
            std::fs::write(dir.join(name), "old").unwrap();
        }
        write_files(&dir).unwrap();
        let first = entry(&dir);
        let panel = std::fs::read_to_string(dir.join(&first)).unwrap();
        assert_eq!(panel, FILES[0].1);
        assert!(!dir.join("Panel.qml").exists() && !dir.join("i18n").exists());
        assert!(dir.join("notes.txt").exists());

        // Only a file that the entry uses changed: the shell must not take it from its cache.
        let mut next = FILES;
        next[1].1 = "new";
        write_version(&dir, &next).unwrap();
        let second = entry(&dir);
        assert_ne!(first, second);
        assert!(dir.join(&second).exists() && !dir.join(&first).exists());
    }

    #[test]
    fn the_same_version_writes_nothing() {
        let dir = tempfile::tempdir().unwrap();
        write_files(dir.path()).unwrap();
        let written = |name: &str| {
            let file = std::fs::metadata(dir.path().join(name)).unwrap();
            file.modified().unwrap()
        };
        let code = entry(dir.path());
        let before = (written("manifest.json"), written(&code));
        write_files(dir.path()).unwrap();
        assert_eq!((written("manifest.json"), written(&code)), before);
    }

    #[test]
    fn every_language_has_every_text_and_the_manifest_names_the_plugin() {
        let json = |name: &str| -> serde_json::Value {
            let text = FILES.iter().find(|(n, _)| *n == name).unwrap().1;
            serde_json::from_str(text).unwrap()
        };
        let manifest: serde_json::Value = serde_json::from_str(MANIFEST).unwrap();
        assert_eq!(manifest["id"], ID);
        let (en, de) = (json("i18n/en.json"), json("i18n/de.json"));
        let keys = |v: &serde_json::Value| -> Vec<String> {
            v.as_object().unwrap().keys().cloned().collect()
        };
        assert_eq!(keys(&en), keys(&de));
    }

    #[test]
    fn placed_is_what_the_shell_says() {
        assert!(enabled(r#"[{"id":"hyprpost.bar","enabled":true}]"#, ID));
        assert!(!enabled(r#"[{"id":"hyprpost.bar","enabled":false}]"#, ID));
        assert!(!enabled(r#"[{"id":"omarchy.clock","enabled":true}]"#, ID));
        assert!(!enabled(r#"[{"id":"hyperbox.bar","enabled":true}]"#, ID));
        assert!(!enabled("no JSON", ID));
    }
}
