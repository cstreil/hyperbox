#include "i18n.h"

#include <QtCore/QByteArray>
#include <QtCore/QCoreApplication>
#include <QtCore/QLocale>
#include <QtCore/QSettings>
#include <QtCore/QStringList>
#include <QtCore/QTranslator>

#include <cstring>

namespace {

// A word of letters with accented vowels and about 35 % more characters: the pseudo language
// makes clipped and untranslated texts easy to spot in tests and captures. Placeholders, HTML
// tags, entities and all punctuation stay as they are.
QString pseudoText(const QString &source)
{
    QString out;
    out.reserve(source.size() * 3 / 2);
    int i = 0;
    const int n = source.size();
    while (i < n) {
        const QChar c = source[i];
        if (c == QLatin1Char('%') && i + 1 < n
            && (source[i + 1] == QLatin1Char('n') || source[i + 1].isDigit())) {
            int j = i + 1;
            if (source[j] == QLatin1Char('n')) {
                ++j;
            } else {
                while (j < n && source[j].isDigit())
                    ++j;
            }
            out += source.mid(i, j - i);
            i = j;
            continue;
        }
        if (c == QLatin1Char('<')) {
            const int end = source.indexOf(QLatin1Char('>'), i + 1);
            if (end >= 0) {
                out += source.mid(i, end - i + 1);
                i = end + 1;
                continue;
            }
        }
        if (c == QLatin1Char('&')) {
            int j = i + 1;
            while (j < n && (source[j].isLetterOrNumber() || source[j] == QLatin1Char('#')
                             || source[j] == QLatin1Char('x')))
                ++j;
            if (j < n && source[j] == QLatin1Char(';')) {
                out += source.mid(i, j - i + 1);
                i = j + 1;
                continue;
            }
        }
        if (c.isLetter()) {
            int j = i;
            while (j < n && source[j].isLetter())
                ++j;
            const QString word = source.mid(i, j - i);
            QString accented;
            accented.reserve(word.size() + (word.size() + 2) / 3);
            for (const QChar letter : word) {
                switch (letter.unicode()) {
                case 'a': accented += QChar(0x00E1); break; // á
                case 'e': accented += QChar(0x00E9); break; // é
                case 'i': accented += QChar(0x00ED); break; // í
                case 'o': accented += QChar(0x00F3); break; // ó
                case 'u': accented += QChar(0x00FA); break; // ú
                case 'y': accented += QChar(0x00FD); break; // ý
                case 'A': accented += QChar(0x00C1); break;
                case 'E': accented += QChar(0x00C9); break;
                case 'I': accented += QChar(0x00CD); break;
                case 'O': accented += QChar(0x00D3); break;
                case 'U': accented += QChar(0x00DA); break;
                case 'Y': accented += QChar(0x00DD); break;
                default: accented += letter; break;
                }
            }
            int target = (word.size() * 135 + 99) / 100;
            if (target <= word.size())
                target = word.size() + 1;
            accented += QString(target - word.size(), QChar(0x00E5)); // å
            out += accented;
            i = j;
            continue;
        }
        out += c;
        ++i;
    }
    return out;
}

class PseudoTranslator final : public QTranslator {
public:
    QString translate(const char *context, const char *sourceText,
                      const char *disambiguation = nullptr, int n = -1) const override
    {
        Q_UNUSED(context);
        Q_UNUSED(disambiguation);
        Q_UNUSED(n);
        if (!sourceText || !*sourceText)
            return QString();
        return pseudoText(QString::fromUtf8(sourceText));
    }
    bool isEmpty() const override { return false; }
};

// The app's name in every text (docs/adr/fork-0004): the sources say "Hyperbox", as upstream
// writes them, and a person reads `brand`. It asks `inner` (null in English) for the translation.
// A text about the original project keeps that project's name.
class BrandTranslator final : public QTranslator {
public:
    BrandTranslator(const QTranslator *inner, const QString &brand, QObject *parent)
        : QTranslator(parent), m_inner(inner), m_brand(brand) {}
    QString translate(const char *context, const char *sourceText,
                      const char *disambiguation = nullptr, int n = -1) const override
    {
        QString text = m_inner ? m_inner->translate(context, sourceText, disambiguation, n) : QString();
        if (!sourceText || !std::strstr(sourceText, "Hyperbox"))
            return text;
        if (text.isNull())
            text = QString::fromUtf8(sourceText);
        if (!std::strstr(sourceText, "original Hyperbox"))
            text.replace(QLatin1String("Hyperbox"), m_brand);
        return text;
    }
    bool isEmpty() const override { return false; }

private:
    const QTranslator *m_inner;
    const QString m_brand;
};

QString s_effective = QStringLiteral("en");

QString translateRust(const QString &source, int n)
{
    if (source.isEmpty() || !QCoreApplication::instance())
        return source;
    const QByteArray text = source.toUtf8();
    return QCoreApplication::translate("Rust", text.constData(), nullptr, n);
}
}

QString hyperbox_app_stored_language(const QString &settings_file)
{
    if (settings_file.isEmpty())
        return {};
    QSettings settings(settings_file, QSettings::IniFormat);
    return settings.value(QStringLiteral("appearance/language")).toString();
}

QString hyperbox_app_system_languages()
{
    return QLocale::system().uiLanguages().join(QLatin1Char('\n'));
}

QString hyperbox_app_install_translators(const QString &language, const QString &brand)
{
    QCoreApplication *app = QCoreApplication::instance();
    if (!app) {
        s_effective = QStringLiteral("en");
        return s_effective;
    }
    QTranslator *texts = nullptr;
    if (language == QLatin1String("de")) {
        auto *app_translator = new QTranslator(app);
        if (app_translator->load(QStringLiteral(":/i18n/hyperbox_de.qm"))) {
            texts = app_translator;
            auto *qt_translator = new QTranslator(app);
            if (qt_translator->load(QStringLiteral(":/i18n/qtbase_de.qm")))
                app->installTranslator(qt_translator);
            else
                delete qt_translator;
            s_effective = QStringLiteral("de");
        } else {
            delete app_translator;
            s_effective = QStringLiteral("en");
        }
    } else if (language == QLatin1String("pseudo")) {
        texts = new PseudoTranslator();
        s_effective = QStringLiteral("pseudo");
    } else {
        s_effective = QStringLiteral("en");
    }
    // The pseudo language changes the letters of the name too: nothing is left to replace.
    app->installTranslator(new BrandTranslator(texts, brand, app));
    return s_effective;
}

void hyperbox_app_set_default_locale(const QString &locale_name)
{
    if (!locale_name.isEmpty())
        QLocale::setDefault(QLocale(locale_name));
}

QString hyperbox_app_tr(const QString &source)
{
    return translateRust(source, -1);
}

QString hyperbox_app_trn(const QString &source, int n)
{
    return translateRust(source, n);
}
