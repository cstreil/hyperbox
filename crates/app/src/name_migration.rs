//! One-time move from the names of the original project to Hyprpost (docs/adr/fork-0004): the
//! profile folder, the keyring items, the old Omarchy widget, the old autostart entry and the old
//! launcher files. Called from `main` before the updater, the log, the profile lock, settings,
//! keyring or Qt read anything. Removable after the first release of Hyprpost.

use std::path::Path;

use hyperbox_core::profile;

/// The names of the release app before Hyprpost.
pub(crate) const OLD_APP_ID: &str = "email.hyperbox.Hyperbox";
pub(crate) const OLD_SLUG: &str = "hyperbox";
pub(crate) const OLD_SCHEMA: &str = "org.hyperbox.Account";
#[allow(dead_code)] // The Linux platform module uses it.
pub(crate) const OLD_WIDGET_ID: &str = "hyperbox.bar";
/// Written into the old folder under its lock before the move and removed after the verified
/// copy of the secrets. Only a folder with this marker was moved by Hyprpost; without it the old
/// keyring items and the old autostart entry are never read or touched.
const MARKER: &str = "migrate-secrets";
/// Files of a run of the old app in the moved folder: the first start opens or replaces them.
const RUNTIME: [&str; 4] = ["launcher.sock", "agents.sock", "bar.sock", "launcher.lock"];

/// What [`start`] asks the app to do.
pub enum Outcome {
    Continue,
    /// Say `message` to the person and end without starting on an empty folder.
    Stop(String),
}

/// Copies the old keyring items to this profile's items.
pub trait LegacySecrets {
    /// `Ok(true)` when the old name had secrets, `Ok(false)` when it had none; `Err` (for
    /// example a refused Keychain prompt) leaves both stores as they were.
    fn copy(&self) -> Result<bool, String>;
}

struct SystemSecrets;

impl LegacySecrets for SystemSecrets {
    fn copy(&self) -> Result<bool, String> {
        hyperbox_auth::copy_legacy_secrets(OLD_APP_ID, OLD_SCHEMA, OLD_SLUG)
    }
}

/// The old app ID of this build's profile: the release app, or a dev profile with its own name.
#[allow(dead_code)] // The Linux platform module uses it.
pub(crate) fn old_app_id() -> String {
    if profile::RELEASE {
        OLD_APP_ID.to_owned()
    } else {
        format!("{OLD_APP_ID}.{}", profile::NAME)
    }
}

/// Called in `main`: moves the old profile folder when it is this fork's, copies its old secrets
/// only for a folder that this app moved, then migrates what the old name wrote on the system.
/// A message shown to the person ends the start.
pub fn start() -> Outcome {
    if !profile::RELEASE || std::env::var_os("HYPERBOX_HOME").is_some_and(|v| !v.is_empty()) {
        return Outcome::Continue;
    }
    let Some(home) = std::env::home_dir().filter(|h| h.is_absolute()) else {
        return Outcome::Continue;
    };
    let old = home.join(format!(".{OLD_SLUG}"));
    let new = home.join(format!(".{}", profile::SLUG));
    let (outcome, names) = migrate(&old, &new, &SystemSecrets);
    if matches!(outcome, Outcome::Continue) && names {
        crate::platform::current().migrate_names();
    }
    outcome
}

/// The migration without the platform hooks, for tests with temporary folders and fake stores.
/// Returns whether the old name's system files may be migrated: only when Hyprpost moved the old
/// folder in this start or the marker of that move is still waiting for its secrets.
fn migrate(old: &Path, new: &Path, secrets: &dyn LegacySecrets) -> (Outcome, bool) {
    if is_real_dir(old) && !new.exists() {
        if !is_fork_profile(old) {
            // The original Hyperbox has the same folder and app ID: leave everything untouched
            // and start with a fresh Hyprpost folder.
            return (Outcome::Continue, false);
        }
        match move_old_folder(old, new) {
            Move::Moved => {}
            Move::AlreadyDone => {}
            Move::NotOurs => return (Outcome::Continue, false),
            Move::Running => {
                let message = "Hyperbox is still running with the old profile folder. Quit \
                    Hyperbox, then start Hyprpost again. Nothing was changed."
                    .to_owned();
                return (Outcome::Stop(message), false);
            }
            Move::Failed(error) => {
                let message = format!(
                    "Hyprpost could not move {} to {}: {error}. Nothing was changed. Fix the \
                     folder and start Hyprpost again.",
                    old.display(),
                    new.display()
                );
                return (Outcome::Stop(message), false);
            }
        }
    }
    let marker = new.join(MARKER);
    let names = marker.exists();
    if names {
        match secrets.copy() {
            Ok(_) => {
                if let Err(e) = std::fs::remove_file(&marker) {
                    eprintln!(
                        "hyprpost: the old secret marker stays; the next start tries again: {e}"
                    );
                }
            }
            Err(e) => {
                eprintln!("hyprpost: the old secrets stay; the next start tries again: {e}");
            }
        }
    }
    (Outcome::Continue, names)
}

