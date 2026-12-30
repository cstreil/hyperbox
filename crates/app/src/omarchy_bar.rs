//! Hyperbox in the bar of Omarchy (docs/adr/fork-0003): a widget of the Omarchy shell shows the
//! unread mail and today's events, and Hyperbox feeds it. This module makes what the widget shows
//! and takes what the person chose there; the socket and the widget's files are the platform's
//! ([`BarWidget`]). `OmarchyBar` is the QML singleton: Settings puts the widget on the bar, and
//! Main runs the choices and hides the tray icon while a widget is connected. On macOS the app
//! shows the same feed itself, in the panel of its menu bar item (docs/adr/fork-0005): `follow`
//! gives it the line, and `ask` takes the choices.

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        /// This desktop has a bar that takes the widget.
        #[qproperty(bool, supported, READ, CONSTANT)]
        /// The widget is on the bar. Read with `refresh`.
        #[qproperty(bool, placed, READ, NOTIFY)]
        /// A change of `placed` runs.
        #[qproperty(bool, busy, READ, NOTIFY)]
        /// The last change failed.
        #[qproperty(bool, failed, READ, NOTIFY)]
        /// A widget shows Hyperbox now.
        #[qproperty(bool, connected, READ, NOTIFY)]
        /// What a widget reads, one JSON object, while the app follows it. Empty before the first.
        #[qproperty(QString, line, READ, NOTIFY)]
        type OmarchyBar = super::OmarchyBarRust;

        /// Feeds the widgets, and the app's own `panel` where it has one. Call once, when the mail
        /// store is open.
        #[qinvokable]
        fn start(self: Pin<&mut OmarchyBar>, panel: bool);
        /// Keeps `line` up to date for the app's own panel, or stops.
        #[qinvokable]
        fn follow(self: Pin<&mut OmarchyBar>, on: bool);
        /// Runs a request of the app's own panel, as a widget sends it.
        #[qinvokable]
        fn ask(self: &OmarchyBar, request: &QString);
        /// The accounts' colors: `{ "<id>": "#rrggbb" }`.
        #[qinvokable]
        #[cxx_name = "setColors"]
        fn set_colors(self: &OmarchyBar, json: &QString);
        /// Reads again whether the widget is on the bar.
        #[qinvokable]
        fn refresh(self: Pin<&mut OmarchyBar>);
        /// Puts the widget on the bar, or takes it off.
        #[qinvokable]
        fn place(self: Pin<&mut OmarchyBar>, on: bool);

        /// What the person chose in the widget: `kind` `open`, `inbox`, `compose`, `calendar`,
        /// `thread` (with `account` and `target`), `event` (`target`, and the day in `detail`) or
        /// `join` (the video link in `detail`).
        #[qsignal]
        fn chosen(
            self: Pin<&mut OmarchyBar>,
            kind: QString,
            account: f64,
            target: QString,
            detail: QString,
        );
    }
    impl cxx_qt::Threading for OmarchyBar {}
    impl cxx_qt::Initialize for OmarchyBar {}
}

use std::collections::HashMap;
use std::path::PathBuf;
use std::pin::Pin;
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;

use cxx_qt::{CxxQtThread, CxxQtType, Threading};
use cxx_qt_lib::QString;
use hyperbox_core::contract::Result;
use hyperbox_core::contract::calendar::{CalendarEvent, Rsvp, When};
use hyperbox_core::contract::model::Account;
use hyperbox_core::contract::query::{State, Term};
use hyperbox_core::contract::store::{Page, Store};
use hyperbox_sync::Event;
use jiff::civil::Date;
use jiff::tz::TimeZone;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use tokio::sync::broadcast::error::RecvError;
use tokio::sync::{Notify, watch};

use crate::mail_service::now_ms;
use crate::mailbox::{self, Mailbox};
use crate::service::{Service, service};

/// The most threads and events the widget shows.
const THREADS: u32 = 5;
const EVENTS: usize = 6;
/// The shell loads its widgets again after a change to the bar: a widget that is gone for less
/// than this did not go.
const GONE: Duration = Duration::from_secs(4);

/// The widget on one platform. The methods that change or read the bar run commands: call them
/// off the GUI thread.
pub trait BarWidget: Sync {
    /// Serves the widgets from `feed` until the app ends.
    fn serve(&self, feed: Arc<Feed>);
    /// Brings the widget's files to this version of Hyperbox, where they are installed.
    fn update(&self);
    fn placed(&self) -> bool;
    fn place(&self, on: bool) -> std::result::Result<(), String>;
}

