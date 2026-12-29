//! The palette of a desktop that publishes a whole color scheme (Omarchy's `colors.toml`,
//! docs/adr/fork-0002): its colors show as they are. The theme engine ([`crate::theme::derive`])
//! takes only hue and chroma from a desktop and keeps Hyperbox's lightness steps for 7:1 text; here
//! the ground, the text, the accent and the status colors are the scheme's own, and the colors
//! between them (hover, selected, cards, lines) keep the *contrast* that the designed palette has
//! against its ground, so a step shows on black as it does on gray.
//!
//! A text color moves only where it is below 4.5:1 (WCAG AA) on a surface it can sit on, and a mark
//! where it is below 3:1, each the least that passes.

use std::collections::BTreeMap;

use crate::Error;
use crate::audit::{
    AA, CARDS, CODE, CODE_SEPARATION, DOTS, GROUNDS, PICKED, Palette, RULES, SEND_TINT,
    STATE_STEPS, STATUS, STATUS_PAIR_SEPARATION, TINT_TEXT, ThemeColors,
};
use crate::color::{Oklch, Vision, contrast, delta_e, luminance, over};
use crate::model::Tokens;
use crate::system::{
    DesktopColors, Scheme, build, copy_sources, follow, is_ground, keep_apart, keep_states_apart,
};
use crate::theme::Made;

/// The colors a desktop's scheme publishes.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Published {
    pub background: Oklch,
    pub foreground: Oklch,
    pub accent: Oklch,
    pub red: Option<Oklch>,
    pub yellow: Option<Oklch>,
    pub green: Option<Oklch>,
    pub blue: Option<Oklch>,
    pub magenta: Option<Oklch>,
}

/// How far the quieter texts go from the text color to the ground.
const MUTED: f64 = 0.20;
const SUBTLE: f64 = 0.38;
const DISABLED: f64 = 0.48;
/// How much of the accent or of danger is in a soft fill.
const SOFT: f64 = 0.18;
/// The lightness step of a contrast repair.
const L_STEP: f64 = 0.002;

/// The palette of `scheme` in the published colors.
pub fn make(tokens: &Tokens, scheme: Scheme, published: &Published) -> Result<Made, Error> {
    let dark = scheme == Scheme::Dark;
    let (ground, text) = (published.background, published.foreground);
    let designed = build(
        tokens,
        scheme,
        &DesktopColors {
            accent: Some(published.accent),
            neutral: Some((ground.h, ground.c)),
        },
        None,
        0.0,
    )?;
    let mut colors = designed.colors.clone();

    // Grounds and lines, then the account tints of the calendar, each at the contrast it was
    // designed with against its own ground.
    for (name, value) in &designed.colors {
        let tint = is_calendar_tint(name);
        if !is_ground(name) && !name.starts_with("mark-") && !tint {
            continue;
        }
        let anchor = anchor(name);
        let color = if name == anchor {
            ground
        } else {
            let was = Oklch::parse(value)?;
            let step = (luminance(was.srgb()) + 0.05)
                / (luminance(Palette(&designed.colors).rgb(anchor)?) + 0.05);
            let hue = if tint { was } else { ground };
            at_luminance(hue, step * (luminance(ground.srgb()) + 0.05) - 0.05)
        };
        colors.insert(name.clone(), color.to_string());
    }
    keep_states_apart(&mut colors, dark)?;

    let mut set = |token: &str, color: Oklch| {
        colors.insert(token.to_string(), color.into_gamut().to_string());
    };
    set("fg", text);
    set("fg-muted", mix(text, ground, MUTED));
    set("fg-subtle", mix(text, ground, SUBTLE));
    set("fg-disabled", mix(text, ground, DISABLED));
    set("primary", text);
    let away = if dark { 0.04 } else { -0.04 };
    set(
        "primary-hover",
        Oklch {
            l: (text.l + away).clamp(0.0, 1.0),
            ..text
        },
    );
    set("primary-active", mix(text, ground, 0.12));
    set("fg-on-primary", ground);
    set("accent", published.accent);
    set("accent-solid", published.accent);
    set("accent-soft", mix(ground, published.accent, SOFT));
    set("accent-on-soft", published.accent);
    set("highlight", published.accent.with_alpha(0.28));
    set("cal-today", published.accent);
    set("cal-on-today", readable_on(published.accent));
    // A scheme can have three status colors that look the same (one that is all gray, or all
    // green): then success would read as danger, and Hyperbox's own colors stay.
    if let Some(status) = apart(
        [published.green, published.yellow, published.red],
        STATUS_PAIR_SEPARATION,
    ) {
        for (token, color) in STATUS.iter().zip(status) {
            set(token, color);
        }
        set("danger-soft", mix(ground, status[2], SOFT));
        set("danger-on-soft", status[2]);
    }
    if let Some(code) = apart(
        [
            published.blue,
            published.yellow,
            published.green,
            published.magenta,
        ],
        CODE_SEPARATION,
    ) {
        for (token, color) in CODE.iter().zip(code) {
            set(token, color);
        }
    }

    for rule in &RULES {
        repair(
            &mut colors,
            rule.token,
            rule.grounds,
            rule.need.min(AA),
            dark,
        )?;
    }
    repair(&mut colors, "fg-disabled", &DISABLED_GROUNDS, AA, dark)?;
    keep_text_order(&mut colors, dark)?;
    keep_inks_readable(&mut colors, dark)?;
    // The accounts keep their own colors, away from the accent and the status colors, which stay.
    let accounts: Vec<&str> = DOTS.iter().chain(&PICKED).copied().collect();
    keep_apart(&mut colors, &accounts)?;
    tune_highlight(&mut colors)?;
    let base = tokens.colors(scheme.base_id())?;
    copy_sources(&mut colors, &base, &BTreeMap::new())?;
    tint_failed_banner(&mut colors, &base)?;

    let shadows = designed
        .shadows
        .into_iter()
        .map(|(name, value)| Ok((name, follow(&value, &designed.colors, &colors)?)))
        .collect::<Result<_, Error>>()?;
    let fails = audit(&colors)?;
    Ok(Made {
        colors,
        shadows,
        fails,
    })
}