enum Move {
    Moved,
    AlreadyDone,
    NotOurs,
    Running,
    Failed(String),
}

#[cfg(unix)]
fn move_old_folder(old: &Path, new: &Path) -> Move {
    let lock = match crate::instance::try_lock_folder(old) {
        Ok(Some(lock)) => lock,
        Ok(None) => {
            if old.exists() && !new.exists() {
                return Move::Running;
            }
            return Move::AlreadyDone;
        }
        Err(e) => return Move::Failed(e.to_string()),
    };
    if !is_real_dir(old) {
        drop(lock);
        return Move::AlreadyDone;
    }
    if !is_fork_profile(old) {
        drop(lock);
        return Move::NotOurs;
    }
    if new.exists() {
        drop(lock);
        return Move::AlreadyDone;
    }
    // The marker goes into the old folder while its lock is held, before the rename: a stop
    // between the move and the copy leaves it in the new folder for the next start.
    if let Err(e) = write_file(old, MARKER) {
        drop(lock);
        return Move::Failed(e.to_string());
    }
    match std::fs::rename(old, new) {
        Ok(()) => {
            clean_runtime(new);
            drop(lock);
            Move::Moved
        }
        // Another start made the new folder between the check and the rename: keep both.
        Err(_) if new.exists() => {
            let _ = std::fs::remove_file(old.join(MARKER));
            drop(lock);
            Move::AlreadyDone
        }
        Err(e) => {
            let _ = std::fs::remove_file(old.join(MARKER));
            drop(lock);
            Move::Failed(e.to_string())
        }
    }
}

#[cfg(not(unix))]
fn move_old_folder(_old: &Path, _new: &Path) -> Move {
    Move::AlreadyDone
}

/// Removes the sockets and lock file an old run left in the folder, while our migration lock is
/// still held: the first start binds its own.
#[cfg(unix)]
fn clean_runtime(folder: &Path) {
    use std::os::unix::fs::FileTypeExt;

    for name in RUNTIME {
        let path = folder.join(name);
        let Ok(meta) = std::fs::symlink_metadata(&path) else {
            continue;
        };
        let removable = meta.file_type().is_socket() || name == "launcher.lock";
        if removable {
            let _ = std::fs::remove_file(&path);
        }
    }
}

#[cfg(not(unix))]
fn clean_runtime(_folder: &Path) {}

fn write_file(folder: &Path, name: &str) -> std::io::Result<()> {
    hyperbox_core::private_fs::dir_builder()
        .recursive(true)
        .create(folder)?;
    let _ = hyperbox_core::private_fs::file_options()
        .write(true)
        .create(true)
        .truncate(true)
        .open(folder.join(name))?;
    Ok(())
}

/// Whether `folder` is a real folder (not a symlink) of this fork's app. The original Hyperbox
/// uses the same `~/.hyperbox` path and app ID, so only settings that exist in this fork prove
/// ownership: `appearance/afterRemoval` or `appearance/language`, or a calendar version (2026 or
/// later) or a local fork build (`0.0.0-<hash>`) as `updates/lastRunVersion`. An original
/// `0.1.x` folder or one with no clear proof is never touched.
fn is_fork_profile(folder: &Path) -> bool {
    let Ok(text) = std::fs::read_to_string(folder.join("settings.conf")) else {
        return false;
    };
    // The version that ran last decides: a person can have gone back to the original, which keeps
    // the settings of the fork.
    if let Some(version) = ini_value(&text, "updates", "lastRunVersion") {
        return is_fork_version(&version);
    }
    ini_value(&text, "appearance", "afterRemoval").is_some()
        || ini_value(&text, "appearance", "language").is_some()
}