/// What a widget sends, one JSON object on a line.
#[derive(Debug, PartialEq, Deserialize)]
#[serde(tag = "do", rename_all = "lowercase")]
enum Ask {
    /// The person opened the popup: the mail that is there now is no longer new.
    Seen,
    Open,
    /// The mail as it was left, in place of the calendar or the settings.
    Mail,
    Inbox,
    Compose,
    Calendar,
    Thread {
        id: i64,
        account: i64,
    },
    Event {
        id: i64,
        date: String,
    },
    Join {
        id: i64,
    },
}

/// What the widgets show, and what they ask for.
pub struct Feed {
    qt: CxxQtThread<qobject::OmarchyBar>,
    /// The line a widget reads; empty before the first.
    state: watch::Sender<String>,
    widgets: watch::Sender<usize>,
    /// Something here changed: make the line again.
    changed: Notify,
    inner: Mutex<Inner>,
}

#[derive(Default)]
struct Inner {
    colors: HashMap<String, String>,
    marks: Marks,
    /// The video links of the events on show: a widget names the event, never a link.
    links: HashMap<i64, String>,
}

/// The date of the newest inbox mail: now, and when the person last opened the popup.
#[derive(Debug, Default, Clone, Copy, PartialEq)]
struct Marks {
    newest: Option<i64>,
    seen: Option<i64>,
}

impl Marks {
    /// The marks with the newest mail now. Without an earlier look, what is there is not new:
    /// only mail that comes from now on is.
    fn with_newest(self, newest: Option<i64>) -> Self {
        Self {
            newest,
            seen: self.seen.or(newest),
        }
    }

    /// Unread mail came since the person last opened the popup. The date of the mail there then
    /// counts, not the time: mail takes a moment from its date to the inbox.
    fn fresh(self, newest_unread: Option<i64>) -> bool {
        newest_unread.is_some_and(|date| self.seen.is_none_or(|seen| date > seen))
    }
}

/// A widget that is connected; dropping it is the widget leaving.
pub struct Connected(Arc<Feed>);

impl Drop for Connected {
    fn drop(&mut self) {
        self.0.widgets.send_modify(|n| *n -= 1);
    }
}

impl Feed {
    fn new(qt: CxxQtThread<qobject::OmarchyBar>) -> Self {
        Self {
            qt,
            state: watch::Sender::new(String::new()),
            widgets: watch::Sender::new(0),
            changed: Notify::new(),
            inner: Mutex::new(Inner {
                marks: Marks {
                    newest: None,
                    seen: read_seen(),
                },
                ..Inner::default()
            }),
        }
    }

    fn inner(&self) -> std::sync::MutexGuard<'_, Inner> {
        self.inner.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// A widget connected: it reads the lines of the receiver.
    pub fn connect(self: &Arc<Self>) -> (Connected, watch::Receiver<String>) {
        self.widgets.send_modify(|n| *n += 1);
        (Connected(Arc::clone(self)), self.state.subscribe())
    }

    /// Runs a line of a widget. Untrusted: a line that is no request does nothing.
    pub fn ask(&self, line: &str) {
        let Ok(ask) = serde_json::from_str::<Ask>(line) else {
            return;
        };
        let (kind, account, target, detail) = match ask {
            Ask::Seen => return self.seen(),
            Ask::Open => ("open", -1, None, String::new()),
            Ask::Mail => ("mail", -1, None, String::new()),
            Ask::Inbox => ("inbox", -1, None, String::new()),
            Ask::Compose => ("compose", -1, None, String::new()),
            Ask::Calendar => ("calendar", -1, None, String::new()),
            Ask::Thread { id, account } => ("thread", account, Some(id), String::new()),
            Ask::Event { id, date } => match date.parse::<Date>() {
                Ok(day) => ("event", -1, Some(id), day.to_string()),
                Err(_) => return,
            },
            Ask::Join { id } => match self.inner().links.get(&id) {
                Some(link) => ("join", -1, Some(id), link.clone()),
                None => return,
            },
        };
        let target = target.map(|t: i64| t.to_string()).unwrap_or_default();
        let _ = self.qt.queue(move |bar| {
            bar.chosen(
                QString::from(kind),
                account as f64,
                QString::from(target.as_str()),
                QString::from(detail.as_str()),
            )
        });
    }