/// The grounds a disabled control sits on (the audit's rule).
const DISABLED_GROUNDS: [&str; 4] = [
    "surface",
    "surface-card",
    "surface-raised",
    "surface-selected",
];

/// The rules an exact palette keeps, as one line for each that `colors` breaks: the audit's
/// contrast rules with 4.5:1 for every text, its state steps, the search highlight and the order
/// of the texts. How far apart the scheme's own colors are is the scheme's choice.
pub fn audit(colors: &ThemeColors) -> Result<Vec<String>, Error> {
    let p = Palette(colors);
    let mut fails = Vec::new();
    let mut check = |what: String, ratio: f64, need: f64| {
        // A stored color has four decimals.
        if ratio < need - 0.005 {
            fails.push(format!("{what} {ratio:.2} < {need}"));
        }
    };
    for rule in &RULES {
        let worst = p.worst(rule.token, rule.grounds)?;
        check(rule.token.to_string(), worst, rule.need.min(AA));
    }
    let disabled = p.worst("fg-disabled", &DISABLED_GROUNDS)?;
    check("fg-disabled".into(), disabled, AA);
    for (ground, state, need) in STATE_STEPS {
        let ratio = contrast(p.rgb(ground)?, p.rgb(state)?);
        check(format!("state {ground}→{state}"), ratio, need);
    }
    check(
        "cal-on-today".into(),
        p.worst("cal-on-today", &["cal-today"])?,
        AA,
    );
    let highlight = p.get("highlight")?;
    for g in GROUNDS.iter().filter(|g| **g != "control-thumb") {
        let mixed = over(highlight.srgb(), highlight.alpha, p.rgb(g)?);
        check(
            format!("fg on highlight over {g}"),
            contrast(p.rgb("fg")?, mixed),
            AA,
        );
    }
    let banner = p.worst_on(&TINT_TEXT, SEND_TINT, &CARDS)?;
    check(format!("text on {SEND_TINT}"), banner, AA);
    let dark = p.get("canvas")?.l < 0.5;
    let l = |t: &str| p.get(t).map(|c| if dark { c.l } else { 1.0 - c.l });
    for (a, b) in [("fg", "fg-muted"), ("fg-muted", "fg-subtle")] {
        if l(a)? < l(b)? {
            fails.push(format!("text order: {a} is not above {b}"));
        }
    }
    Ok(fails)
}

/// The ground that `token` is a step from: each layout has its own.
fn anchor(token: &str) -> &'static str {
    if token.starts_with("inverted-") {
        "inverted-island"
    } else if token.starts_with("island") || token.starts_with("chrome") {
        "island"
    } else {
        "canvas"
    }
}

/// The fills and bars of an account's events: a tint over the calendar's ground.
fn is_calendar_tint(token: &str) -> bool {
    token.strip_prefix("cal-").is_some_and(|rest| {
        rest.starts_with(|c: char| c.is_ascii_digit())
            && ["-fill", "-hover", "-bar"]
                .iter()
                .any(|part| rest.contains(part))
            && !rest.contains("-on-bar")
            || rest.ends_with("-past")
    })
}