fn is_real_dir(path: &Path) -> bool {
    std::fs::symlink_metadata(path).is_ok_and(|meta| meta.is_dir())
}

fn ini_value(text: &str, section: &str, key: &str) -> Option<String> {
    let mut current = "";
    for raw in text.lines() {
        let line = raw.trim();
        if line.is_empty() || line.starts_with(';') || line.starts_with('#') {
            continue;
        }
        if let Some(name) = line.strip_prefix('[').and_then(|l| l.strip_suffix(']')) {
            current = name.trim();
            continue;
        }
        let Some((name, value)) = line.split_once('=') else {
            continue;
        };
        if current.eq_ignore_ascii_case(section) && name.trim().eq_ignore_ascii_case(key) {
            return Some(unquote(value.trim()).to_owned());
        }
    }
    None
}

fn unquote(value: &str) -> &str {
    value
        .strip_prefix('"')
        .and_then(|v| v.strip_suffix('"'))
        .unwrap_or(value)
}

/// A calendar version `YYYY.M.N` (year 2026 or later, with an optional `-nightly.N` suffix), or
/// a local build of the fork `0.0.0-<hash>`. The original's `0.1.x` and the plain `0.0.0-dev`
/// placeholder do not prove this fork.
fn is_fork_version(version: &str) -> bool {
    let version = unquote(version.trim());
    if let Some(hash) = version.strip_prefix("0.0.0-") {
        return !hash.is_empty()
            && hash != "dev"
            && hash.chars().all(|c| c.is_ascii_alphanumeric());
    }
    let base = match version.split_once("-nightly.") {
        Some((base, number))
            if !number.is_empty() && number.chars().all(|c| c.is_ascii_digit()) =>
        {
            base
        }
        Some(_) => return false,
        None => version,
    };
    let mut parts = base.split('.');
    let (Some(year), Some(month), Some(patch), None) =
        (parts.next(), parts.next(), parts.next(), parts.next())
    else {
        return false;
    };
    let digits = |part: &str| !part.is_empty() && part.chars().all(|c| c.is_ascii_digit());
    if year.len() != 4 || !digits(year) || !digits(month) || !digits(patch) {
        return false;
    }
    let Ok(year) = year.parse::<u32>() else {
        return false;
    };
    let Ok(month) = month.parse::<u32>() else {
        return false;
    };
    year >= 2026 && (1..=12).contains(&month) && patch.parse::<u32>().is_ok()
}

/// Removes a launcher file of the old app ID when it belongs to this running program (`path`,
/// an update in place) or names only paths that no longer exist (an old install that was moved
/// away). An entry that names another existing installation, such as the original Hyperbox, is
/// left untouched. Returns whether it removed anything.
#[allow(dead_code)] // The Linux platform module uses it.
pub(crate) fn remove_old_launcher_files(old_app_id: &str, data_home: &Path, path: &str) -> bool {
    let entry = data_home.join(format!("applications/{old_app_id}.desktop"));
    let service = data_home.join(format!("dbus-1/services/{old_app_id}.service"));
    let mut owned = false;
    if let Ok(text) = std::fs::read_to_string(&entry) {
        if owned_or_dead(&text, path) {
            let _ = std::fs::remove_file(&entry);
            owned = true;
        }
    }
    if let Ok(text) = std::fs::read_to_string(&service) {
        if owned_or_dead(&text, path) {
            let _ = std::fs::remove_file(&service);
            owned = true;
        }
    }
    if !owned {
        return false;
    }
    let icons = data_home.join("icons/hicolor");
    let mut dirs = vec![icons];
    while let Some(dir) = dirs.pop() {
        let Ok(entries) = std::fs::read_dir(&dir) else {
            continue;
        };
        for entry in entries.flatten() {
            let path = entry.path();
            if entry.file_type().is_ok_and(|t| t.is_dir()) {
                dirs.push(path);
                continue;
            }
            let Some(name) = entry.file_name().to_str().map(str::to_owned) else {
                continue;
            };
            if name.starts_with(&format!("{old_app_id}."))
                || name.starts_with(&format!("{old_app_id}-"))
            {
                let _ = std::fs::remove_file(path);
            }
        }
    }
    true
}

