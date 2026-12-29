//! Omarchy, an Arch Linux with Hyprland whose theme colors every app (docs/adr/fork-0002). It keeps
//! the theme in use in `~/.local/state/omarchy/current`: `theme/colors.toml` (the palette and
//! `mode`), `theme.name`, and `theme.generation`, which each theme change writes anew.

use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::sync::{LazyLock, Mutex, PoisonError};

use hyperbox_tokens::color::{Oklch, parse_hex};
use hyperbox_tokens::exact::Published;
use hyperbox_tokens::system::Scheme;

use crate::DesktopTheme;

/// The largest `colors.toml` that is read; Omarchy's own are about 1 KiB.
const MAX_BYTES: u64 = 64 * 1024;

/// The theme in use.
#[derive(Debug, Clone, PartialEq)]
pub struct Theme {
    pub scheme: Scheme,
    pub accent: [f64; 3],
    pub background: [f64; 3],
    /// The name as Omarchy shows it ("Tokyo Night"), and the palette.
    pub theme: DesktopTheme,
}

/// Whether Hyperbox runs in an Omarchy session. One answer for the run.
pub fn running() -> bool {
    static RUNNING: LazyLock<bool> = LazyLock::new(|| {
        let var = |name| std::env::var(name).unwrap_or_default();
        is_omarchy(&var("OMARCHY_PATH"), &var("XDG_CURRENT_DESKTOP"))
    });
    *RUNNING
}

/// Omarchy sets `OMARCHY_PATH` for the whole session. The desktop's name keeps out another
/// desktop that got the variable, and the variable a Hyprland without Omarchy.
fn is_omarchy(path: &str, desktop: &str) -> bool {
    !path.is_empty()
        && desktop
            .split(':')
            .any(|name| name.eq_ignore_ascii_case("hyprland"))
}

/// The folder of the theme in use. `$HYPERBOX_OMARCHY_STATE` names another one, for tests.
fn state_dir() -> Option<PathBuf> {
    std::env::var_os("HYPERBOX_OMARCHY_STATE")
        .filter(|d| !d.is_empty())
        .map(PathBuf::from)
        .or_else(|| {
            std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/state/omarchy/current"))
        })
}

/// The files that tell of a theme change.
pub fn files() -> Vec<PathBuf> {
    let Some(dir) = state_dir().filter(|_| running()) else {
        return Vec::new();
    };
    ["theme/colors.toml", "theme.name", "theme.generation"]
        .map(|f| dir.join(f))
        .to_vec()
}

/// The theme in use, in an Omarchy session. Omarchy takes the old theme's folder away before it
/// puts the new one in its place: while there is no theme to read, it is the last one read.
pub fn read() -> Option<Theme> {
    static LAST: Mutex<Option<Theme>> = Mutex::new(None);
    let dir = state_dir().filter(|_| running())?;
    let mut last = LAST.lock().unwrap_or_else(PoisonError::into_inner);
    if let Some(theme) = read_from(&dir) {
        *last = Some(theme);
    }
    last.clone()
}

fn read_from(dir: &Path) -> Option<Theme> {
    let file = dir.join("theme/colors.toml");
    if std::fs::metadata(&file).ok()?.len() > MAX_BYTES {
        return None;
    }
    let text = std::fs::read_to_string(&file).ok()?;
    let name = std::fs::read_to_string(dir.join("theme.name")).unwrap_or_default();
    parse(&text, &name, dir.join("theme/light.mode").exists())
}

/// The theme of a `colors.toml`, with the names and the fallbacks that `omarchy-theme-color`
/// reads. `None` without a ground and a text color.
fn parse(text: &str, name: &str, light_marker: bool) -> Option<Theme> {
    let values = values(text);
    let color = |names: &[&str]| {
        names
            .iter()
            .find_map(|n| values.get(n).and_then(|v| parse_hex(v)))
    };
    let background = color(&["background", "bg", "color0"])?;
    let foreground = color(&["foreground", "fg", "color7"])?;
    let blue = color(&["blue", "color4"]);
    let accent = color(&["accent"]).or(blue).unwrap_or(foreground);
    let scheme = match values.get("mode").or_else(|| values.get("theme_type")) {
        Some(&"light") => Scheme::Light,
        Some(_) => Scheme::Dark,
        None if light_marker || background.iter().sum::<f64>() > 1.5 => Scheme::Light,
        None => Scheme::Dark,
    };
    let oklch = Oklch::from_srgb;
    Some(Theme {
        scheme,
        accent,
        background,
        theme: DesktopTheme {
            name: shown_name(name),
            colors: Published {
                background: oklch(background),
                foreground: oklch(foreground),
                accent: oklch(accent),
                red: color(&["red", "color1"]).map(oklch),
                yellow: color(&["yellow", "color3"]).map(oklch),
                green: color(&["green", "color2"]).map(oklch),
                blue: blue.map(oklch),
                magenta: color(&["magenta", "purple", "color5"]).map(oklch),
            },
        },
    })
}