/// `color` at the lightness that gives the relative luminance `target`.
fn at_luminance(color: Oklch, target: f64) -> Oklch {
    let at = |l: f64| {
        Oklch {
            l,
            alpha: 1.0,
            ..color
        }
        .into_gamut()
    };
    let (mut low, mut high) = (0.0, 1.0);
    for _ in 0..20 {
        let mid = (low + high) / 2.0;
        if luminance(at(mid).srgb()) < target {
            low = mid;
        } else {
            high = mid;
        }
    }
    at((low + high) / 2.0)
}

/// `share` of `b` over `a`.
fn mix(a: Oklch, b: Oklch, share: f64) -> Oklch {
    Oklch::from_srgb(over(b.srgb(), share, a.srgb()))
}

/// Near white, or near black where white is below 4.5:1 on `ground`.
fn readable_on(ground: Oklch) -> Oklch {
    let white = Oklch::new(0.99, 0.003, ground.h);
    if contrast(white.srgb(), ground.srgb()) >= AA {
        white
    } else {
        Oklch::new(0.14, 0.004, ground.h)
    }
}

/// The colors, when all are given and each two are `need` or more apart in normal vision.
fn apart<const N: usize>(colors: [Option<Oklch>; N], need: f64) -> Option<[Oklch; N]> {
    let mut all = [Oklch::new(0.0, 0.0, 0.0); N];
    for (to, from) in all.iter_mut().zip(colors) {
        *to = from?;
    }
    let far = all.iter().enumerate().all(|(i, a)| {
        all[i + 1..]
            .iter()
            .all(|b| delta_e(a.srgb(), b.srgb(), Vision::Normal) >= need)
    });
    far.then_some(all)
}

/// Moves the lightness of `token` away from `grounds`, the least that gives `need`.
fn repair(
    colors: &mut ThemeColors,
    token: &str,
    grounds: &[&str],
    need: f64,
    dark: bool,
) -> Result<(), Error> {
    // Text on the primary button is on the text color: the other way round.
    let up = dark != (token == "fg-on-primary");
    let (step, end) = if up { (L_STEP, 1.0) } else { (-L_STEP, 0.0) };
    let from = Palette(colors).get(token)?;
    let mut l = from.l;
    while Palette(colors).worst(token, grounds)? < need && l != end {
        l = (l + step).clamp(0.0, 1.0);
        let moved = Oklch { l, ..from }.into_gamut();
        colors.insert(token.to_string(), moved.to_string());
    }
    Ok(())
}

/// `fg` stays the strongest text, then `fg-muted`, then `fg-subtle`: a repair can lift one past
/// the one above it.
fn keep_text_order(colors: &mut ThemeColors, dark: bool) -> Result<(), Error> {
    for (above, below) in [("fg", "fg-muted"), ("fg-muted", "fg-subtle")] {
        let (a, b) = (Palette(colors).get(above)?, Palette(colors).get(below)?);
        if (dark && b.l > a.l) || (!dark && b.l < a.l) {
            colors.insert(below.to_string(), a.to_string());
        }
    }
    Ok(())
}

/// An event's text on every fill of its account.
fn keep_inks_readable(colors: &mut ThemeColors, dark: bool) -> Result<(), Error> {
    for n in 1..=4 {
        let fills: Vec<String> = ["fill", "hover"]
            .iter()
            .flat_map(|part| ["", "-2", "-3"].map(|shade| format!("cal-{n}-{part}{shade}")))
            .collect();
        let fills: Vec<&str> = fills.iter().map(String::as_str).collect();
        repair(colors, &format!("cal-{n}-ink"), &fills, AA, dark)?;
        let past = format!("cal-{n}-past");
        repair(
            colors,
            &format!("cal-{n}-past-ink"),
            &[&past, "canvas"],
            AA,
            dark,
        )?;
    }
    Ok(())
}

/// The search highlight gets more translucent until text reads on it on every ground.
fn tune_highlight(colors: &mut ThemeColors) -> Result<(), Error> {
    let mut highlight = Palette(colors).get("highlight")?;
    loop {
        let p = Palette(colors);
        let fg = p.rgb("fg")?;
        let mut worst = f64::INFINITY;
        for g in GROUNDS.iter().filter(|g| **g != "control-thumb") {
            let mixed = over(highlight.srgb(), highlight.alpha, p.rgb(g)?);
            worst = worst.min(contrast(fg, mixed));
        }
        if worst >= AA || highlight.alpha <= 0.05 {
            break;
        }
        highlight = highlight.with_alpha(((highlight.alpha - 0.01) * 100.0).round() / 100.0);
    }
    colors.insert("highlight".into(), highlight.to_string());
    Ok(())
}