/// Whether a desktop entry or D-Bus service names `current`, or names only absolute program
/// paths that do not exist any more. Files without a usable absolute path stay.
fn owned_or_dead(text: &str, current: &str) -> bool {
    let paths = program_paths(text);
    if paths.iter().any(|p| p == current) {
        return true;
    }
    let absolute: Vec<&String> = paths
        .iter()
        .filter(|p| Path::new(p.as_str()).is_absolute())
        .collect();
    !absolute.is_empty() && absolute.iter().all(|p| !Path::new(p.as_str()).exists())
}

fn program_paths(text: &str) -> Vec<String> {
    let mut paths = Vec::new();
    for line in text.lines() {
        if let Some(path) = line.strip_prefix("TryExec=") {
            let path = path.trim();
            if !path.is_empty() {
                paths.push(path.to_owned());
            }
        } else if let Some(rest) = line.strip_prefix("Exec=")
            && let Some(path) = exec_program(rest)
        {
            paths.push(path);
        }
    }
    paths
}

fn exec_program(rest: &str) -> Option<String> {
    let rest = rest.trim_start();
    if let Some(inner) = rest.strip_prefix('"') {
        let mut path = String::new();
        let mut chars = inner.chars();
        while let Some(c) = chars.next() {
            match c {
                '\\' => path.push(chars.next()?),
                '"' => return (!path.is_empty()).then_some(path),
                _ => path.push(c),
            }
        }
        None
    } else {
        rest.split_whitespace()
            .next()
            .filter(|p| !p.is_empty())
            .map(str::to_owned)
    }
}

#[cfg(all(test, unix))]
mod tests {
    use super::*;
    use std::cell::RefCell;
    use std::fs;
    use std::path::PathBuf;

    struct FakeSecrets {
        calls: RefCell<Vec<String>>,
        results: RefCell<Vec<Result<bool, String>>>,
    }

    impl FakeSecrets {
        fn new(results: impl IntoIterator<Item = Result<bool, String>>) -> Self {
            Self {
                calls: RefCell::new(Vec::new()),
                results: RefCell::new(results.into_iter().collect()),
            }
        }

        fn calls(&self) -> usize {
            self.calls.borrow().len()
        }
    }

    impl LegacySecrets for FakeSecrets {
        fn copy(&self) -> Result<bool, String> {
            self.calls.borrow_mut().push("copy".into());
            if self.results.borrow().is_empty() {
                Ok(false)
            } else {
                self.results.borrow_mut().remove(0)
            }
        }
    }

    fn dirs() -> (tempfile::TempDir, PathBuf, PathBuf) {
        let dir = tempfile::tempdir().unwrap();
        let old = dir.path().join(".hyperbox");
        let new = dir.path().join(".hyprpost");
        (dir, old, new)
    }

    fn fork_folder(old: &Path) {
        fs::create_dir_all(old).unwrap();
        fs::write(
            old.join("settings.conf"),
            "[appearance]\nafterRemoval=next\n",
        )
        .unwrap();
    }

    fn original_folder(old: &Path) {
        fs::create_dir_all(old).unwrap();
        fs::write(
            old.join("settings.conf"),
            "[updates]\nlastRunVersion=0.1.96\n",
        )
        .unwrap();
        fs::write(old.join("mail.sqlite"), b"original mail").unwrap();
    }

    #[test]
    fn no_old_folder_leaves_the_new_folder_and_never_asks_for_secrets() {
        let (_dir, old, new) = dirs();
        let secrets = FakeSecrets::new([]);
        let (outcome, names) = migrate(&old, &new, &secrets);
        assert!(matches!(outcome, Outcome::Continue));
        assert!(!old.exists());
        assert!(!new.exists());
        assert!(!names);
        assert_eq!(secrets.calls(), 0);
    }

    #[test]
    fn the_originals_folder_is_never_touched_or_asked_for_secrets() {
        let (_dir, old, new) = dirs();
        original_folder(&old);
        let before_settings = fs::read(old.join("settings.conf")).unwrap();
        let before_mail = fs::read(old.join("mail.sqlite")).unwrap();
        let secrets = FakeSecrets::new([]);
        let (outcome, names) = migrate(&old, &new, &secrets);
        assert!(matches!(outcome, Outcome::Continue));
        assert!(!new.exists());
        assert!(!names);
        assert_eq!(secrets.calls(), 0);
        assert_eq!(
            fs::read(old.join("settings.conf")).unwrap(),
            before_settings
        );
        assert_eq!(fs::read(old.join("mail.sqlite")).unwrap(), before_mail);
        assert!(!old.join(MARKER).exists());
    }