    fn seen(&self) {
        let marks = {
            let mut inner = self.inner();
            inner.marks.seen = inner.marks.newest.or(inner.marks.seen);
            inner.marks
        };
        write_seen(marks.seen);
        self.changed.notify_one();
    }

    /// Tells QML whether a widget is connected.
    async fn follow_widgets(self: Arc<Self>) {
        let mut widgets = self.widgets.subscribe();
        loop {
            let connected = *widgets.borrow_and_update() > 0;
            if !connected && let Ok(Ok(())) = tokio::time::timeout(GONE, widgets.changed()).await {
                continue;
            }
            let sent = self.qt.queue(move |mut bar| {
                if bar.connected != connected {
                    bar.as_mut().rust_mut().connected = connected;
                    bar.connected_changed();
                }
            });
            if sent.is_err() || widgets.changed().await.is_err() {
                return;
            }
        }
    }

    /// Makes the line again after each change, while a widget reads it, and each minute: events
    /// end, and the day changes.
    async fn run(self: Arc<Self>, s: &'static Service) {
        let mut events = s.engine.events();
        let mut accounts = s.watch_accounts();
        let mut widgets = self.widgets.subscribe();
        loop {
            if widgets.wait_for(|n| *n > 0).await.is_err() {
                return;
            }
            while events.try_recv().is_ok() {}
            let _ = accounts.borrow_and_update();
            match self.line(s).await {
                Ok(line) => {
                    self.state.send_if_modified(|now| {
                        let changed = *now != line;
                        *now = line;
                        changed
                    });
                }
                // The widgets keep what they show.
                Err(e) => log::warn!("the bar widget got no news: {e}"),
            }
            let minute = Duration::from_millis((60_000 - now_ms().rem_euclid(60_000)) as u64);
            let next = tokio::time::sleep(minute);
            tokio::pin!(next);
            loop {
                tokio::select! {
                    () = &mut next => break,
                    () = self.changed.notified() => break,
                    changed = accounts.changed() => match changed {
                        Ok(()) => break,
                        Err(_) => return,
                    },
                    event = events.recv() => match event {
                        Ok(
                            Event::ThreadsChanged { .. }
                            | Event::Account { .. }
                            | Event::CalendarChanged { .. }
                            | Event::CalendarAction { .. },
                        )
                        | Err(RecvError::Lagged(_)) => break,
                        Ok(_) => continue,
                        Err(RecvError::Closed) => return,
                    },
                }
            }
            tokio::time::sleep(Service::BUSY).await;
        }
    }

    async fn line(&self, s: &'static Service) -> Result<String> {
        if s.needs_setup() {
            return Ok(json!({ "setup": true }).to_string());
        }
        // The demo's mail and events are at its own time.
        let ahead = s.now.map_or(0, |demo| demo * 1000 - started_ms());
        let now = now_ms() + ahead;
        let accounts = s.accounts();
        let colors = self.inner().colors.clone();
        let (read, all) = (accounts.clone(), colors.clone());
        let (mail, newest, unread) = s.list_read(move |store| mail(store, &read, &all)).await?;
        let marks = {
            let mut inner = self.inner();
            let before = inner.marks;
            // Real mail starts from what is there; the demo's shows as new.
            inner.marks = if s.is_demo() {
                Marks { newest, ..before }
            } else {
                before.with_newest(newest)
            };
            if before.seen != inner.marks.seen {
                write_seen(inner.marks.seen);
            }
            inner.marks
        };
        let tz = TimeZone::system();
        let today = day(now, &tz);
        let (from, to) = (today, today.saturating_add(jiff::Span::new().days(2)));
        let range = (midnight(from, &tz), midnight(to, &tz));
        let (calendars, events) = s
            .calendar_read(move |store| {
                Ok((
                    store.calendars()?,
                    store.calendar_events(range.0, range.1, &from.to_string(), &to.to_string())?,
                ))
            })
            .await?;
        let owner: HashMap<i64, i64> = calendars.iter().map(|c| (c.id, c.account.0)).collect();
        let mut agenda = agenda(&events, now, &tz);
        for entry in agenda.today.iter_mut().chain(&mut agenda.tomorrow) {
            entry.color = owner
                .get(&entry.calendar)
                .and_then(|account| colors.get(&account.to_string()))
                .cloned()
                .unwrap_or_default();
        }
        self.inner().links = events
            .iter()
            .filter_map(|(id, e)| Some((*id, link(e)?)))
            .collect();
        Ok(json!({
            "ahead": ahead,
            "accounts": accounts.iter().filter(|a| mailbox::in_unified(a)).count(),
            "unread": mail.unread,
            "fresh": marks.fresh(unread),
            "threads": mail.threads,
            "calendars": !calendars.is_empty(),
            "today": agenda.today,
            "more": agenda.more,
            "tomorrow": agenda.tomorrow,
        })
        .to_string())
    }
}

