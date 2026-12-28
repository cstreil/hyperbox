import QtQuick
import Hyperbox.Ui

// Pure row logic of the Agenda list: dates, the rows of loaded chunks with their heights and
// prefix sums, anchors, chunk needs and the gap line copy. tst_CalendarAgendaRows checks it.
QtObject {
    id: rows

    function dayNumber(value) { return Date.UTC(value.getFullYear(), value.getMonth(), value.getDate()) / 86400000 }
    function dateOfDay(number) {
        const d = new Date(1970, 0, 1, 12)
        d.setDate(d.getDate() + number)
        return d
    }
    function keyOfDay(number) { return Qt.formatDate(dateOfDay(number), "yyyy-MM-dd") }
    function parseDayKey(text) {
        const p = String(text ?? "").split("-").map(Number)
        return Date.UTC(p[0], p[1] - 1, p[2]) / 86400000
    }
    function hiddenJson(value) { return JSON.stringify(value ?? []) }
    function chunkPlan(start, end, chunkDays) {
        const plan = []
        for (let at = start; at < end; at += chunkDays) plan.push([at, Math.min(end, at + chunkDays)])
        return plan
    }
    function compareEvents(a, b) {
        return Number(b.allDay) - Number(a.allDay) || a.startMinute - b.startMinute
            || String(a.title ?? "").localeCompare(String(b.title ?? ""))
    }
    function slotId(row) {
        return row.kind === "event" ? "e:" + row.occurrence.key + ":" + row.day
            : row.kind === "now" ? "n:" + row.day : row.kind === "empty" ? "d:" + row.day
            : row.kind === "gap" ? "g:" + row.day : "x:" + row.endKind
    }

    function build(input) {
        const chunks = input.chunks ?? {}
        const loadedStart = input.loadedStart, loadedEnd = input.loadedEnd
        const windowStart = input.windowStart, windowEnd = input.windowEnd
        const todayNumber = input.todayNumber, nowMinute = input.nowMinute ?? 0
        const matches = input.matches ?? (() => true)
        const h = input.heights ?? {}
        const sectionPad = h.sectionPad ?? 12, headerHeight = h.headerHeight ?? 47
        const eventHeight = h.eventHeight ?? 50, nowHeight = h.nowHeight ?? 22
        const gapHeight = h.gapHeight ?? 35, endHeight = h.endHeight ?? 41
        const emptyHeight = h.emptyHeight ?? (2 * sectionPad + headerHeight)
        const dayEvents = {}, counts = {}, occurrences = {}
        for (const sk in chunks) {
            const chunk = chunks[sk]
            const list = chunk?.data?.events ?? []
            for (let i = 0; i < list.length; ++i) {
                const e = list[i]
                if (!matches(e)) continue
                if (!occurrences[e.key]) occurrences[e.key] = e
                const span = Math.max(1, e.span ?? 1)
                for (let offset = e.day; offset < e.day + span; ++offset) {
                    const day = chunk.start + offset
                    if (day < loadedStart || day >= loadedEnd) continue
                    if (!dayEvents[day]) dayEvents[day] = []
                    dayEvents[day].push(e)
                    counts[day] = (counts[day] ?? 0) + 1
                }
            }
        }
        for (const day in dayEvents) dayEvents[day].sort(compareEvents)
        const out = []
        const endRow = (kind, day, sep, height) => ({ id: "x:" + kind, kind: "end", day: day,
            endDay: day, occurrence: null, header: false, firstRow: false, lastRow: false,
            separator: sep, rowHeight: height + (sep ? 1 : 0), endKind: kind })
        if (loadedEnd > loadedStart) {
            if (loadedStart <= windowStart) out.push(endRow("start", windowStart, false, endHeight))
            let day = loadedStart
            while (day < loadedEnd) {
                const evs = dayEvents[day] ?? []
                const isToday = day === todayNumber
                if (evs.length === 0 && !isToday) {
                    let end = day + 1
                    while (end < loadedEnd && end !== todayNumber && !(dayEvents[end]?.length)) ++end
                    const sep = out.length > 0
                    out.push({ id: "g:" + day, kind: "gap", day: day, endDay: end, occurrence: null,
                        header: false, firstRow: false, lastRow: false, separator: sep,
                        rowHeight: gapHeight + (sep ? 1 : 0), endKind: "" })
                    day = end
                    continue
                }
                if (evs.length === 0) {
                    const sep = out.length > 0
                    out.push({ id: "d:" + day, kind: "empty", day: day, endDay: day + 1,
                        occurrence: null, header: true, firstRow: true, lastRow: true,
                        separator: sep, rowHeight: emptyHeight + (sep ? 1 : 0), endKind: "" })
                    ++day
                    continue
                }
                const section = []
                let nowPlaced = false
                for (let i = 0; i < evs.length; ++i) {
                    const e = evs[i]
                    if (isToday && !nowPlaced && !e.allDay && e.startMinute > nowMinute) {
                        section.push({ kind: "now", occurrence: null })
                        nowPlaced = true
                    }
                    section.push({ kind: "event", occurrence: e })
                }
                if (isToday && !nowPlaced) section.push({ kind: "now", occurrence: null })
                const sh = section.map(r => r.kind === "now" ? nowHeight : eventHeight)
                const contentSum = sh.reduce((sum, v) => sum + v, 0)
                const sep = out.length > 0, extra = Math.max(0, headerHeight - contentSum)
                for (let i = 0; i < section.length; ++i) {
                    const first = i === 0, last = i === section.length - 1
                    const row = { kind: section[i].kind, day: day, endDay: day + 1,
                        occurrence: section[i].occurrence ?? null, header: first, firstRow: first,
                        lastRow: last, separator: first && sep, endKind: "",
                        rowHeight: sh[i] + (first ? sectionPad : 0) + (last ? sectionPad : 0)
                            + (first && sep ? 1 : 0) + (last ? extra : 0) }
                    row.id = slotId(row)
                    out.push(row)
                }
                ++day
            }
            if (loadedEnd >= windowEnd) out.push(endRow("end", loadedEnd, out.length > 0, endHeight))
        }
        const prefix = computePrefix(out)
        return { rows: out, prefix: prefix, totalHeight: prefix[out.length], counts: counts,
            events: Object.values(occurrences) }
    }
    function computePrefix(list) {
        const out = [0]
        for (let i = 0; i < list.length; ++i) out.push(out[i] + list[i].rowHeight)
        return out
    }
    function rowIndexAt(prefix, y) {
        const n = prefix.length - 1
        if (n <= 0) return -1
        if (y <= 0) return 0
        if (y >= prefix[n]) return n - 1
        let lo = 0, hi = n - 1
        while (lo <= hi) {
            const mid = (lo + hi) >> 1
            if (prefix[mid + 1] <= y) lo = mid + 1
            else if (prefix[mid] > y) hi = mid - 1
            else return mid
        }
        return Math.max(0, Math.min(n - 1, lo))
    }
    function rowIndexForDay(list, day) {
        for (let i = 0; i < list.length; ++i) {
            const row = list[i]
            if (row.kind === "end") continue
            if (row.kind === "gap" ? (day >= row.day && day < row.endDay) : row.day === day) return i
        }
        return -1
    }
    function anchorAt(list, prefix, contentY) {
        const idx = rowIndexAt(prefix, contentY)
        if (idx < 0 || idx >= list.length) return null
        const row = list[idx]
        return { id: row.id, kind: row.kind, day: row.day, endKind: row.endKind ?? "",
            offset: contentY - prefix[idx] }
    }
    function findAnchor(list, anchor) {
        if (!anchor || !list.length) return -1
        let i = list.findIndex(r => r.id === anchor.id)
        if (i >= 0) return i
        if (anchor.kind === "end") {
            i = list.findIndex(r => r.kind === "end" && r.endKind === anchor.endKind)
            if (i >= 0) return i
        }
        for (let j = 0; j < list.length; ++j) {
            const row = list[j]
            if (row.kind === "end") continue
            if (row.kind === "gap" ? (anchor.day >= row.day && anchor.day < row.endDay)
                : row.day === anchor.day) return j
        }
        let closest = -1, distance = Infinity
        for (let j = 0; j < list.length; ++j) {
            const row = list[j]
            if (row.kind === "end") continue
            const d = anchor.day < row.day ? row.day - anchor.day
                : anchor.day >= row.endDay ? anchor.day - row.endDay + 1 : 0
            if (d < distance) { distance = d; closest = j }
        }
        return closest >= 0 ? closest : list.length - 1
    }
    function dayAtY(list, prefix, y, top) {
        const idx = rowIndexAt(prefix, y)
        if (idx < 0 || idx >= list.length) return 0
        const row = list[idx]
        if (row.kind === "gap") return top ? row.day : row.endDay - 1
        if (row.kind === "end") return row.endKind === "start" ? row.day : row.day - 1
        return row.day
    }
    function chunksNeeded(input) {
        const loadedStart = input.loadedStart, loadedEnd = input.loadedEnd
        const list = input.rows ?? [], prefix = input.prefix ?? []
        if (!(loadedEnd > loadedStart) || !list.length) return { earlier: null, later: null }
        const windowStart = input.windowStart ?? loadedStart, windowEnd = input.windowEnd ?? loadedEnd
        const chunk = input.chunkDays ?? 28, total = prefix[list.length]
        const height = Math.max(0, input.height ?? 0), contentY = input.contentY ?? 0
        const topY = Math.max(0, Math.min(Math.max(0, total - 0.001), contentY))
        const bottomY = Math.max(0, Math.min(Math.max(0, total - 0.001), contentY + height))
        const top = dayAtY(list, prefix, topY, true)
        const bottom = contentY + height >= total - 0.01 ? loadedEnd - 1
            : dayAtY(list, prefix, bottomY, false)
        return {
            earlier: loadedStart > windowStart && Math.max(windowStart, top - chunk) < loadedStart
                ? { start: Math.max(windowStart, loadedStart - chunk), end: loadedStart } : null,
            later: loadedEnd < windowEnd && Math.min(windowEnd, bottom + 1 + chunk) > loadedEnd
                ? { start: loadedEnd, end: Math.min(windowEnd, loadedEnd + chunk) } : null
        }
    }
    function maxRowsInWindow(list, prefix, span) {
        if (!list.length) return 1
        let best = 1, lo = 0
        for (let hi = 0; hi < list.length; ++hi) {
            while (lo <= hi && prefix[hi + 1] - prefix[lo] > span) ++lo
            if (hi - lo + 1 > best) best = hi - lo + 1
        }
        return best
    }
    function gapText(startDay, endDay, todayDay) {
        const count = endDay - startDay
        if (count <= 0) return ""
        const first = dateOfDay(startDay), last = dateOfDay(endDay - 1), today = dateOfDay(todayDay)
        const sameMonth = first.getFullYear() === last.getFullYear() && first.getMonth() === last.getMonth()
        const currentMonth = sameMonth && first.getFullYear() === today.getFullYear()
            && first.getMonth() === today.getMonth()
        const withMonth = !currentMonth
        // Two dates with months only fit on the line with short names.
        const short = withMonth && count > 1
        const finished = date => {
            let text = Format.locale.dayName(date.getDay(), short ? Locale.ShortFormat : Locale.LongFormat)
                + " " + date.getDate()
            if (withMonth) text += " " + Format.locale.toString(date, short ? "MMM" : "MMMM")
            if (date.getFullYear() !== today.getFullYear()) text += " " + date.getFullYear()
            return text
        }
        if (count === 1) return qsTr("Nothing on %1").arg(finished(first))
        if (count === 2) return qsTr("Nothing on %1 and %2").arg(finished(first)).arg(finished(last))
        return qsTr("Nothing on %1 to %2").arg(finished(first)).arg(finished(last))
    }
}
