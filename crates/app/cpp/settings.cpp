#include <QtCore/QSettings>
#include "settings.h"

namespace {
QSettings open(const QString &file) {
    return QSettings(file, QSettings::IniFormat);
}
}

QString hyperbox_app_setting(const QString &settings_file, const QString &group, const QString &key) {
    QSettings settings = open(settings_file);
    settings.beginGroup(group);
    return settings.value(key).toString();
}

bool hyperbox_app_set_setting(const QString &settings_file, const QString &group, const QString &key, const QString &value) {
    QSettings settings = open(settings_file);
    settings.beginGroup(group);
    settings.setValue(key, value);
    settings.sync();
    return settings.status() == QSettings::NoError;
}

bool hyperbox_app_remove_setting(const QString &settings_file, const QString &group, const QString &key) {
    QSettings settings = open(settings_file);
    settings.beginGroup(group);
    settings.remove(key);
    settings.sync();
    return settings.status() == QSettings::NoError;
}