/// When the app asked first, for the demo's clock: it runs from the demo's time.
fn started_ms() -> i64 {
    static STARTED: std::sync::LazyLock<i64> = std::sync::LazyLock::new(now_ms);
    *STARTED
}

#[derive(Debug, PartialEq)]
struct Mail {
    unread: u32,
    threads: Vec<Value>,
}

/// The unread threads of the Unified Inbox, with the dates of its newest mail and its newest
/// unread mail.
fn mail(
    store: &dyn Store,
    accounts: &[Account],
    colors: &HashMap<String, String>,
) -> Result<(Mail, Option<i64>, Option<i64>)> {
    let inbox = mailbox::unified_query(&Mailbox::Inbox, accounts);
    let page = |limit| Page {
        before: None,
        limit,
    };
    let newest = store.threads(&inbox, page(1))?.first().map(|r| r.date);
    let unread = store.count(&inbox)?.unread;
    let rows = store.threads(&inbox.and(Term::Is(State::Unread)), page(THREADS))?;
    let threads = rows
        .iter()
        .map(|r| {
            let from = r.senders.first().map_or("", |a| {
                a.name
                    .as_deref()
                    .map(str::trim)
                    .filter(|n| !n.is_empty())
                    .unwrap_or(&a.email)
            });
            json!({
                "id": r.id.0,
                "account": r.account.0,
                "color": colors.get(&r.account.0.to_string()),
                "from": one_line(from),
                "subject": one_line(&r.subject),
                "date": r.date * 1000,
            })
        })
        .collect();
    Ok((
        Mail { unread, threads },
        newest,
        rows.first().map(|r| r.date),
    ))
}

#[derive(Debug, Clone, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
struct Entry {
    id: i64,
    #[serde(skip)]
    calendar: i64,
    title: String,
    all_day: bool,
    /// In ms.
    start: i64,
    end: i64,
    /// The local day it starts on, for the calendar page.
    date: String,
    place: String,
    /// It has a video link.
    join: bool,
    color: String,
}

#[derive(Debug, Default, PartialEq)]
struct Agenda {
    today: Vec<Entry>,
    /// Today's events that are not in `today`.
    more: usize,
    /// The first event of tomorrow, once today's last timed event is over.
    tomorrow: Option<Entry>,
}

/// What is left of today at `now`: the events that did not end, whole days first.
fn agenda(events: &[(i64, CalendarEvent)], now: i64, tz: &TimeZone) -> Agenda {
    let today = day(now, tz);
    let tomorrow = today.saturating_add(jiff::Span::new().days(1));
    let next = midnight(tomorrow, tz);
    let mut entries: Vec<Entry> = events
        .iter()
        .filter(|(_, e)| !e.details.cancelled && e.details.response != Some(Rsvp::No))
        .filter_map(|(id, e)| entry(*id, e, tz))
        .filter(|e| e.end > now)
        .collect();
    entries.sort_by(|a, b| {
        (!a.all_day, a.start, &a.title, a.id).cmp(&(!b.all_day, b.start, &b.title, b.id))
    });
    let (mut now_on, later): (Vec<_>, Vec<_>) = entries.into_iter().partition(|e| e.start < next);
    let over = now_on.iter().all(|e| e.all_day);
    let after = midnight(tomorrow.saturating_add(jiff::Span::new().days(1)), tz);
    let first = |timed: bool| {
        later
            .iter()
            .find(|e| e.all_day != timed && e.start < after)
            .cloned()
    };
    let more = now_on.len().saturating_sub(EVENTS);
    now_on.truncate(EVENTS);
    Agenda {
        today: now_on,
        more,
        tomorrow: over.then(|| first(true).or_else(|| first(false))).flatten(),
    }
}

