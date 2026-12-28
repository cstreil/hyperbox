import QtQuick
import Hyperbox.Ui

// Run by crates/app/tests/qml.rs (capture sets TZ=UTC). System region and app language are
// separate: dates/times/numbers/first day follow the region, names and named date order the
// app language. Exact outputs for en_US, en_GB, de_DE and the two mixes.
Item {
    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }

    Component.onCompleted: {
        const date = new Date(2026, 10, 13, 15, 30) // Friday, 13 November 2026, 15:30 UTC
        const seconds = date.getTime() / 1000
        const now = Date.UTC(2026, 10, 30, 12, 0)
        const savedLocale = Format.locale
        const savedLanguage = Format.language
        const savedNow = Format.now

        function mix(locale, language) {
            Format.locale = Qt.locale(locale)
            Format.language = language
        }

        // ---- en_US, English: US clock and first day, English names ----
        mix("en_US", "en")
        check(Format.named("monthDay", date) === "Nov 13", "en_US monthDay: " + Format.named("monthDay", date))
        check(Format.named("monthDayYear", date) === "Nov 13, 2026", "en_US monthDayYear: " + Format.named("monthDayYear", date))
        check(Format.named("fullDate", date) === "Friday, November 13, 2026", "en_US fullDate: " + Format.named("fullDate", date))
        check(Format.named("fullDateNoYear", date) === "Friday, November 13", "en_US fullDateNoYear: " + Format.named("fullDateNoYear", date))
        check(Format.named("shortWeekdayMonthDay", date) === "Fri, Nov 13", "en_US shortWeekdayMonthDay: " + Format.named("shortWeekdayMonthDay", date))
        check(Format.longDate(date) === "Friday, November 13, 2026", "en_US longDate: " + Format.longDate(date))
        check(Format.shortTime(date) === "3:30\u202fPM", "en_US time: " + JSON.stringify(Format.shortTime(date)))
        check(Format.exactCount(14321) === "14,321", "en_US number: " + Format.exactCount(14321))
        check(Format.locale.firstDayOfWeek === 0, "en_US first day")
        Format.now = now
        check(Format.mailTime(seconds) === "Nov 13", "en_US mailTime month-day: " + Format.mailTime(seconds))
        check(Format.mailTime(Date.UTC(2025, 10, 13, 15, 30) / 1000) === "Nov 13, 2025", "en_US mailTime year: " + Format.mailTime(Date.UTC(2025, 10, 13, 15, 30) / 1000))

        // ---- en_GB, English: 24-hour clock, Monday first; English keeps its output ----
        mix("en_GB", "en")
        check(Format.named("monthDay", date) === "Nov 13", "en_GB monthDay: " + Format.named("monthDay", date))
        check(Format.named("fullDate", date) === "Friday, November 13, 2026", "en_GB fullDate: " + Format.named("fullDate", date))
        check(Format.longDate(date) === "Friday, 13 November 2026", "en_GB longDate: " + Format.longDate(date))
        check(Format.shortTime(date) === "15:30", "en_GB time: " + Format.shortTime(date))
        check(Format.exactCount(14321) === "14,321", "en_GB number: " + Format.exactCount(14321))
        check(Format.locale.firstDayOfWeek === 1, "en_GB first day")
        check(Format.mailTime(seconds) === "Nov 13", "en_GB mailTime: " + Format.mailTime(seconds))

        // ---- de_DE, German: German order and names, 24-hour clock, German numbers ----
        mix("de_DE", "de")
        check(Format.named("monthDay", date) === "13. Nov.", "de_DE monthDay: " + Format.named("monthDay", date))
        check(Format.named("monthDayYear", date) === "13. Nov. 2026", "de_DE monthDayYear: " + Format.named("monthDayYear", date))
        check(Format.named("fullDate", date) === "Freitag, 13. November 2026", "de_DE fullDate: " + Format.named("fullDate", date))
        check(Format.named("fullDateNoYear", date) === "Freitag, 13. November", "de_DE fullDateNoYear: " + Format.named("fullDateNoYear", date))
        check(Format.named("shortWeekdayMonthDay", date) === "Fr., 13. Nov.", "de_DE shortWeekdayMonthDay: " + Format.named("shortWeekdayMonthDay", date))
        check(Format.longDate(date) === "Freitag, 13. November 2026", "de_DE longDate: " + Format.longDate(date))
        check(Format.shortTime(date) === "15:30", "de_DE time: " + Format.shortTime(date))
        check(Format.exactCount(14321) === "14.321", "de_DE number: " + Format.exactCount(14321))
        check(Format.locale.firstDayOfWeek === 1, "de_DE first day")
        check(Format.weekdayName(date.getDay(), Locale.LongFormat) === "Freitag", "de_DE weekday: " + Format.weekdayName(date.getDay(), Locale.LongFormat))
        check(Format.monthName(10, Locale.LongFormat) === "November", "de_DE month: " + Format.monthName(10, Locale.LongFormat))
        check(Format.mailTime(seconds) === "13. Nov.", "de_DE mailTime: " + Format.mailTime(seconds))
        check(Format.mailTime(Date.UTC(2025, 10, 13, 15, 30) / 1000) === "13. Nov. 2025", "de_DE mailTime year: " + Format.mailTime(Date.UTC(2025, 10, 13, 15, 30) / 1000))

        // ---- system de_DE + app English: English names with the 24-hour clock ----
        mix("de_DE", "en")
        check(Format.named("monthDay", date) === "Nov 13", "de_DE+en monthDay: " + Format.named("monthDay", date))
        check(Format.named("fullDate", date) === "Friday, November 13, 2026", "de_DE+en fullDate: " + Format.named("fullDate", date))
        check(Format.longDate(date) === "Friday, 13 November 2026", "de_DE+en longDate: " + Format.longDate(date))
        check(Format.shortTime(date) === "15:30", "de_DE+en time: " + Format.shortTime(date))
        check(Format.exactCount(14321) === "14.321", "de_DE+en number: " + Format.exactCount(14321))
        check(Format.locale.firstDayOfWeek === 1, "de_DE+en first day")
        check(Format.weekdayName(date.getDay(), Locale.LongFormat) === "Friday", "de_DE+en weekday: " + Format.weekdayName(date.getDay(), Locale.LongFormat))
        const englishRelative = Format.displayTime(now / 1000 - 300)
        check(englishRelative.includes("min") && !englishRelative.includes("vor"), "de_DE+en relative time: " + englishRelative)

        // ---- system en_US + app German: German names with the US clock and numbers ----
        mix("en_US", "de")
        check(Format.named("monthDay", date) === "13. Nov.", "en_US+de monthDay: " + Format.named("monthDay", date))
        check(Format.named("fullDate", date) === "Freitag, 13. November 2026", "en_US+de fullDate: " + Format.named("fullDate", date))
        check(Format.longDate(date) === "Freitag, November 13, 2026", "en_US+de longDate: " + Format.longDate(date))
        check(Format.shortTime(date) === "3:30\u202fPM", "en_US+de time: " + JSON.stringify(Format.shortTime(date)))
        check(Format.exactCount(14321) === "14,321", "en_US+de number: " + Format.exactCount(14321))
        check(Format.locale.firstDayOfWeek === 0, "en_US+de first day")
        check(Format.weekdayName(date.getDay(), Locale.LongFormat) === "Freitag", "en_US+de weekday: " + Format.weekdayName(date.getDay(), Locale.LongFormat))
        const germanRelative = Format.displayTime(now / 1000 - 300)
        check(germanRelative.includes("vor"), "en_US+de relative time: " + germanRelative)

        // ---- pseudo: UI text is lengthened in C++, date names stay English ----
        mix("de_DE", "pseudo")
        check(Format.named("fullDate", date) === "Friday, November 13, 2026", "pseudo date names: " + Format.named("fullDate", date))
        check(Format.longDate(date) === "Friday, 13 November 2026", "pseudo longDate: " + Format.longDate(date))
        check(Format.weekdayName(date.getDay(), Locale.LongFormat) === "Friday", "pseudo weekday: " + Format.weekdayName(date.getDay(), Locale.LongFormat))

        Format.locale = savedLocale
        Format.language = savedLanguage
        Format.now = savedNow
    }
}