    #[test]
    fn an_original_folder_is_left_alone_even_when_it_looks_unclear_or_dev() {
        for settings in [
            None,
            Some("[updates]\nlastRunVersion=0.0.0-dev\n"),
            Some("[appearance]\ntheme=desktop\n"),
            Some("[unknown]\nfoo=bar\n"),
            // The fork ran here once, and the original took the folder back.
            Some(
                "[appearance]\nafterRemoval=next\nlanguage=de\n[updates]\nlastRunVersion=0.1.96\n",
            ),
        ] {
            let (_dir, old, new) = dirs();
            fs::create_dir_all(&old).unwrap();
            if let Some(settings) = settings {
                fs::write(old.join("settings.conf"), settings).unwrap();
            }
            fs::write(old.join("mail.sqlite"), b"original").unwrap();
            let secrets = FakeSecrets::new([]);
            let (outcome, names) = migrate(&old, &new, &secrets);
            assert!(matches!(outcome, Outcome::Continue));
            assert!(!new.exists());
            assert!(!names);
            assert_eq!(secrets.calls(), 0);
            assert!(!old.join(MARKER).exists());
            assert_eq!(fs::read(old.join("mail.sqlite")).unwrap(), b"original");
        }
    }

    #[test]
    fn a_fork_folder_is_moved_by_its_settings_and_gets_its_secrets_once() {
        for settings in [
            "[appearance]\nafterRemoval=next\n",
            "[appearance]\nlanguage=de\n",
            "[updates]\nlastRunVersion=2027.1.0\n",
            "[updates]\nlastRunVersion=2026.12.0-nightly.2\n",
            "[updates]\nlastRunVersion=0.0.0-abc1234\n",
        ] {
            let (_dir, old, new) = dirs();
            fs::create_dir_all(&old).unwrap();
            fs::write(old.join("settings.conf"), settings).unwrap();
            fs::write(old.join("mail.sqlite"), b"fork mail").unwrap();
            let secrets = FakeSecrets::new([Ok(true)]);
            let (outcome, names) = migrate(&old, &new, &secrets);
            assert!(matches!(outcome, Outcome::Continue));
            assert!(!old.exists());
            assert_eq!(fs::read(new.join("mail.sqlite")).unwrap(), b"fork mail");
            assert!(names);
            assert_eq!(secrets.calls(), 1);
            assert!(!new.join(MARKER).exists(), "{settings:?}");

            let again = FakeSecrets::new([Ok(true)]);
            let (outcome, names) = migrate(&old, &new, &again);
            assert!(matches!(outcome, Outcome::Continue));
            assert!(!names);
            assert_eq!(again.calls(), 0);
        }
    }

    #[test]
    fn both_folders_stay_and_no_secrets_are_read_without_a_move() {
        let (_dir, old, new) = dirs();
        fork_folder(&old);
        fs::write(old.join("mail.sqlite"), b"old mail").unwrap();
        fs::create_dir_all(&new).unwrap();
        fs::write(new.join("mail.sqlite"), b"new mail").unwrap();
        let secrets = FakeSecrets::new([Ok(true)]);
        let (outcome, names) = migrate(&old, &new, &secrets);
        assert!(matches!(outcome, Outcome::Continue));
        assert_eq!(fs::read(old.join("mail.sqlite")).unwrap(), b"old mail");
        assert_eq!(fs::read(new.join("mail.sqlite")).unwrap(), b"new mail");
        assert!(!new.join(MARKER).exists());
        assert!(!names);
        assert_eq!(secrets.calls(), 0);
    }

    #[test]
    fn an_old_app_that_holds_the_lock_stops_the_start_and_changes_nothing() {
        let (_dir, old, new) = dirs();
        fork_folder(&old);
        fs::write(old.join("mail.sqlite"), b"old mail").unwrap();
        let lock = crate::instance::try_lock_folder(&old)
            .unwrap()
            .expect("the test holds the old folder");
        let secrets = FakeSecrets::new([Ok(true)]);
        let (outcome, names) = migrate(&old, &new, &secrets);
        match outcome {
            Outcome::Stop(message) => assert!(message.contains("still running"), "{message}"),
            Outcome::Continue => panic!("an old app still owns the folder"),
        }
        assert!(!names);
        assert!(!new.exists());
        assert_eq!(fs::read(old.join("mail.sqlite")).unwrap(), b"old mail");
        assert!(!old.join(MARKER).exists());
        assert_eq!(secrets.calls(), 0);
        drop(lock);
    }