fn entry(id: i64, e: &CalendarEvent, tz: &TimeZone) -> Option<Entry> {
    let (all_day, start, end, date) = match &e.when {
        When::Timed { start, end, .. } => (false, *start, *end, day(*start, tz)),
        When::AllDay { start, end } => {
            let (first, after) = (start.parse::<Date>().ok()?, end.parse::<Date>().ok()?);
            (true, midnight(first, tz), midnight(after, tz), first)
        }
    };
    Some(Entry {
        id,
        calendar: e.calendar,
        title: one_line(&e.title),
        all_day,
        start,
        end,
        date: date.to_string(),
        place: one_line(&e.details.location),
        join: link(e).is_some(),
        color: String::new(),
    })
}

/// The event's video link, when it is one a browser opens.
fn link(e: &CalendarEvent) -> Option<String> {
    let url = e.details.conference.as_ref()?.url()?;
    ["https://", "http://"]
        .iter()
        .any(|scheme| url.starts_with(scheme))
        .then(|| url.to_owned())
}

/// Text from other people on one line, at a length that a row can hold.
fn one_line(text: &str) -> String {
    let words = text.split_whitespace().collect::<Vec<_>>().join(" ");
    words
        .chars()
        .filter(|c| !c.is_control())
        .take(200)
        .collect()
}

fn day(ms: i64, tz: &TimeZone) -> Date {
    jiff::Timestamp::from_millisecond(ms)
        .unwrap_or_default()
        .to_zoned(tz.clone())
        .date()
}

fn midnight(day: Date, tz: &TimeZone) -> i64 {
    day.to_zoned(tz.clone())
        .map_or(0, |z| z.timestamp().as_millisecond())
}

/// Where the last look at the popup is kept between runs: `{ "seen": <seconds> }`.
fn seen_file() -> PathBuf {
    hyperbox_core::profile::home().join("omarchy-bar.json")
}

fn read_seen() -> Option<i64> {
    if service().is_demo() {
        return None;
    }
    let text = std::fs::read_to_string(seen_file()).ok()?;
    serde_json::from_str::<Value>(&text).ok()?["seen"].as_i64()
}

fn write_seen(seen: Option<i64>) {
    if service().is_demo() {
        return;
    }
    if let Err(e) = std::fs::write(seen_file(), json!({ "seen": seen }).to_string()) {
        log::warn!("the last look at the bar widget was not saved: {e}");
    }
}

#[derive(Default)]
pub struct OmarchyBarRust {
    supported: bool,
    placed: bool,
    busy: bool,
    failed: bool,
    connected: bool,
    line: QString,
    feed: Option<Arc<Feed>>,
    /// The task that keeps `line` up to date.
    following: Option<tokio::task::AbortHandle>,
}

impl cxx_qt::Initialize for qobject::OmarchyBar {
    fn initialize(mut self: Pin<&mut Self>) {
        self.as_mut().rust_mut().supported = crate::platform::current().bar_widget().is_some();
    }
}

impl qobject::OmarchyBar {
    fn start(mut self: Pin<&mut Self>, panel: bool) {
        let widget = crate::platform::current().bar_widget();
        if self.feed.is_some() || (widget.is_none() && !panel) {
            return;
        }
        let feed = Arc::new(Feed::new(self.qt_thread()));
        self.as_mut().rust_mut().feed = Some(Arc::clone(&feed));
        let s = service();
        s.spawn(Arc::clone(&feed).run(s));
        let Some(widget) = widget else { return };
        s.spawn(Arc::clone(&feed).follow_widgets());
        std::thread::spawn(move || {
            widget.update();
            widget.serve(feed);
        });
        self.refresh();
    }

    fn follow(mut self: Pin<&mut Self>, on: bool) {
        if on == self.following.is_some() {
            return;
        }
        if !on {
            if let Some(task) = self.as_mut().rust_mut().following.take() {
                task.abort();
            }
            return;
        }
        let Some(feed) = self.feed.clone() else {
            return;
        };
        let task = service().spawn(async move {
            let (_connected, mut lines) = feed.connect();
            loop {
                let line = lines.borrow_and_update().clone();
                let sent = feed.qt.queue(move |mut bar| {
                    let line = QString::from(line.as_str());
                    if bar.line != line {
                        bar.as_mut().rust_mut().line = line;
                        bar.line_changed();
                    }
                });
                if sent.is_err() || lines.changed().await.is_err() {
                    return;
                }
            }
        });
        self.as_mut().rust_mut().following = Some(task);
    }