/// The `key = "value"` lines. A palette is flat, so this needs no TOML parser; a value ends at its
/// closing quote, and a comment can follow it.
fn values(text: &str) -> HashMap<&str, &str> {
    text.lines()
        .filter_map(|line| {
            let (key, value) = line.split_once('=')?;
            let key = key.trim().trim_matches(['"', '\'']);
            if key.is_empty() || key.starts_with('#') {
                return None;
            }
            let value = value.trim();
            let value = match value.chars().next() {
                Some(quote @ ('"' | '\'')) => value[1..].split(quote).next()?,
                _ => value,
            };
            (!value.is_empty()).then_some((key, value))
        })
        .collect()
}

/// "tokyo-night" as "Tokyo Night", as `omarchy theme list` writes it.
fn shown_name(name: &str) -> String {
    let line: String = name
        .lines()
        .next()
        .unwrap_or_default()
        .chars()
        .filter(|c| !c.is_control())
        .take(60)
        .collect();
    line.split('-')
        .filter(|word| !word.is_empty())
        .map(|word| {
            let mut chars = word.chars();
            chars
                .next()
                .map(|first| first.to_uppercase().chain(chars).collect::<String>())
                .unwrap_or_default()
        })
        .collect::<Vec<_>>()
        .join(" ")
}

#[cfg(test)]
mod tests {
    use super::*;

    const CUPERTINO: &str = r##"
# Cupertino
mode = "dark"
accent = "#0a84ff"
muted = "#636366"            # systemGray2
background = "#1e1e1e"       # windowBackgroundColor
foreground = "#e5e5ea"
red = "#ff453a"
hyprland_active_border = "rgba(8e8e9399)"
"##;

    #[test]
    fn omarchy_needs_its_variable_and_hyprland() {
        assert!(is_omarchy("/usr/share/omarchy", "Hyprland"));
        assert!(is_omarchy("/usr/share/omarchy", "omarchy:Hyprland"));
        assert!(!is_omarchy("", "Hyprland"));
        assert!(!is_omarchy("/usr/share/omarchy", "KDE"));
        assert!(!is_omarchy("/usr/share/omarchy", ""));
    }

    #[test]
    fn reads_a_palette_with_comments() {
        let t = parse(CUPERTINO, "cupertino\n", false).unwrap();
        assert_eq!(
            (t.theme.name.as_str(), t.scheme),
            ("Cupertino", Scheme::Dark)
        );
        assert_eq!(Some(t.accent), parse_hex("#0a84ff"));
        assert_eq!(Some(t.background), parse_hex("#1e1e1e"));
        assert!(t.theme.colors.red.is_some() && t.theme.colors.green.is_none());
    }

    #[test]
    fn reads_the_old_names_and_finds_the_mode() {
        let old = "color0 = '#fafafa'\ncolor7 = '#212121'\ncolor4 = '#3264eb'\n";
        let t = parse(old, "", false).unwrap();
        assert_eq!(t.scheme, Scheme::Light, "from the ground");
        assert_eq!(Some(t.accent), parse_hex("#3264eb"), "the blue");
        let dark = "bg = \"#101010\"\nfg = \"#eeeeee\"\n";
        assert_eq!(parse(dark, "", false).unwrap().scheme, Scheme::Dark);
        assert_eq!(parse(dark, "", true).unwrap().scheme, Scheme::Light);
    }

    #[test]
    fn text_that_is_no_palette_gives_nothing() {
        for text in [
            "",
            "=",
            "background",
            "background = \"",
            "background = \"#12\"\nforeground = \"#zzzzzz\"",
            "background = \"#ééé\"\nforeground = \"#ffffff\"",
            "background = \"#101010\"",
            "\0\u{feff}[x]\n'=\"",
        ] {
            assert_eq!(parse(text, "x", false), None, "{text:?}");
        }
    }

    #[test]
    fn names_as_omarchy_shows_them() {
        assert_eq!(shown_name("tokyo-night\n"), "Tokyo Night");
        assert_eq!(shown_name("omarchy-95"), "Omarchy 95");
        assert_eq!(shown_name("--\u{7}"), "");
    }

    #[test]
    fn a_theme_that_is_gone_or_broken_reads_as_none() {
        let dir = std::env::temp_dir().join(format!("hb-omarchy-{}", std::process::id()));
        std::fs::create_dir_all(dir.join("theme")).unwrap();
        assert_eq!(read_from(&dir), None, "no palette");
        let file = dir.join("theme/colors.toml");
        std::fs::write(&file, CUPERTINO).unwrap();
        std::fs::write(dir.join("theme.name"), "cupertino\n").unwrap();
        assert_eq!(read_from(&dir).unwrap().theme.name, "Cupertino");
        std::fs::write(&file, [0xff, 0xfe, 0x00]).unwrap();
        assert_eq!(read_from(&dir), None, "not text");
        std::fs::write(&file, "#".repeat(MAX_BYTES as usize + 1)).unwrap();
        assert_eq!(read_from(&dir), None, "too large");
        std::fs::remove_dir_all(&dir).unwrap();
    }
}
