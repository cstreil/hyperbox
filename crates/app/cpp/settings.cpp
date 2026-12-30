#include <QtCore/QDebug>
#include <QtCore/QMetaProperty>
#include <QtCore/QSettings>
#include <QtCore/QUrl>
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

void hyperbox_app_keep_settings(QObject *settings) {
    if (!settings)
        return;
    QSettings file = open(settings->property("location").toUrl().toLocalFile());
    file.beginGroup(settings->property("category").toString());
    const QMetaObject *type = settings->metaObject();
    const QMetaObject *base = type;
    while (base && qstrcmp(base->className(), "QQmlSettings") != 0)
        base = base->superClass();
    bool missing = false;
    for (int i = base ? base->propertyCount() : 0; i < type->propertyCount() && !missing; ++i)
        missing = !file.contains(QString::fromUtf8(type->property(i).name()));
    // Qt's own slot for a changed property: it takes the values of all of them again.
    if (missing && !QMetaObject::invokeMethod(settings, "_q_propertyChanged", Qt::DirectConnection))
        qWarning("settings can go back to their defaults: Qt's Settings has no _q_propertyChanged");
}