    fn ask(&self, request: &QString) {
        if let Some(feed) = &self.feed {
            feed.ask(&request.to_string());
        }
    }

    fn set_colors(&self, json: &QString) {
        let Some(feed) = &self.feed else { return };
        let colors = serde_json::from_str(&json.to_string()).unwrap_or_default();
        feed.inner().colors = colors;
        feed.changed.notify_one();
    }

    fn refresh(self: Pin<&mut Self>) {
        let Some(widget) = crate::platform::current().bar_widget() else {
            return;
        };
        if self.busy {
            return;
        }
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let placed = widget.placed();
            let _ = qt.queue(move |mut bar| {
                if !bar.busy {
                    bar.as_mut().set_placed(placed);
                }
            });
        });
    }

    fn place(mut self: Pin<&mut Self>, on: bool) {
        let Some(widget) = crate::platform::current().bar_widget() else {
            return;
        };
        if self.busy {
            return;
        }
        self.as_mut().rust_mut().busy = true;
        self.as_mut().rust_mut().failed = false;
        self.as_mut().busy_changed();
        self.as_mut().failed_changed();
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let failed = widget
                .place(on)
                .inspect_err(|e| log::warn!("the bar did not change: {e}"))
                .is_err();
            let placed = widget.placed();
            let _ = qt.queue(move |mut bar| {
                bar.as_mut().rust_mut().busy = false;
                bar.as_mut().rust_mut().failed = failed;
                bar.as_mut().set_placed(placed);
                bar.as_mut().failed_changed();
                bar.busy_changed();
            });
        });
    }

    fn set_placed(mut self: Pin<&mut Self>, placed: bool) {
        if self.placed != placed {
            self.as_mut().rust_mut().placed = placed;
            self.placed_changed();
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use hyperbox_core::contract::calendar::{ConferenceKind, ConferenceState, Details, RoomState};

    const HOUR: i64 = 3_600_000;

    fn berlin() -> TimeZone {
        TimeZone::get("Europe/Berlin").unwrap()
    }

    fn at(text: &str) -> i64 {
        let time: jiff::civil::DateTime = text.parse().unwrap();
        time.to_zoned(berlin())
            .unwrap()
            .timestamp()
            .as_millisecond()
    }

    fn event(title: &str, when: When) -> CalendarEvent {
        CalendarEvent {
            calendar: 1,
            uid: title.into(),
            title: title.into(),
            when,
            details: Details::default(),
        }
    }

    fn timed(title: &str, start: &str, hours: i64) -> CalendarEvent {
        let start = at(start);
        event(
            title,
            When::Timed {
                start,
                end: start + hours * HOUR,
                timezone: Default::default(),
            },
        )
    }

    fn whole(title: &str, start: &str, end: &str) -> CalendarEvent {
        event(
            title,
            When::AllDay {
                start: start.into(),
                end: end.into(),
            },
        )
    }

    fn titles(events: &[CalendarEvent], now: &str) -> (Vec<String>, Option<String>) {
        let events: Vec<_> = (1..).zip(events.iter().cloned()).collect();
        let a = agenda(&events, at(now), &berlin());
        (
            a.today.into_iter().map(|e| e.title).collect(),
            a.tomorrow.map(|e| e.title),
        )
    }

    #[test]
    fn today_is_what_did_not_end_and_whole_days_come_first() {
        let mut declined = timed("Declined", "2026-12-29T15:00", 1);
        declined.details.response = Some(Rsvp::No);
        let mut cancelled = timed("Cancelled", "2026-12-29T15:00", 1);
        cancelled.details.cancelled = true;
        let events = [
            timed("Dentist", "2026-12-29T15:30", 1),
            timed("Standup", "2026-12-29T09:00", 1),
            timed("Review", "2026-12-29T11:00", 2),
            whole("Holiday", "2026-12-28", "2026-12-30"),
            whole("Yesterday", "2026-12-28", "2026-12-29"),
            timed("Tomorrow", "2026-12-30T08:00", 1),
            declined,
            cancelled,
        ];
        let (today, tomorrow) = titles(&events, "2026-12-29T12:00");
        assert_eq!(today, ["Holiday", "Review", "Dentist"]);
        assert_eq!(tomorrow, None, "today is not over");
    }

    #[test]
    fn after_the_last_event_the_first_of_tomorrow_shows() {
        let events = [
            timed("Dentist", "2026-12-29T15:30", 1),
            whole("Holiday", "2026-12-29", "2026-12-31"),
            whole("Fair", "2026-12-30", "2026-12-31"),
            timed("Lunch", "2026-12-30T12:00", 1),
            timed("Standup", "2026-12-30T09:00", 1),
            timed("Later", "2026-12-31T00:00", 1),
        ];
        let (today, tomorrow) = titles(&events, "2026-12-29T18:00");
        assert_eq!(today, ["Holiday"]);
        assert_eq!(tomorrow.as_deref(), Some("Standup"));
        let (_, only) = titles(&events[2..3], "2026-12-29T18:00");
        assert_eq!(
            only.as_deref(),
            Some("Fair"),
            "a whole day when nothing is timed"
        );
        assert_eq!(titles(&events[5..], "2026-12-29T18:00").1, None);
        assert_eq!(titles(&[], "2026-12-29T18:00"), (vec![], None));
    }

    /// The night the clocks change has 25 hours: its last one is still today.
    #[test]
    fn a_day_ends_at_midnight_also_when_the_clocks_change() {
        let events = [
            timed("Late", "2026-10-25T23:30", 1),
            timed("Next", "2026-10-26T00:15", 1),
        ];
        let (today, tomorrow) = titles(&events, "2026-10-25T01:00");
        assert_eq!(today, ["Late"]);
        assert_eq!(tomorrow, None);
    }

    #[test]
    fn a_full_day_says_how_many_more() {
        let events: Vec<_> = (1..=9)
            .map(|n| (n, timed(&format!("E{n}"), "2026-12-29T15:00", 1)))
            .collect();
        let a = agenda(&events, at("2026-12-29T12:00"), &berlin());
        assert_eq!((a.today.len(), a.more), (EVENTS, 3));
    }

    #[test]
    fn mail_is_new_until_the_popup_opened() {
        // The first run: what is there is not new.
        let marks = Marks::default().with_newest(Some(100));
        assert!(!marks.fresh(Some(100)));
        // Mail came: new, but only while it is unread.
        let marks = marks.with_newest(Some(120));
        assert!(marks.fresh(Some(120)));
        assert!(!marks.fresh(Some(90)));
        assert!(!marks.fresh(None));
        // An empty inbox at the first run: the first mail is new.
        let empty = Marks::default().with_newest(None);
        assert_eq!(empty.seen, None);
        assert!(empty.fresh(Some(5)));
    }

    #[test]
    fn a_widget_can_ask_only_what_it_shows() {
        let ask = |line: &str| serde_json::from_str::<Ask>(line).ok();
        assert_eq!(ask(r#"{"do":"seen"}"#), Some(Ask::Seen));
        assert_eq!(ask(r#"{"do":"mail"}"#), Some(Ask::Mail));
        assert_eq!(
            ask(r#"{"do":"thread","id":7,"account":1}"#),
            Some(Ask::Thread { id: 7, account: 1 })
        );
        for line in [
            "",
            "{}",
            "[]",
            r#"{"do":"quit"}"#,
            r#"{"do":"thread","id":"7"}"#,
            r#"{"do":"join","url":"https://example.com"}"#,
        ] {
            assert_eq!(ask(line), None, "{line}");
        }
    }

    #[test]
    fn only_web_links_join() {
        let with = |url: &str| {
            let mut e = timed("Call", "2026-12-29T15:00", 1);
            e.details.conference = Some(ConferenceState {
                kind: ConferenceKind::Other,
                state: RoomState::Ready(url.into()),
            });
            link(&e)
        };
        assert!(with("https://meet.example.com/a").is_some());
        assert!(with("file:///etc/passwd").is_none());
        assert!(with("javascript:alert(1)").is_none());
    }

    #[test]
    fn text_from_other_people_is_one_short_line() {
        assert_eq!(one_line("  a\n\tb\u{7}  c "), "a b c");
        assert_eq!(one_line(&"ä".repeat(500)).chars().count(), 200);
    }
}
