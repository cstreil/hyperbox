#[cxx_qt::bridge]
mod ffi {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
        include!("language.h");
        fn hyperbox_ui_set_language(language: &QString);
        fn hyperbox_ui_language() -> QString;
    }
}

/// Sets the language the QML `Language` singleton reports. Call before a QML engine loads.
pub fn set_language(language: &str) {
    ffi::hyperbox_ui_set_language(&cxx_qt_lib::QString::from(language));
}

/// The language set for this run (`"en"`, `"de"` or `"pseudo"`).
pub fn language_name() -> String {
    ffi::hyperbox_ui_language().to_string()
}
