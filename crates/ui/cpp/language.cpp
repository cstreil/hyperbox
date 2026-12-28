#include "language.h"

namespace {
QString s_language = QStringLiteral("en");
}

QString Language::name() const
{
    return s_language;
}

void hyperbox_ui_set_language(const QString &language)
{
    s_language = language == QLatin1String("de") || language == QLatin1String("pseudo")
        ? language
        : QStringLiteral("en");
}

QString hyperbox_ui_language()
{
    return s_language;
}