/// The tint of the failed banner at its designed alpha, or less where its text needs it.
/// ([`copy_sources`] holds that text to 7:1.)
fn tint_failed_banner(colors: &mut ThemeColors, base: &ThemeColors) -> Result<(), Error> {
    let danger = Palette(colors).get("danger")?;
    let mut alpha = Palette(base).get(SEND_TINT)?.alpha;
    loop {
        colors.insert(SEND_TINT.into(), danger.with_alpha(alpha).to_string());
        if alpha <= 0.0 || Palette(colors).worst_on(&TINT_TEXT, SEND_TINT, &CARDS)? >= AA {
            return Ok(());
        }
        alpha = (((alpha - 0.01) * 100.0).round() / 100.0).max(0.0);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::color::parse_hex;

    // Omarchy's stock themes: name, light, background, foreground, accent, red, yellow, green,
    // blue, magenta.
    #[rustfmt::skip]
    const OMARCHY: &[(&str, bool, [&str; 8])] = &[
        ("anduril-bluechip", false, ["#0a0b0c", "#d6d4cd", "#3d7bff", "#d8414f", "#ba9f80", "#8fa67a", "#3d7bff", "#8f8fc4"]),
        ("catppuccin-latte", true, ["#eff1f5", "#4c4f69", "#1e66f5", "#d20f39", "#df8e1d", "#40a02b", "#1e66f5", "#ea76cb"]),
        ("catppuccin", false, ["#1e1e2e", "#cdd6f4", "#89b4fa", "#f38ba8", "#f9e2af", "#a6e3a1", "#89b4fa", "#f5c2e7"]),
        ("ethereal", false, ["#060b1e", "#ffcead", "#7d82d9", "#ed5b5a", "#e9bb4f", "#92a593", "#7d82d9", "#c89dc1"]),
        ("everforest", false, ["#2d353b", "#d3c6aa", "#7fbbb3", "#e67e80", "#dbbc7f", "#a7c080", "#7fbbb3", "#d699b6"]),
        ("flexoki-light", true, ["#fffcf0", "#100f0f", "#205ea6", "#d14d41", "#d0a215", "#879a39", "#205ea6", "#ce5d97"]),
        ("gruvbox", false, ["#282828", "#d4be98", "#7daea3", "#ea6962", "#d8a657", "#a9b665", "#7daea3", "#d3869b"]),
        ("hackerman", false, ["#0b0c16", "#ddf7ff", "#82fb9c", "#50f872", "#50f7d4", "#4fe88f", "#829dd4", "#86a7df"]),
        ("jade-horse", false, ["#142620", "#dfede5", "#8bcbb1", "#d88d91", "#c5cc91", "#8bcbb1", "#96b7d0", "#b7a1c8"]),
        ("kanagawa", false, ["#1f1f28", "#dcd7ba", "#dcd7ba", "#c34043", "#c0a36e", "#76946a", "#7e9cd8", "#957fb8"]),
        ("last-horizon", false, ["#0c0b0c", "#fafcfb", "#b59790", "#c38b7b", "#6b5e73", "#87a9b0", "#b59790", "#c4d8e2"]),
        ("lumon", false, ["#16242d", "#d6e2ee", "#8bc9eb", "#4d86b0", "#6fa4c9", "#5e95bc", "#6fb8e3", "#8bc9eb"]),
        ("lupine", true, ["#fafafa", "#212121", "#3264eb", "#c900c4", "#026fde", "#4a2fd0", "#3264eb", "#8a4ad7"]),
        ("matte-black", false, ["#121212", "#bebebe", "#e68e0d", "#d35f5f", "#b91c1c", "#ffc107", "#e68e0d", "#d35f5f"]),
        ("miasma", false, ["#222222", "#c2c2b0", "#78824b", "#685742", "#b36d43", "#5f875f", "#78824b", "#bb7744"]),
        ("nord", false, ["#2e3440", "#d8dee9", "#81a1c1", "#bf616a", "#ebcb8b", "#a3be8c", "#81a1c1", "#b48ead"]),
        ("retro-82", false, ["#05182e", "#f6dcac", "#faa968", "#f85525", "#e97b3c", "#028391", "#3f8f8a", "#3f8f8a"]),
        ("ristretto", false, ["#2c2525", "#e6d9db", "#f38d70", "#fd6883", "#f9cc6c", "#adda78", "#f38d70", "#a8a9eb"]),
        ("rose-pine", true, ["#faf4ed", "#575279", "#56949f", "#b4637a", "#ea9d34", "#286983", "#56949f", "#907aa9"]),
        ("solitude", false, ["#101315", "#cacccc", "#798186", "#565d60", "#d9dbdc", "#9fa5a9", "#798186", "#aeaeae"]),
        ("starship", false, ["#1c1c1e", "#f5f5f7", "#ff9f0a", "#ff5f4a", "#ffc27a", "#ff9f0a", "#8fb8de", "#ff8fa3"]),
        ("tokyo-night", false, ["#1a1b26", "#a9b1d6", "#7aa2f7", "#f7768e", "#e0af68", "#9ece6a", "#7aa2f7", "#ad8ee6"]),
        ("vantablack", false, ["#000000", "#ffffff", "#8d8d8d", "#a4a4a4", "#cecece", "#b6b6b6", "#8d8d8d", "#9b9b9b"]),
        ("white", true, ["#ffffff", "#000000", "#6e6e6e", "#2a2a2a", "#4a4a4a", "#3a3a3a", "#1a1a1a", "#2e2e2e"]),
    ];

    fn published(c: &[&str; 8]) -> Published {
        let color = |i: usize| Oklch::from_srgb(parse_hex(c[i]).unwrap());
        Published {
            background: color(0),
            foreground: color(1),
            accent: color(2),
            red: Some(color(3)),
            yellow: Some(color(4)),
            green: Some(color(5)),
            blue: Some(color(6)),
            magenta: Some(color(7)),
        }
    }

    fn of(name: &str) -> (Made, Published) {
        let (_, light, c) = OMARCHY.iter().find(|t| t.0 == name).unwrap();
        let scheme = if *light { Scheme::Light } else { Scheme::Dark };
        let p = published(c);
        (make(&crate::bundled(), scheme, &p).unwrap(), p)
    }

    fn same(made: &Made, token: &str, want: Oklch) -> bool {
        let got = Palette(&made.colors).rgb(token).unwrap();
        got.iter()
            .zip(want.srgb())
            .all(|(a, b)| (a - b).abs() <= 1.0 / 255.0)
    }

    #[test]
    fn every_omarchy_theme_keeps_its_ground_and_reads() {
        for (name, ..) in OMARCHY {
            let (made, p) = of(name);
            assert_eq!(made.fails, Vec::<String>::new(), "{name}");
            for ground in ["canvas", "island", "inverted-island"] {
                assert!(same(&made, ground, p.background), "{name} {ground}");
            }
        }
    }

    #[test]
    fn a_readable_scheme_keeps_its_text_and_accent() {
        for name in ["catppuccin", "nord", "tokyo-night", "vantablack", "white"] {
            let (made, p) = of(name);
            assert!(same(&made, "fg", p.foreground), "{name} fg");
            assert!(same(&made, "accent-solid", p.accent), "{name} accent");
        }
        let (made, p) = of("catppuccin");
        assert!(same(&made, "success", p.green.unwrap()));
        assert!(same(&made, "warning", p.yellow.unwrap()));
    }

    #[test]
    fn steps_show_on_a_black_ground() {
        let (made, _) = of("vantablack");
        let p = Palette(&made.colors);
        for (ground, step) in [("canvas", "line"), ("island", "island-selected")] {
            let ratio = contrast(p.rgb(ground).unwrap(), p.rgb(step).unwrap());
            assert!(ratio > 1.08, "{step} on {ground}: {ratio:.2}");
        }
    }

    /// Hackerman's red is a green: Delete must not look like success.
    #[test]
    fn status_colors_that_look_the_same_stay_hyperbox_s() {
        let (made, _) = of("hackerman");
        let danger = Palette(&made.colors).get("danger").unwrap();
        assert!(danger.h < 60.0, "danger is a red, got hue {}", danger.h);
    }

    #[test]
    fn a_scheme_below_the_rules_is_repaired() {
        let gray = |l| Oklch::new(l, 0.0, 0.0);
        for (scheme, ground, text) in [
            (Scheme::Dark, 0.45, 0.55),
            (Scheme::Light, 0.75, 0.70),
            (Scheme::Dark, 0.0, 0.0),
            (Scheme::Light, 1.0, 1.0),
        ] {
            let p = Published {
                background: gray(ground),
                foreground: gray(text),
                accent: gray(text),
                red: None,
                yellow: None,
                green: None,
                blue: None,
                magenta: None,
            };
            let made = make(&crate::bundled(), scheme, &p).unwrap();
            let ratio = Palette(&made.colors).worst("fg", &["canvas"]).unwrap();
            assert!(ratio >= AA, "{scheme:?} {ground}: {ratio:.2}");
        }
    }
}
