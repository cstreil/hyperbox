# fork-0002: The Omarchy theme

Date: 2026-12-29. Status: accepted (owner). Extends docs/adr/0019; its engine and rules stay for every other theme.

## Context
Omarchy (Arch Linux with Hyprland) has one theme for every app: a palette of its own colors, which each app shows as they are. Hyperbox's Desktop theme takes only hue and chroma from a desktop and keeps its own lightness steps for 7:1 text. On Omarchy's themes that gives other colors: Cupertino's accent `#0a84ff` becomes `#9ac6ff`, Nord's ground `#2e3440` becomes `#1e2430`, and every text is near white. A choice of mode and theme in Hyperbox also works against a desktop that has one choice for all.

## Decision
- **One binary.** Hyperbox finds the session when it starts: `OMARCHY_PATH` is set and `XDG_CURRENT_DESKTOP` names Hyprland. The distribution is no sign: Omarchy calls itself Arch Linux.
- **The app asks for the property, not for Omarchy**: `Platform::desktop_owns_theme` (QML `Platform.desktopOwnsTheme`).
- **Source.** `~/.local/state/omarchy/current`: `theme/colors.toml` (palette and `mode`), `theme.name`. It comes before every other source of the Desktop theme, also for light or dark: Omarchy tells the portal some time after it changed the theme. The file names and fallbacks are those of `omarchy-theme-color`.
- **Live.** The app looks at the files every 500 ms (elsewhere every 2 s). Omarchy removes the old theme before it moves the new one in: while there is nothing to read, or the file is damaged, the last theme stays.
- **Exact colors** (`hyperbox_tokens::exact`), in the version of the theme's `mode`:
  - The ground, the text, the accent, and red, yellow and green (danger, warning, success) are Omarchy's. Blue, yellow, green and magenta color a message's source.
  - Hover, selected and pressed colors, cards and lines have Omarchy's tint and keep the contrast to the ground that the designed palette has. Lightness steps would not show on a black ground.
  - Text and status colors need 4.5:1 (WCAG AA) on every surface where they can sit, and marks 3:1. A color below that moves its lightness, the least that passes. This is the owner's exception to the 7:1 rule, for this palette only.
  - When two of the three status colors look the same (Hackerman's red is a green; Vantablack is gray), Hyperbox's own three stay, so that Delete never looks like success. The colors of raw mail have the same rule.
  - Account colors stay Hyperbox's and move only where they come too near the accent or a status color.
- **Settings › Appearance** hides Mode, the themes and "For light mode". It says that Hyperbox follows the Omarchy theme, with its name, and has the switch "Use a different theme" (`appearance/ownTheme`, off by default). The stored mode and theme stay and come back with the switch. The command palette has no modes while Hyperbox follows Omarchy, and an agent's change of mode or theme gets a refusal that names `own_theme`.

## Limits
- An app that starts outside the Omarchy session (over SSH, or from a service with a clean environment) does not find it.
- "Duplicate and edit" on the Desktop theme starts from its accent and ground, so the copy has the engine's colors.
- A test names a folder with `HYPERBOX_OMARCHY_STATE`; the capture host removes `OMARCHY_PATH`, so tests look the same on an Omarchy machine.
