import QtQuick
import Hyperbox.Ui

// Run by crates/app/tests/qml.rs. The pure row logic of the Agenda list: the order of a day's
// rows (all-day first, then by start, with the now line in its place), multi-day events over a
// chunk border, gaps joined over chunks, today empty, month and year changes in the gap line,
// both ends of the synced window, and the chunk needs of a scroll position.
Item {
    id: test
    CalendarAgendaRows { id: rows }

    readonly property int today: rows.dayNumber(new Date(2026, 10, 12, 12))
    readonly property var heights: ({ sectionPad: 12, headerHeight: 47, eventHeight: 50,
        nowHeight: 22, gapHeight: 35, endHeight: 41, emptyHeight: 71 })

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }
    function day(month, date) { return rows.dayNumber(new Date(2026, month, date, 12)) }
    function key(month, date) { return rows.keyOfDay(day(month, date)) }
    function chunk(month, date, days, events) {
        return { start: day(month, date), end: day(month, date) + days,
            data: { events: events ?? [] } }
    }
    function event(key, title, allDay, dayOffset, startMinute = 0, span = 1) {
        return { key: key, title: title, allDay: allDay, day: dayOffset,
            startMinute: startMinute, endMinute: startMinute + 60, span: span,
            startDate: "2026-11-12", endDate: "2026-11-12" }
    }
    function build(chunks, options = {}) {
        const start = options.loadedStart ?? day(10, 9)
        const end = options.loadedEnd ?? day(10, 16)
        return rows.build({
            chunks: chunks,
            loadedStart: start,
            loadedEnd: end,
            windowStart: options.windowStart ?? start,
            windowEnd: options.windowEnd ?? end,
            todayNumber: options.todayNumber ?? test.today,
            nowMinute: options.nowMinute ?? 570,
            matches: options.matches ?? null,
            heights: test.heights
        })
    }
    function titles(built, dayNumber) {
        return built.rows.filter(r => r.day === dayNumber && r.kind === "event")
            .map(r => r.occurrence.title)
    }
    function kinds(built, dayNumber) {
        return built.rows.filter(r => r.day === dayNumber && r.kind !== "end").map(r => r.kind)
    }

    Component.onCompleted: {
        // Order: all-day first by title, then by start, the now line before the first later
        // timed event; a day with only all-day events keeps the now line last.
        const order = build({
            [key(10, 12)]: chunk(10, 12, 1, [
                event("e:late", "Late", false, 0, 600),
                event("e:trip", "Trip", true, 0),
                event("e:early", "Early", false, 0, 540),
                event("e:birthday", "Birthday", true, 0)
            ])
        }, { loadedStart: day(10, 12), loadedEnd: day(10, 13), nowMinute: 570 })
        check(JSON.stringify(titles(order, today)) === JSON.stringify(["Birthday", "Trip", "Early", "Late"]),
            "all-day first and then by start: " + JSON.stringify(titles(order, today)))
        check(JSON.stringify(kinds(order, today)) === JSON.stringify(["event", "event", "event", "now", "event"]),
            "the now line before the first later event: " + JSON.stringify(kinds(order, today)))
        check(order.rows.find(r => r.kind === "now").id === "n:" + today, "the now row id")
        const late = build({
            [key(10, 12)]: chunk(10, 12, 1, [
                event("e:early", "Early", false, 0, 540),
                event("e:late", "Late", false, 0, 600)
            ])
        }, { loadedStart: day(10, 12), loadedEnd: day(10, 13), nowMinute: 700 })
        check(JSON.stringify(kinds(late, today)) === JSON.stringify(["event", "event", "now"]),
            "the now line after all past events: " + JSON.stringify(kinds(late, today)))
        const allDayOnly = build({
            [key(10, 12)]: chunk(10, 12, 1, [event("e:trip", "Trip", true, 0)])
        }, { loadedStart: day(10, 12), loadedEnd: day(10, 13) })
        check(JSON.stringify(kinds(allDayOnly, today)) === JSON.stringify(["event", "now"]),
            "all-day only puts the now line after it: " + JSON.stringify(kinds(allDayOnly, today)))

        // A multi-day event shows on each of its days, over a chunk border too.
        const chunks = {
            [key(10, 9)]: chunk(10, 9, 7, [event("e:trip", "Trip", true, 6, 0, 1)]),
            [key(10, 16)]: chunk(10, 16, 7, [event("e:trip", "Trip", true, 0, 0, 2)])
        }
        const multi = build(chunks, { loadedStart: day(10, 9), loadedEnd: day(10, 23) })
        for (const d of [15, 16, 17]) {
            check(titles(multi, day(10, d)).includes("Trip"), "multi-day on 15-17 November, missing on " + d)
        }
        check(multi.events.filter(e => e.key === "e:trip").length === 1, "one unique occurrence for the multi-day event")
        check(!titles(multi, day(10, 14)).includes("Trip"), "not on the day before")

        // Gaps join over chunk borders into one line.
        const gaps = build({
            [key(10, 9)]: chunk(10, 9, 7),
            [key(10, 16)]: chunk(10, 16, 7)
        }, { loadedStart: day(10, 9), loadedEnd: day(10, 23),
            windowStart: day(10, 1), windowEnd: day(10, 30), todayNumber: day(10, 30) })
        check(gaps.rows.length === 1 && gaps.rows[0].kind === "gap"
            && gaps.rows[0].day === day(10, 9) && gaps.rows[0].endDay === day(10, 23)
            && gaps.rows[0].id === "g:" + day(10, 9),
            "one gap across the chunks: " + JSON.stringify(gaps.rows.map(r => [r.kind, r.day, r.endDay])))

        // Today is there even when empty, with header and "No events" room, and gaps stop at it.
        const emptyToday = build({
            [key(10, 9)]: chunk(10, 9, 14)
        }, { loadedStart: day(10, 9), loadedEnd: day(10, 23) })
        const todayRow = emptyToday.rows.find(r => r.day === today)
        check(todayRow?.kind === "empty" && todayRow.header && todayRow.firstRow && todayRow.lastRow,
            "today empty row: " + JSON.stringify(todayRow))
        check(todayRow.rowHeight === 71 + 1, "today empty height with its border: " + todayRow.rowHeight)
        const before = emptyToday.rows.find(r => r.kind === "gap" && r.endDay === today)
        const after = emptyToday.rows.find(r => r.kind === "gap" && r.day === today + 1)
        check(before?.day === day(10, 9) && after?.endDay === day(10, 23),
            "gaps around today: " + JSON.stringify(emptyToday.rows.map(r => [r.kind, r.day, r.endDay])))

        // The gap line carries the month outside the current month and the year outside the
        // current year, in one complete sentence.
        const nov = test.today
        check(rows.gapText(day(10, 16), day(10, 18), nov) === "Nothing on Monday 16 and Tuesday 17",
            "current month: " + rows.gapText(day(10, 16), day(10, 18), nov))
        check(rows.gapText(day(11, 16), day(11, 18), nov) === "Nothing on Wed 16 Dec and Thu 17 Dec",
            "another month: " + rows.gapText(day(11, 16), day(11, 18), nov))
        check(rows.gapText(day(10, 30), day(11, 3), nov) === "Nothing on Mon 30 Nov to Wed 2 Dec",
            "crossing a month: " + rows.gapText(day(10, 30), day(11, 3), nov))
        const dec31 = day(11, 31), jan2 = rows.dayNumber(new Date(2027, 0, 2, 12))
        check(rows.gapText(dec31, jan2, nov) === "Nothing on Thu 31 Dec and Fri 1 Jan 2027",
            "crossing a year: " + rows.gapText(dec31, jan2, nov))
        const day1 = rows.gapText(jan2 - 1, jan2, nov)
        check(day1 === "Nothing on Friday 1 January 2027", "single date in another year: " + day1)

        // Both ends of the synced window have their line; a range that does not touch an end
        // has none.
        const windowStart = day(10, 9), windowEnd = day(10, 23)
        const ends = build({
            [key(10, 9)]: chunk(10, 9, 14, [event("e:a", "A", false, 0, 600)])
        }, { loadedStart: windowStart, loadedEnd: windowEnd, windowStart: windowStart, windowEnd: windowEnd })
        check(ends.rows[0].kind === "end" && ends.rows[0].endKind === "start" && ends.rows[0].id === "x:start",
            "the start line: " + JSON.stringify(ends.rows[0]))
        const last = ends.rows[ends.rows.length - 1]
        check(last.kind === "end" && last.endKind === "end" && last.id === "x:end",
            "the end line: " + JSON.stringify(last))
        check(ends.rows.filter(r => r.kind === "end").length === 2, "one line at each end")
        const inner = build({
            [key(10, 10)]: chunk(10, 10, 1, [event("e:a", "A", false, 0, 600)])
        }, { loadedStart: day(10, 10), loadedEnd: day(10, 11),
            windowStart: windowStart, windowEnd: windowEnd })
        check(inner.rows.every(r => r.kind !== "end"), "no end line inside the window")

        // The chunk needs: a view at the top of a short loaded range of empty days wants one
        // chunk on each side, and none once the window ends are reached.
        const gapChunks = {
            [key(9, 29)]: chunk(9, 29, 28)
        }
        const gapBuilt = build(gapChunks, { loadedStart: day(9, 29), loadedEnd: day(10, 26),
            windowStart: day(9, 1), windowEnd: day(11, 24), todayNumber: day(10, 12) })
        const need = rows.chunksNeeded({
            contentY: 0, height: 700, rows: gapBuilt.rows, prefix: gapBuilt.prefix,
            loadedStart: day(9, 29), loadedEnd: day(10, 26),
            windowStart: day(9, 1), windowEnd: day(11, 24), chunkDays: 28
        })
        check(need.earlier?.start === day(9, 1) && need.earlier?.end === day(9, 29),
            "one earlier chunk: " + JSON.stringify(need.earlier))
        check(need.later?.start === day(10, 26) && need.later?.end === day(10, 54),
            "one later chunk: " + JSON.stringify(need.later))
        const full = build(gapChunks, { loadedStart: day(9, 1), loadedEnd: day(11, 24),
            windowStart: day(9, 1), windowEnd: day(11, 24), todayNumber: day(10, 12) })
        const none = rows.chunksNeeded({
            contentY: 0, height: 700, rows: full.rows, prefix: full.prefix,
            loadedStart: day(9, 1), loadedEnd: day(11, 24),
            windowStart: day(9, 1), windowEnd: day(11, 24), chunkDays: 28
        })
        check(none.earlier === null && none.later === null, "nothing at the window ends")

        // An anchor survives a gap merged by an earlier empty chunk: the row that holds the old
        // gap's first day is found again.
        const beforeMerge = build({
            [key(10, 9)]: chunk(10, 9, 7)
        }, { loadedStart: day(10, 9), loadedEnd: day(10, 16),
            windowStart: day(10, 1), windowEnd: day(10, 30), todayNumber: day(10, 30) })
        const anchor = rows.anchorAt(beforeMerge.rows, beforeMerge.prefix, 0)
        const afterMerge = build({
            [key(10, 2)]: chunk(10, 2, 7),
            [key(10, 9)]: chunk(10, 9, 7)
        }, { loadedStart: day(10, 2), loadedEnd: day(10, 16),
            windowStart: day(10, 1), windowEnd: day(10, 30), todayNumber: day(10, 30) })
        check(rows.findAnchor(afterMerge.rows, anchor) === 0
            && afterMerge.rows[0].day === day(10, 2), "the merged gap keeps the anchor row")
    }
}
