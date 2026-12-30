#pragma once

#include <QtCore/QObject>
#include <QtCore/QString>

// Reads and writes one setting of a profile's settings file (the same INI file every QtCore
// `Settings` object uses). The group is the category (`booking`, `images`), the key its name.

QString hyperbox_app_setting(const QString &settings_file, const QString &group, const QString &key);
bool hyperbox_app_set_setting(const QString &settings_file, const QString &group, const QString &key, const QString &value);
bool hyperbox_app_remove_setting(const QString &settings_file, const QString &group, const QString &key);

// After a QtCore `Settings` object loaded: when the file has not all of its keys, the object takes
// the values it has now to write them (KeptSettings.qml).
void hyperbox_app_keep_settings(QObject *settings);
