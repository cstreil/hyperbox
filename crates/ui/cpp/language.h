#pragma once

#include <QtCore/QObject>
#include <QtCore/QString>
#include <QtQml/qqmlregistration.h>

// The language installed for this run: "en", "de" or "pseudo". Format uses it for month and
// weekday names, and Settings compares it to the selected language. Set once before QML loads.
class Language : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QString name READ name CONSTANT)
public:
    QString name() const;
};

void hyperbox_ui_set_language(const QString &language);
QString hyperbox_ui_language();