    #[test]
    fn a_stop_between_the_folder_and_the_secrets_copies_them_at_the_next_start() {
        let (_dir, old, new) = dirs();
        fork_folder(&old);
        fs::write(old.join("mail.sqlite"), b"old mail").unwrap();
        let moved = move_old_folder(&old, &new);
        assert!(matches!(moved, Move::Moved));
        assert!(!old.exists());
        assert!(new.join(MARKER).exists());

        let secrets = FakeSecrets::new([Ok(true)]);
        let (outcome, names) = migrate(&old, &new, &secrets);
        assert!(matches!(outcome, Outcome::Continue));
        assert_eq!(fs::read(new.join("mail.sqlite")).unwrap(), b"old mail");
        assert_eq!(secrets.calls(), 1);
        assert!(names);
        assert!(!new.join(MARKER).exists());

        let again = FakeSecrets::new([Ok(true)]);
        let (outcome, names) = migrate(&old, &new, &again);
        assert!(matches!(outcome, Outcome::Continue));
        assert!(!names);
        assert_eq!(again.calls(), 0);
    }

    #[test]
    fn refused_secrets_leave_the_marker_and_retry_at_the_next_start() {
        let (_dir, old, new) = dirs();
        fork_folder(&old);
        fs::write(old.join("mail.sqlite"), b"old mail").unwrap();
        let refused = FakeSecrets::new([Err("the user refused".into())]);
        let (outcome, names) = migrate(&old, &new, &refused);
        assert!(matches!(outcome, Outcome::Continue));
        assert!(new.exists());
        assert_eq!(fs::read(new.join("mail.sqlite")).unwrap(), b"old mail");
        assert!(new.join(MARKER).exists());
        assert!(names);
        assert_eq!(refused.calls(), 1);

        let allowed = FakeSecrets::new([Ok(true)]);
        let (outcome, names) = migrate(&old, &new, &allowed);
        assert!(matches!(outcome, Outcome::Continue));
        assert_eq!(allowed.calls(), 1);
        assert!(names);
        assert!(!new.join(MARKER).exists());
        assert_eq!(fs::read(new.join("mail.sqlite")).unwrap(), b"old mail");
    }

    #[test]
    fn the_first_start_does_not_open_stale_sockets_or_locks_in_the_moved_folder() {
        let (_dir, old, new) = dirs();
        fork_folder(&old);
        let socket = old.join("launcher.sock");
        let _bound = std::os::unix::net::UnixDatagram::bind(&socket).unwrap();
        fs::write(old.join("agents.sock"), b"not a socket").unwrap();
        fs::write(old.join("launcher.lock"), b"").unwrap();
        let secrets = FakeSecrets::new([Ok(false)]);
        let (outcome, _) = migrate(&old, &new, &secrets);
        assert!(matches!(outcome, Outcome::Continue));
        assert!(!new.join("launcher.sock").exists());
        assert!(
            new.join("agents.sock").exists(),
            "a regular file is not removed"
        );
        assert!(!new.join("launcher.lock").exists());
    }

    #[test]
    fn a_failed_move_keeps_the_old_folder_and_leaves_no_marker() {
        let (_dir, old, new) = dirs();
        fork_folder(&old);
        let parent = new.parent().unwrap().join("blocked");
        fs::create_dir_all(&parent).unwrap();
        let new = parent.join("file");
        fs::write(&new, b"not a folder").unwrap();
        // The new path exists, so there is no move to do: both stay.
        let secrets = FakeSecrets::new([Ok(false)]);
        let (outcome, names) = migrate(&old, &new, &secrets);
        assert!(matches!(outcome, Outcome::Continue));
        assert!(old.exists());
        assert!(!names);
        assert!(!old.join(MARKER).exists());
        assert_eq!(secrets.calls(), 0);
    }

