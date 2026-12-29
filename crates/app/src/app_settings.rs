//! Reads and writes the profile's settings file through Qt's `QSettings`, the same INI file every
//! QML `Settings` object uses. The person's own servers (booking, signature images) keep their
//! address here; their secrets live in the keyring.

use std::path::Path;

use cxx_qt_lib::QString;

#[cxx_qt::bridge]
mod ffi {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
        include!("settings.h");
        fn hyperbox_app_setting(settings_file: &QString, group: &QString, key: &QString)
        -> QString;
        fn hyperbox_app_set_setting(
            settings_file: &QString,
            group: &QString,
            key: &QString,
            value: &QString,
        ) -> bool;
        fn hyperbox_app_remove_setting(
            settings_file: &QString,
            group: &QString,
            key: &QString,
        ) -> bool;
    }
}

fn path_string(path: &Path) -> QString {
    QString::from(path.to_string_lossy().as_ref())
}

/// The setting's value, or `""`.
pub(crate) fn get(file: &Path, group: &str, key: &str) -> String {
    let file = path_string(file);
    let group = QString::from(group);
    let key = QString::from(key);
    ffi::hyperbox_app_setting(&file, &group, &key).to_string()
}

/// Writes the setting. False when the file could not be written.
pub(crate) fn set(file: &Path, group: &str, key: &str, value: &str) -> bool {
    let file = path_string(file);
    let group = QString::from(group);
    let key = QString::from(key);
    let value = QString::from(value);
    ffi::hyperbox_app_set_setting(&file, &group, &key, &value)
}

/// Removes the setting.
pub(crate) fn remove(file: &Path, group: &str, key: &str) -> bool {
    let file = path_string(file);
    let group = QString::from(group);
    let key = QString::from(key);
    ffi::hyperbox_app_remove_setting(&file, &group, &key)
}
