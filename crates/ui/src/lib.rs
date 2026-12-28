//! The Hyperbox UI QML module, `Hyperbox.Ui`: the generated `Theme` singleton and the components.
//! `qml/Theme.qml` and `qml/shadows/` are generated: run `cargo run -p hyperbox-tokens --bin hyperbox-gen-theme`.

mod fonts;
mod keymap;
mod language;

/// Adds the bundled Geist fonts (`fonts/`) to Qt's font database, so `Theme` finds them. Call
/// once, after the QGuiApplication exists and before a QML engine loads anything.
pub fn register_fonts() {
    fonts::ffi::hyperbox_register_fonts();
}

/// Sets the language the QML `Language` singleton reports (`Format` uses it for date names).
/// Call once before a QML engine loads.
pub use language::{language_name, set_language};

/// Registers `Hyperbox.Ui` with Qt. Call once, before a QML engine loads anything.
pub fn init() {
    cxx_qt::init_crate!(hyperbox_ui);
    cxx_qt::init_qml_module!("Hyperbox.Ui");
}