    fn launcher_setup(dir: &Path) -> (PathBuf, PathBuf, PathBuf) {
        fs::create_dir_all(dir.join("applications")).unwrap();
        fs::create_dir_all(dir.join("dbus-1/services")).unwrap();
        let entry = dir.join(format!("applications/{OLD_APP_ID}.desktop"));
        let service = dir.join(format!("dbus-1/services/{OLD_APP_ID}.service"));
        let icon_dir = dir.join("icons/hicolor/256x256/apps");
        fs::create_dir_all(&icon_dir).unwrap();
        let icon = icon_dir.join(format!("{OLD_APP_ID}.png"));
        fs::write(&icon, b"icon").unwrap();
        (entry, service, icon)
    }

    #[test]
    fn an_old_entry_for_a_dead_path_is_removed_with_its_icons() {
        let dir = tempfile::tempdir().unwrap();
        let (entry, service, icon) = launcher_setup(dir.path());
        fs::write(&entry, "[Desktop Entry]\nTryExec=/gone/App.AppImage\n").unwrap();
        fs::write(
            &service,
            "[D-BUS Service]\nExec=\"/gone/App.AppImage\" --background\n",
        )
        .unwrap();
        assert!(remove_old_launcher_files(
            OLD_APP_ID,
            dir.path(),
            "/new/App.AppImage"
        ));
        assert!(!entry.exists());
        assert!(!service.exists());
        assert!(!icon.exists());
    }

    #[test]
    fn an_old_entry_naming_this_running_program_is_removed_in_place() {
        let dir = tempfile::tempdir().unwrap();
        let (entry, service, icon) = launcher_setup(dir.path());
        let current = dir.path().join("Hyprpost.AppImage");
        fs::write(&current, b"app").unwrap();
        let current_text = current.display().to_string();
        fs::write(&entry, format!("[Desktop Entry]\nTryExec={current_text}\n")).unwrap();
        fs::write(
            &service,
            format!("[D-BUS Service]\nExec=\"{current_text}\" --background\n"),
        )
        .unwrap();
        assert!(remove_old_launcher_files(
            OLD_APP_ID,
            dir.path(),
            &current_text
        ));
        assert!(!entry.exists());
        assert!(!service.exists());
        assert!(!icon.exists());
    }

    #[test]
    fn an_old_entry_of_a_living_original_install_is_left_byte_for_byte() {
        let dir = tempfile::tempdir().unwrap();
        let (entry, service, icon) = launcher_setup(dir.path());
        let original = dir.path().join("Hyperbox.AppImage");
        fs::write(&original, b"original app").unwrap();
        let original_text = original.display().to_string();
        let entry_text = format!(
            "[Desktop Entry]\nName=Hyperbox\nTryExec={original_text}\nX-Hyperbox-AppImage=true\n"
        );
        let service_text =
            format!("[D-BUS Service]\nName={OLD_APP_ID}\nExec=\"{original_text}\" --background\n");
        fs::write(&entry, &entry_text).unwrap();
        fs::write(&service, &service_text).unwrap();
        assert!(!remove_old_launcher_files(
            OLD_APP_ID,
            dir.path(),
            "/other/Hyprpost.AppImage"
        ));
        assert_eq!(fs::read_to_string(&entry).unwrap(), entry_text);
        assert_eq!(fs::read_to_string(&service).unwrap(), service_text);
        assert_eq!(fs::read(&icon).unwrap(), b"icon");
    }

    #[test]
    fn an_old_file_without_a_program_path_stays() {
        let dir = tempfile::tempdir().unwrap();
        let (entry, _service, icon) = launcher_setup(dir.path());
        let text = "[Desktop Entry]\nName=Hyperbox\nX-Hyperbox-AppImage=true\n";
        fs::write(&entry, text).unwrap();
        assert!(!remove_old_launcher_files(
            OLD_APP_ID,
            dir.path(),
            "/other/Hyprpost.AppImage"
        ));
        assert_eq!(fs::read_to_string(&entry).unwrap(), text);
        assert!(icon.exists());
    }

    #[test]
    fn the_fork_version_proof_accepts_calendar_and_hash_builds_only() {
        for version in [
            "2026.12.0",
            "2027.1.0",
            "2026.12.1-nightly.3",
            "0.0.0-abc1234",
        ] {
            assert!(is_fork_version(version), "{version}");
        }
        for version in [
            "0.1.96",
            "0.1.0-nightly.1",
            "0.0.0-dev",
            "2026",
            "2026.13.0",
            "x.y.z",
        ] {
            assert!(!is_fork_version(version), "{version}");
        }
    }
}
