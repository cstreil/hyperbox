# fork-0004: The name Hyprpost

Date: 2026-12-29. Status: accepted (owner). In progress: the names on the system follow.

## Context
The fork is published as an app of its own, so its name must not be the name of the original project. The fork also merges upstream often, and "Hyperbox" is in about 450 texts and in most files.

## Decision
- **A person reads Hyprpost everywhere.** The texts in the code keep "Hyperbox", as upstream writes them. One translator (`BrandTranslator`, `crates/app/cpp/i18n.cpp`) puts `profile::BRAND` in its place, in every language.
- **A text about the original project says so**: a source with the words "original Hyperbox" keeps the name. Credit to Hossam Saraya stays in About and the README.
- **A new text with the name** goes through `qsTr` or `tr`, never as a plain string.
- **Names in the code only stay**: crates, the QML modules `Hyperbox` and `Hyperbox.Ui`, types, `HYPERBOX_*` variables, `X-Hyperbox-*` headers and the `.hyperbox` file format.
- **Tests** read the texts of the code: they run with `HYPERBOX_BRAND=Hyperbox`. A test of the shown name sets its own.
