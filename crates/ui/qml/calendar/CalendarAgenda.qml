import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import Hyperbox.Ui

// The Agenda list: days with events under each other, today at the top when it opens, runs of
// empty days as one quiet line, a sticky day header and a now line among today's events. Days load
// in chunks around the days in view, up to the ends of the engine's synced window.
// CalendarAgendaRows computes exact rows, heights and prefix sums; a Flickable holds them at those
// positions and a fixed pool of CalendarAgendaSlot items is handed rows by index modulo the pool
// size while scrolling. No estimated heights and no settling timers.
Item {
    id: agenda
    required property var model
    required property date today
    required property double clockMs
    required property int nowMinute
    required property string nowText
    required property string scope
    required property var hidden
    required property string searchText
    required property var matches
    required property var paletteData
    required property string selectedKey
    required property int firstDay
    property var timeText: occurrence => ""
    property var bookedFor: occurrence => null
    property bool compact: false
    property int selectedDay: 0
    readonly property var selectedOccurrence: {
        revision; selectedKey; selectedDay
        if (!selectedKey || !eventRows.length) return null
        let entry = eventRows.find(r => r.occurrence.key === selectedKey && r.day === selectedDay)
        if (!entry) entry = eventRows.find(r => r.occurrence.key === selectedKey)
        return entry ? entry.occurrence : null
    }
    property var events: []
    readonly property bool ready: loadedEnd > loadedStart
    property bool opened: false
    property date topDate: today
    readonly property date monthStart: new Date(topDate.getFullYear(), topDate.getMonth(), 1, 12)
    readonly property date monthGridStart: new Date(monthStart.getFullYear(), monthStart.getMonth(),
        monthStart.getDate() - ((monthStart.getDay() - firstDay + 7) % 7), 12)
    readonly property var busyDays: {
        revision; topDate; firstDay
        const start = dayNumber(monthGridStart), out = []
        for (let i = 0; i < 42; ++i) out.push(counts[start + i] ?? 0)
        return out
    }
    property int stickyDay: 0
    property real stickyY: 0
    property var rows: []
    property var prefix: [0]
    property real totalHeight: 0
    property var eventRows: []
    property var counts: ({})
    property int revision: 0
    readonly property int todayNumber: dayNumber(today)
    readonly property int chunkDays: 28
    readonly property int edgePad: 14
    readonly property int windowSpan: 56
    property int windowStart: 0
    property int windowEnd: 0
    property int loadedStart: 0
    property int loadedEnd: 0
    property var chunks: ({})
    property var loadingChunks: ({})
    property var nextChunks: ({})
    property bool nextActive: false
    property int nextStart: 0
    property int nextEnd: 0
    property int nextTarget: 0
    property int nextExpected: 0
    // The row the scroll rests on after a jump to a day (a gap day keeps its day at the top).
    property int pinnedDay: 0
    property bool pendingOpenSelect: false
    property string pendingSelectKey: ""
    property int pendingSelectDay: 0
    // While rows change, contentY moves with them; the scroll handler must not treat it as a
    // person's scroll.
    property bool suppressScroll: false
    property bool committing: false
    property bool evaluating: false
    property bool evaluateAgain: false
    property real tailExtra: 0
    property var slots: []

    signal selectionRequested(var occurrence)
    signal selectionCleared()
    signal rowClicked(Item anchor, var occurrence, var point)
    signal rowActivated(Item anchor, var occurrence)
    signal menuRequested(Item anchor, var occurrence, var point)
    signal deleteRequested(Item anchor, var occurrence)

    readonly property int listBottomPad: 24
    readonly property int sectionPad: 12
    readonly property int listLeft: compact ? 32 : 20
    readonly property int listRight: compact ? 24 : 8
    readonly property int headerWidth: compact ? 112 : 72
    readonly property int headerPadTop: 5
    readonly property int numberSize: 22
    readonly property int numberLine: 26
    readonly property real headerHeight: headerPadTop + Theme.px(numberLine) + Theme.text.caption.lineHeight
    // .e: padding 7px 12px with two 13 px lines; .one .e: padding 8px 12px, one line.
    readonly property real eventHeight: compact ? Theme.text.row.lineHeight + 2 * 8
        : 2 * Theme.text.row.lineHeight + 2 * 7
    readonly property real nowHeight: Theme.text.axis.lineHeight + 2 * 4
    readonly property real gapHeight: Theme.text.caption.lineHeight + 2 * 9 + 1
    readonly property real endHeight: Theme.text.caption.lineHeight + 2 * 12 + 1
    readonly property real emptyHeight: 2 * sectionPad + Math.max(headerHeight, Theme.text.caption.lineHeight)
    readonly property var rowHeights: ({ sectionPad: sectionPad, headerHeight: headerHeight,
        eventHeight: eventHeight, nowHeight: nowHeight, gapHeight: gapHeight, endHeight: endHeight,
        emptyHeight: emptyHeight })

    function dayNumber(value) { return rowsLogic.dayNumber(value) }
    function dateOfDay(number) { return rowsLogic.dateOfDay(number) }
    function keyOfDay(number) { return rowsLogic.keyOfDay(number) }
    function parseDayKey(text) { return rowsLogic.parseDayKey(text) }
    function gapText(startDay, endDay) { return rowsLogic.gapText(startDay, endDay, todayNumber) }
    function hiddenJson() { return rowsLogic.hiddenJson(hidden) }

    function ensureWindow() {
        if (windowEnd > windowStart) return
        let text = ""
        if (typeof model.agendaWindow === "function") {
            try { text = model.agendaWindow() ?? "" } catch (e) { text = "" }
        }
        const parts = String(text).trim().split(/\s+/)
        if (parts.length === 2 && /^\d{4}-\d{2}-\d{2}$/.test(parts[0]) && /^\d{4}-\d{2}-\d{2}$/.test(parts[1])) {
            windowStart = parseDayKey(parts[0]); windowEnd = parseDayKey(parts[1])
        } else {
            const first = new Date(today.getFullYear(), today.getMonth(), 1, 12)
            windowStart = dayNumber(new Date(first.getFullYear(), first.getMonth() - 12, 1, 12))
            windowEnd = dayNumber(new Date(first.getFullYear(), first.getMonth() + 25, 1, 12))
        }
    }

    // --- Chunks ---
    function requestChunk(start, end, into, force = false) {
        if (end <= start) return
        const sk = keyOfDay(start), days = end - start, mode = "agenda:" + days
        const pk = sk + "|" + mode + "|" + into, target = into === "next" ? nextChunks : chunks
        if (!force && target[sk] && target[sk].end === end) return
        const hiddenText = hiddenJson(), existing = loadingChunks[pk]
        if (!force && existing && existing.start === start && existing.end === end
            && existing.scope === scope && existing.hidden === hiddenText) return
        const entry = { start: start, end: end, sk: sk, days: days, mode: mode,
            scope: scope, hidden: hiddenText, into: into, tries: 0 }
        loadingChunks[pk] = entry
        if (typeof model.prefetch === "function") model.prefetch(sk, mode, entry.scope, entry.hidden)
        else Qt.callLater(() => agenda.deliverChunk(pk, { startDate: sk, events: [] }))
    }
    function onRangeReady(start, mode) {
        if (!String(mode).startsWith("agenda:")) return
        const marks = []
        for (const pk in loadingChunks)
            if (loadingChunks[pk].sk === start && loadingChunks[pk].mode === mode) marks.push(pk)
        for (const pk of marks) {
            const entry = loadingChunks[pk]
            if (!entry) continue
            let json = ""
            if (typeof model.cachedRange === "function") {
                try { json = model.cachedRange(start, mode, entry.scope, entry.hidden) ?? "" } catch (e) { json = "" }
            }
            if (!json) {
                // A write since the layout made it stale, or a request still in flight: ask again.
                if (entry.tries < 6 && typeof model.prefetch === "function") {
                    entry.tries++
                    Qt.callLater(() => {
                        if (agenda.loadingChunks[pk] === entry)
                            model.prefetch(entry.sk, entry.mode, entry.scope, entry.hidden)
                    })
                } else delete loadingChunks[pk]
                continue
            }
            let data = null
            try { data = JSON.parse(json) } catch (e) { data = null }
            if (!data || (data.startDate && data.startDate !== start)) { delete loadingChunks[pk]; continue }
            agenda.deliverChunk(pk, data)
        }
    }
    function deliverChunk(pk, data) {
        const entry = loadingChunks[pk]
        if (!entry) return
        delete loadingChunks[pk]
        if (!data) return
        if (entry.into === "next") {
            if (!nextActive) return
            nextChunks[entry.sk] = { start: entry.start, end: entry.end, data: data }
            if (Object.keys(nextChunks).length >= nextExpected) commitNextWindow()
            return
        }
        if (nextActive) return
        chunks[entry.sk] = { start: entry.start, end: entry.end, data: data }
        if (!(loadedEnd > loadedStart)) { loadedStart = entry.start; loadedEnd = entry.end }
        else if (entry.end === loadedStart) loadedStart = entry.start
        else if (entry.start === loadedEnd) loadedEnd = entry.end
        else {
            if (entry.start < loadedStart && entry.end >= loadedStart) loadedStart = entry.start
            if (entry.end > loadedEnd && entry.start <= loadedEnd) loadedEnd = entry.end
        }
        rebuildRows(true)
    }
    function reload() {
        if (!ready || nextActive) return
        loadingChunks = ({})
        const keys = Object.keys(chunks)
        for (const sk of keys) requestChunk(chunks[sk].start, chunks[sk].end, "current", true)
    }
    function evaluateChunks() {
        if (!ready || nextActive || committing) return
        if (evaluating) { evaluateAgain = true; return }
        evaluating = true
        const need = rowsLogic.chunksNeeded({
            contentY: list.contentY, height: list.height, rows: rows, prefix: prefix,
            loadedStart: loadedStart, loadedEnd: loadedEnd, windowStart: windowStart,
            windowEnd: windowEnd, chunkDays: chunkDays
        })
        if (need.earlier) requestChunk(need.earlier.start, need.earlier.end, "current")
        if (need.later) requestChunk(need.later.start, need.later.end, "current")
        evaluating = false
        if (evaluateAgain) { evaluateAgain = false; Qt.callLater(agenda.evaluateChunks) }
    }

    // --- Far jumps ---
    function startNextWindow(target) {
        ensureWindow()
        if (target < windowStart || target >= windowEnd) return
        const wanted = Math.max(windowStart, Math.min(target - edgePad, windowEnd - windowSpan))
        const start = Math.max(windowStart, Math.min(wanted, windowEnd - 1))
        const end = Math.min(windowEnd, Math.max(start + windowSpan, Math.min(target + 1, windowEnd)))
        loadingChunks = ({}); nextChunks = ({})
        nextStart = start; nextEnd = end; nextTarget = target; nextActive = true
        const plan = rowsLogic.chunkPlan(start, end, chunkDays)
        nextExpected = plan.length
        if (nextExpected === 0) { commitNextWindow(); return }
        for (const pair of plan) requestChunk(pair[0], pair[1], "next", true)
    }
    function commitNextWindow() {
        const target = nextTarget, select = pendingOpenSelect
        nextActive = false
        chunks = nextChunks; nextChunks = ({})
        loadedStart = nextStart; loadedEnd = nextEnd
        pendingOpenSelect = false
        committing = true
        rebuildRows(false)
        opened = true
        pinnedDay = target
        const d = dateOfDay(target)
        if (topDate.getTime() !== d.getTime()) topDate = d
        const idx = rowsLogic.rowIndexForDay(rows, target)
        suppressScroll = true
        if (idx >= 0) {
            tailExtra = Math.max(0, prefix[idx] - Math.max(0, totalHeight - list.height))
            list.contentHeight = totalHeight + tailExtra
            list.contentY = prefix[idx]
        } else {
            tailExtra = 0
            list.contentHeight = totalHeight
            list.contentY = 0
        }
        suppressScroll = false
        committing = false
        syncPool(); updateSticky(); updateTopFromScroll()
        if (pendingSelectKey !== "") {
            const key = pendingSelectKey, day = pendingSelectDay
            pendingSelectKey = ""; pendingSelectDay = 0
            selectKey(key, day)
        } else if (select) selectDefaultSelection()
        evaluateChunks()
    }
    function openAt(date, selectDefault = false) {
        ensureWindow()
        const target = dayNumber(date)
        if (target < windowStart || target >= windowEnd) return
        pendingSelectKey = ""
        if (!nextActive && ready && target >= loadedStart && target < loadedEnd) {
            pendingOpenSelect = false
            scrollToDayNumber(target)
            if (selectDefault) selectDefaultSelection()
            return
        }
        pendingOpenSelect = selectDefault
        if (nextActive && target >= nextStart && target < nextEnd) { nextTarget = target; return }
        startNextWindow(target)
    }
    function scrollToDay(date) {
        ensureWindow()
        const target = dayNumber(date)
        if (target < windowStart || target >= windowEnd) return
        pendingSelectKey = ""
        if (!nextActive && ready && target >= loadedStart && target < loadedEnd) {
            pendingOpenSelect = false
            scrollToDayNumber(target)
            return
        }
        pendingOpenSelect = false
        if (nextActive && target >= nextStart && target < nextEnd) { nextTarget = target; return }
        startNextWindow(target)
    }
    function scrollByDays(days) {
        ensureWindow()
        const base = nextActive ? nextTarget : dayNumber(topDate), target = base + days
        if (target < windowStart || target >= windowEnd) return
        pendingSelectKey = ""
        if (!nextActive && ready && target >= loadedStart && target < loadedEnd) {
            pendingOpenSelect = false
            scrollToDayNumber(target)
            return
        }
        pendingOpenSelect = false
        if (nextActive && target >= nextStart && target < nextEnd) { nextTarget = target; return }
        startNextWindow(target)
    }
    function scrollToDayNumber(target) {
        if (!ready || !rows.length) return false
        if (target < loadedStart || target >= loadedEnd) return false
        const idx = rowsLogic.rowIndexForDay(rows, target)
        if (idx < 0) return false
        const d = dateOfDay(target)
        if (topDate.getTime() !== d.getTime()) topDate = d
        pinnedDay = target
        tailExtra = Math.max(0, prefix[idx] - Math.max(0, totalHeight - list.height))
        suppressScroll = true
        list.contentHeight = totalHeight + tailExtra
        list.contentY = prefix[idx]
        suppressScroll = false
        syncPool(); updateSticky(); updateTopFromScroll(); evaluateChunks()
        return true
    }

    // --- Rows ---
    function rebuildRows(keepAnchor) {
        const oldEventRows = eventRows.map(r => ({ key: r.occurrence.key, day: r.day }))
        const oldSelectedKey = selectedKey
        let oldSelectedAt = -1
        if (oldSelectedKey) {
            oldSelectedAt = oldEventRows.findIndex(r => r.key === oldSelectedKey && r.day === selectedDay)
            if (oldSelectedAt < 0) oldSelectedAt = oldEventRows.findIndex(r => r.key === oldSelectedKey)
        }
        let anchor = null
        if (keepAnchor && rows.length && list.height > 0)
            anchor = rowsLogic.anchorAt(rows, prefix, list.contentY)
        const built = rowsLogic.build({
            chunks: chunks, loadedStart: loadedStart, loadedEnd: loadedEnd,
            windowStart: windowStart, windowEnd: windowEnd, todayNumber: todayNumber,
            nowMinute: nowMinute, matches: matches, heights: rowHeights
        })
        suppressScroll = true
        rows = built.rows; prefix = built.prefix; totalHeight = built.totalHeight
        counts = built.counts; events = built.events
        const newEventRows = []
        for (let i = 0; i < rows.length; ++i)
            if (rows[i].kind === "event")
                newEventRows.push({ row: i, day: rows[i].day, occurrence: rows[i].occurrence })
        eventRows = newEventRows
        list.contentHeight = totalHeight
        if (anchor) {
            const idx = rowsLogic.findAnchor(rows, anchor)
            if (idx >= 0) {
                const maxY = Math.max(0, totalHeight - list.height)
                list.contentY = Math.max(0, Math.min(maxY, prefix[idx] + anchor.offset))
            }
        }
        // A jump to a day near the loaded end waited at the clamp for later chunks; once they
        // arrive the day itself can sit at the top, as the title and mini month already say.
        if (pinnedDay) {
            const idx = rowsLogic.rowIndexForDay(rows, pinnedDay)
            if (idx >= 0) {
                tailExtra = Math.max(0, prefix[idx] - Math.max(0, totalHeight - list.height))
                list.contentHeight = totalHeight + tailExtra
                list.contentY = prefix[idx]
            }
        } else if (tailExtra > 0) {
            tailExtra = 0
            list.contentHeight = totalHeight
        }
        suppressScroll = false
        ensurePool(); syncPool(); updateSticky(); updateTopFromScroll()
        reconcileSelection(oldEventRows, oldSelectedAt, oldSelectedKey)
        revision++
        if (!committing) evaluateChunks()
    }
    function reconcileSelection(oldEventRows, oldSelectedAt, oldSelectedKey) {
        const keyNow = selectedKey
        if (!keyNow) return
        const found = eventRows.find(r => r.occurrence.key === keyNow)
        if (found) {
            if (!eventRows.some(r => r.occurrence.key === keyNow && r.day === selectedDay))
                selectedDay = found.day
            return
        }
        // The event left (deleted, moved away, hidden or out of the filter): the next one.
        const present = key => eventRows.some(r => r.occurrence.key === key)
        let next = null
        if (oldSelectedAt >= 0) {
            for (let i = oldSelectedAt + 1; i < oldEventRows.length && !next; ++i)
                if (present(oldEventRows[i].key)) next = oldEventRows[i]
            for (let i = oldSelectedAt - 1; i >= 0 && !next; --i)
                if (present(oldEventRows[i].key)) next = oldEventRows[i]
        }
        if (!next && eventRows.length) next = eventRows[0]
        if (next) {
            const row = eventRows.find(r => r.occurrence.key === next.key && r.day === next.day)
                ?? eventRows.find(r => r.occurrence.key === next.key) ?? eventRows[0]
            selectedDay = row.day
            selectionRequested(row.occurrence)
        } else { selectedDay = 0; selectionCleared() }
    }

    // --- Drawing: the pool and the scroll position ---
    function ensurePool() {
        if (!list || list.height <= 0 || !rows.length) return
        const margin = Math.max(320, list.height * 0.5)
        const needed = rowsLogic.maxRowsInWindow(rows, prefix, list.height + 2 * margin) + 4
        if (needed <= slots.length) return
        const parent = list.contentItem
        for (let i = slots.length; i < needed; ++i) {
            const slot = slotComponent.createObject(parent, { agenda: agenda, slotIndex: i })
            if (!slot) break
            slots.push(slot)
        }
    }
    function syncPool() {
        if (!rows.length || list.height <= 0 || list.width <= 0) {
            for (const slot of slots) if (slot.row !== null) { slot.rowIndex = -1; slot.row = null; slot.y = 0 }
            return
        }
        ensurePool()
        let count = slots.length
        if (count === 0) return
        const margin = Math.max(320, list.height * 0.5)
        const top = Math.max(0, list.contentY - margin), bottom = list.contentY + list.height + margin
        let lo = rowsLogic.rowIndexAt(prefix, top)
        let hi = bottom >= totalHeight ? rows.length - 1 : rowsLogic.rowIndexAt(prefix, Math.max(0, bottom))
        if (lo < 0) lo = 0
        if (hi >= rows.length) hi = rows.length - 1
        if (hi - lo + 1 > count) {
            const parent = list.contentItem, need = hi - lo + 1 + 2
            while (slots.length < need) {
                const slot = slotComponent.createObject(parent, { agenda: agenda, slotIndex: slots.length })
                if (!slot) break
                slots.push(slot)
            }
            count = slots.length
        }
        for (let i = 0; i < count; ++i) {
            const slot = slots[i], offset = ((i - lo) % count + count) % count, idx = lo + offset
            if (idx <= hi && idx < rows.length) {
                const row = rows[idx]
                if (slot.rowIndex !== idx || slot.row !== row) { slot.rowIndex = idx; slot.row = row }
                slot.y = prefix[idx]
            } else if (slot.row !== null) { slot.rowIndex = -1; slot.row = null; slot.y = 0 }
        }
    }
    function updateSticky() {
        if (!ready || !rows.length || list.height <= 0) { stickyDay = 0; return }
        const idx = rowsLogic.rowIndexAt(prefix, list.contentY + 12.5)
        if (idx < 0 || idx >= rows.length) { stickyDay = 0; return }
        const row = rows[idx]
        if (row.kind === "gap" || row.kind === "end") { stickyDay = 0; return }
        const day = row.day
        let first = idx, last = idx
        while (first > 0 && rows[first - 1].kind !== "gap" && rows[first - 1].kind !== "end"
               && rows[first - 1].day === day) --first
        while (last + 1 < rows.length && rows[last + 1].kind !== "gap"
               && rows[last + 1].kind !== "end" && rows[last + 1].day === day) ++last
        const firstY = prefix[first], sectionEnd = prefix[last + 1]
        if (firstY + (rows[first].separator ? 1 : 0) >= list.contentY) { stickyDay = 0; return }
        stickyDay = day
        stickyY = Math.min(list.contentY + 12, sectionEnd - headerHeight) - list.contentY
    }
    function updateTopFromScroll() {
        if (!rows.length) return
        if (pinnedDay) {
            const pinned = dateOfDay(pinnedDay)
            if (topDate.getTime() !== pinned.getTime()) topDate = pinned
            return
        }
        let day = dayNumber(topDate)
        const idx = rowsLogic.rowIndexAt(prefix, list.contentY + 1)
        if (idx >= 0 && idx < rows.length) {
            const row = rows[idx]
            if (row.kind === "end") day = row.endKind === "start" ? windowStart : Math.max(windowStart, windowEnd - 1)
            else day = row.day
        }
        const d = dateOfDay(day)
        if (topDate.getTime() !== d.getTime()) topDate = d
    }
    function handleScroll() {
        if (!rows.length) return
        if (tailExtra > 0 && !pinnedDay) {
            tailExtra = 0
            list.contentHeight = totalHeight
        }
        syncPool(); updateSticky(); updateTopFromScroll(); evaluateChunks()
    }

    // --- Selection and keys ---
    function isOccurrencePast(occ, day) {
        if (!occ) return false
        return occ.allDay ? day < todayNumber : occ.endMs <= clockMs
    }
    function isSelected(occ, day) {
        return !!occ && !!selectedKey && occ.key === selectedKey && (selectedDay === 0 || day === selectedDay)
    }
    function selectDefaultSelection() {
        if (!eventRows.length) { selectedDay = 0; selectionCleared(); return }
        let chosen = null
        const todayLoaded = todayNumber >= loadedStart && todayNumber < loadedEnd
        if (todayLoaded) {
            // The running or next timed event of today, then its all-day event, then the next
            // day's first timed event (an all-day event only if that day has no timed one).
            chosen = eventRows.find(r => r.day === todayNumber && !r.occurrence.allDay
                && !isOccurrencePast(r.occurrence, todayNumber)) ?? null
            if (!chosen) chosen = eventRows.find(r => r.day === todayNumber && r.occurrence.allDay
                && !isOccurrencePast(r.occurrence, todayNumber)) ?? null
            if (!chosen) {
                const later = eventRows.find(r => r.day > todayNumber) ?? null
                if (later) chosen = eventRows.find(r => r.day === later.day && !r.occurrence.allDay) ?? later
            }
        }
        if (!chosen) {
            const base = todayLoaded ? todayNumber : dayNumber(topDate)
            chosen = eventRows.find(r => r.day > base && !r.occurrence.allDay) ?? null
            if (!chosen) chosen = eventRows.find(r => r.day > base) ?? null
            if (!chosen) chosen = eventRows.find(r => r.day >= base && !isOccurrencePast(r.occurrence, r.day)) ?? null
        }
        if (!chosen) chosen = eventRows[0]
        selectedDay = chosen.day
        selectionRequested(chosen.occurrence)
    }
    function chooseRow(day, occurrence, anchor, at) {
        if (!occurrence) return
        selectedDay = day
        selectionRequested(occurrence)
        list.forceActiveFocus(Qt.MouseFocusReason)
        rowClicked(anchor, occurrence, at)
    }
    function selectedEntry() {
        if (!selectedKey) return null
        return eventRows.find(r => r.occurrence.key === selectedKey && r.day === selectedDay)
            ?? eventRows.find(r => r.occurrence.key === selectedKey) ?? null
    }
    function selectedAnchorItem() {
        const entry = selectedEntry()
        if (!entry) return agenda
        for (const slot of slots) if (slot.rowIndex === entry.row) return slot.anchorItem ?? slot
        return agenda
    }
    function ensureRowVisible(rowIndex) {
        if (rowIndex < 0 || rowIndex >= rows.length) return
        const maxY = Math.max(0, totalHeight - list.height)
        const top = prefix[rowIndex] - list.contentY, bottom = top + rows[rowIndex].rowHeight
        const topLimit = headerHeight + 20
        let y = list.contentY
        if (top < topLimit) y = Math.max(0, prefix[rowIndex] - topLimit)
        else if (bottom > list.height - 12)
            y = Math.min(maxY, prefix[rowIndex] + rows[rowIndex].rowHeight - list.height + 12)
        if (Math.abs(y - list.contentY) < 0.5) return
        pinnedDay = 0
        suppressScroll = true
        list.contentY = y
        suppressScroll = false
        handleScroll()
    }
    function moveSelection(step) {
        if (!eventRows.length) return
        const entry = selectedEntry()
        const at = entry ? eventRows.indexOf(entry) : -1
        let next = -1
        if (at < 0) next = step > 0 ? 0 : eventRows.length - 1
        else {
            const currentKey = eventRows[at].occurrence.key
            for (let i = at + step; i >= 0 && i < eventRows.length; i += step)
                if (eventRows[i].occurrence.key !== currentKey) { next = i; break }
        }
        if (next < 0) return
        const target = eventRows[next]
        selectedDay = target.day
        selectionRequested(target.occurrence)
        ensureRowVisible(target.row)
    }
    function moveToEdge(last) {
        if (!eventRows.length) return
        const target = eventRows[last ? eventRows.length - 1 : 0]
        selectedDay = target.day
        selectionRequested(target.occurrence)
        ensureRowVisible(target.row)
    }
    function canStep(step) {
        if (!eventRows.length) return false
        const entry = selectedEntry()
        if (!entry) return false
        const at = eventRows.indexOf(entry)
        if (at < 0) return false
        const key = entry.occurrence.key
        for (let i = at + step; i >= 0 && i < eventRows.length; i += step)
            if (eventRows[i].occurrence.key !== key) return true
        return false
    }
    function selectKey(key, day = 0) {
        if (!ready || nextActive) { pendingSelectKey = key; pendingSelectDay = day; return false }
        const entry = day ? eventRows.find(r => r.occurrence.key === key && r.day === day)
            : eventRows.find(r => r.occurrence.key === key)
        if (!entry) return false
        selectedDay = entry.day
        selectionRequested(entry.occurrence)
        ensureRowVisible(entry.row)
        return true
    }
    function activateSelected() {
        const entry = selectedEntry()
        if (!entry) { selectDefaultSelection(); return }
        rowActivated(selectedAnchorItem(), entry.occurrence)
    }
    function openMenuForSelected() {
        const entry = selectedEntry()
        if (!entry) return
        menuRequested(selectedAnchorItem(), entry.occurrence, null)
    }
    function deleteSelected() {
        const entry = selectedEntry()
        if (!entry || !entry.occurrence.editable) return
        deleteRequested(selectedAnchorItem(), entry.occurrence)
    }
    function focusList() { list.forceActiveFocus(Qt.TabFocusReason) }

    onSelectedKeyChanged: {
        if (!selectedKey) { selectedDay = 0; return }
        if (!eventRows.some(r => r.occurrence.key === selectedKey && r.day === selectedDay)) {
            const first = eventRows.find(r => r.occurrence.key === selectedKey)
            if (first) selectedDay = first.day
        }
    }
    onNowMinuteChanged: if (ready) rebuildRows(true)
    onTodayChanged: if (ready) rebuildRows(true)
    onCompactChanged: if (ready) rebuildRows(true)
    onSearchTextChanged: if (ready) rebuildRows(true)
    onMatchesChanged: if (ready) rebuildRows(true)
    Component.onCompleted: ensureWindow()

    CalendarAgendaRows { id: rowsLogic }
    Component { id: slotComponent; CalendarAgendaSlot {} }
    Connections {
        target: agenda.model
        ignoreUnknownSignals: true
        function onRangeReady(start, mode) { agenda.onRangeReady(start, mode) }
        function onWeekJsonChanged() {
            // The model's own reload (a write, sync or theme): the agenda reads its chunks again.
            if (agenda.opened && !agenda.nextActive) agenda.reload()
        }
    }

    // plain view: it makes its own rows, and the scroller's `used` loads the days
    Flickable {
        id: list
        objectName: "calendarAgendaList"
        anchors.fill: parent
        anchors.bottomMargin: agenda.listBottomPad
        clip: true
        contentHeight: 0
        boundsBehavior: Flickable.StopAtBounds
        acceptedButtons: Qt.NoButton
        focus: true
        activeFocusOnTab: true
        opacity: agenda.opened ? 1 : 0
        Accessible.role: Accessible.List
        Accessible.name: qsTr("Agenda")
        onContentYChanged: {
            if (agenda.suppressScroll) return
            agenda.pinnedDay = 0
            agenda.handleScroll()
        }
        onHeightChanged: {
            if (!agenda.ready) return
            if (agenda.pinnedDay) agenda.scrollToDayNumber(agenda.pinnedDay)
            else agenda.handleScroll()
        }
        onWidthChanged: if (agenda.ready) agenda.syncPool()
        Keys.onPressed: event => {
            if (!agenda.ready) return
            switch (event.key) {
            case Qt.Key_Up: agenda.moveSelection(-1); event.accepted = true; break
            case Qt.Key_Down: agenda.moveSelection(1); event.accepted = true; break
            case Qt.Key_Home: agenda.moveToEdge(false); event.accepted = true; break
            case Qt.Key_End: agenda.moveToEdge(true); event.accepted = true; break
            case Qt.Key_Return:
            case Qt.Key_Enter: agenda.activateSelected(); event.accepted = true; break
            case Qt.Key_Delete: agenda.deleteSelected(); event.accepted = true; break
            case Qt.Key_Menu: agenda.openMenuForSelected(); event.accepted = true; break
            case Qt.Key_F10:
                if (event.modifiers & Qt.ShiftModifier) { agenda.openMenuForSelected(); event.accepted = true }
                break
            }
        }
        WheelScroller {
            id: scroller
            flickable: list
            onUsed: if (agenda.ready) agenda.evaluateChunks()
        }
        T.ScrollBar.vertical: ScrollBar {
            objectName: "agendaScrollBar"
            scrolling: scroller.scrolling
        }
    }

    // The sticky day header over the list's left column (.d>header, position: sticky; top: 12px).
    Item {
        id: stickyLayer
        anchors.fill: list
        z: 3
        clip: true
        visible: agenda.stickyDay !== 0
        Item {
            x: agenda.listLeft
            y: agenda.stickyY
            width: agenda.headerWidth
            height: agenda.headerHeight
            CalendarAgendaDayHeader {
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: agenda.headerPadTop }
                day: agenda.dateOfDay(agenda.stickyDay)
                today: agenda.today
            }
        }
    }

    // A short pause until the first chunks arrive.
    Label {
        anchors.centerIn: parent
        visible: !agenda.opened
        text: qsTr("Loading events…")
        style: Theme.text.body
        color: Theme.fgSubtle
    }
}
