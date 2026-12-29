# German (de) style guide and glossary

This file is the shared guide for Hyprpost's German UI texts. It covers the strings in
`crates/app/qml` and `crates/ui/qml` and the texts the code builds from them (settings, mail,
composer, calendar, booking, setup, notifications, AI). The English source strings and `CONTEXT.md`
are the source of truth; this file is the fork's own guide and changes when the owner decides.

The English source strings stay as they are. German lives in the translation files. The German
column below is the wording to use. The term decisions of 2026-12-28 are recorded at the end under
**Decided by the owner (2026-12-28)**; all terms in the glossary are settled.

## Owner decisions

- German only for now. Other languages come later.
- Address the person as **du** (lowercase), never **Sie**.
- The default language follows the system language.
- The quoted-reply line ("On … wrote:") is translated later. `Re:` stays, and so does `Fwd:`.
- A change of language needs a restart.
- A missing translation shows the English string.
- Right-to-left languages are out of scope.
- All terms and spellings are settled. The dated term decisions are part of this guide.

## Style rules

- **du, never Sie.** Lowercase `du`, `dein`, `dir`, `deine` (capital only at the start of a
  sentence). Use the imperative singular: "Wähle einen Ordner.", "Prüfe deine Verbindung.",
  "Öffne die Einstellungen." Write complete words, no contractions ("gibt es", not "gibt's").
  "Bitte" is allowed but rare; one calm imperative is better.
- **Buttons and actions are infinitives, with no final period.** "Senden", "In Ordner verschieben",
  "Entwurf verwerfen", "Erneut versuchen". Labels that are nouns stay nouns ("Einstellungen",
  "Posteingang"). While a step runs, write "Wird gesendet…", "Wird gespeichert…", "Abgleich
  läuft…", "Anmeldung läuft…" (the source's loading text). A `…` at the end of a button means a
  dialog or a next step follows, as in the source ("Export…", "Später senden…").
- **Short, calm, no exclamation marks.** One thought per sentence. A toast is one short sentence
  with no final period ("Entwurf gesichert"). An error says what happened, then the next step:
  "Hyprpost konnte die Datei nicht schreiben. Wähle einen anderen Ordner und exportiere erneut."
  Never "wir" or "ich": Hyprpost is the subject when the app did or could not do something ("Hyprpost
  konnte den Entwurf nicht sichern."), the provider by name when it acted ("Gmail hat Hyprpost
  warten lassen."). "du" only for the person's own state or step.
- **No em dash.** Do not use `—` (or a spaced `–`) as sentence punctuation. Use a comma, a colon or a
  full stop. Keep the middle dot `·` that the source uses between metadata ("1 Thread · 2 ungelesen")
  and keep `›` in menu paths with spaces around it: "Einstellungen › Konten".
- **German quotation marks.** Use `„…“` for quotes and for names inserted with `%1`; nested quotes are
  `‚…‘`. Never use `“…”` or `"..."` in German text. Example: `Kept your version of “%1”` becomes
  `„%1“: Deine Version bleibt`. German possessives take no apostrophe: `%1’s mail` becomes
  `die Mails von %1` (or the genitive), not `%1's`.
- **Ellipsis with `…`.** Use the single character `…` (U+2026), never three dots. Follow the source's
  placement: attached in loading labels and placeholders ("Wird gesendet…", "Ordner werden
  geladen…", "Suche nach KI-Tools…"). Keep a leading `…` only where the source has one
  (`… Show quoted text`).
- **Decimal and date formats come from the code, never typed.** Dates, times, relative times,
  numbers, file sizes and durations are formatted in `Format.qml` and `Qt.locale`. Translations only
  supply the wrapper words and placeholders: "heute um %1", "morgen um %1", "am %1 um %2", "%1 MB",
  "vor %n Minuten". Never write "TT.MM.JJJJ", "12/3", "1,5" or a literal clock time into a string.
  Do not add "Uhr" unless the source has a unit word: "at %1" becomes "um %1". Preserve non-breaking
  spaces from the source (`16\u00a0Buchstaben`, `2\u00a0MB`). A fixed English date order on a screen
  is a code fix, not a translation edit.
- **Gender-neutral wording without special characters.** No Binnen-I, colon, star or underscore
  ("Mitarbeiter:innen" and "Nutzer*innen" are not used). Use "du" (already neutral), the plural, or
  neutral nouns: "Gäste", "Personen", "andere", "jemand", "die buchende Person", "die Person, die …".
  Avoid the generic masculine ("der Benutzer" becomes "du" or "die Person").
- **The product name.** The source strings say "Hyperbox" (upstream's name), and the app shows
  "Hyprpost" through `BrandTranslator` (`crates/app/cpp/i18n.cpp`). A German translation may keep
  "Hyperbox" (shown as "Hyprpost") or write "Hyprpost" directly; the existing German texts keep
  "Hyperbox". Text about the original project stays "original Hyperbox" in the source and keeps
  "Hyperbox" in German ("die ursprüngliche Hyperbox"). Never write "Hyperpost".
- **What stays English, and what becomes German.** Product and protocol names stay: Hyprpost (source:
  Hyperbox), Gmail, Google, Google Calendar, Google Meet, Microsoft, Outlook, iCloud, Fastmail, Yahoo, Proton
  Mail Bridge, IMAP, SMTP, JMAP, CalDAV, MCP, HTML, PDF, CSV, JSON, GitHub, Discord, Gravatar, Geist,
  Claude Code, Codex, OpenCode, Antigravity, macOS, Linux, Windows. Established loanwords that the
  app already uses stay: Mail (the workspace and "per Mail"), Link, Label, Thread, Tool (in
  "KI-Tool"), Theme, Layout, Dock, Browser, Update/Updates. Everything else gets
  German. "AI" becomes "KI" ("KI-Tool", "KI-Protokoll", "KI-Anbieter"). "App password" is
  "App-Passwort" with a hyphen. Cc and Bcc stay "Cc" and "Bcc". `Re:` and `Fwd:` stay in the code,
  not in translated prose. The slogan stays English, unchanged: "Hyper fast email client for the
  modern human, written in Rust."
- **Compounds: one word or hyphen, never a space around the hyphen.** German plus German is one
  word: Posteingang, Buchungsseite, Archivordner, Buchungslink, Signaturdesign, Benachrichtigungen.
  Use a hyphen before an abbreviation, a foreign word that is not fully integrated, a name or a
  number: App-Passwort, KI-Tool, MCP-Einstellungen, E-Mail-Adresse, E-Mail-Benachrichtigungen,
  30-Minuten-Termin, Hyprpost-Datei, Google-Konto, Meeting-Link, Signatur-Editor. Write
  "App-Passwort", not "App - Passwort".
- **Shortening for a narrow button.** Drop articles and filler, use the verb alone: "In Ordner
  verschieben" becomes "Verschieben" on a narrow button, with the full text in the tooltip and
  `Accessible.name`; "Aus dieser Nachricht entfernen" becomes "Entfernen". Never clip or abbreviate
  a word ("Verschieb." and "Lösch." are wrong), and keep the `…` when a dialog follows. Prefer a
  short German verb to an awkward noun ("Speichern", not "Speicherung").
- **Ctrl/Cmd key names as the app shows them.** Never type a key name or symbol in a translation (no
  "Ctrl", "Strg", "Cmd", "⌘", "Shift", "Umschalt"). Keep the source's placeholder (`%1`, `%2`) and
  its markup (`⟦…⟧`); `KeyLabel` and `Keymap` render each platform's own labels: on macOS `⌘ ⇧ ⌥`
  and `↩ ⎋ ⌫ ⇥`, on Linux and Windows the desktop's words such as "Strg" or "Ctrl" and
  "Shift"/"Umschalt". A source word such as `Ctrl Shift L` is a portable key, not text to translate.
  Example: `Press %1.` becomes `Drücke %1.`, with `%1` already "⌘ K" or "Strg K" as the system shows.
- **Plural with `%n` and other placeholders.** When the source has `%n` (`qsTr("%n thread(s)", "", n)`),
  keep `%n` and provide the singular and plural forms; Qt picks the form and fills in the number:
  `1 Thread` / `%n Threads`, `1 Nachricht` / `%n Nachrichten`. When the source spells out the
  singular with `%1` ("1 message" / "%1 messages"), translate both strings. Keep every placeholder:
  do not drop, add or duplicate one. You may move `%1` and `%2` to match German word order, but each
  number must still mean the same value, and a `%n` stays a `%n`. Preserve markup exactly (`**%1**`,
  `{first_name}`, `{invitee_name}`, `<b>…</b>`, `⟦…⟧`), non-breaking spaces and the source's trailing
  punctuation.
- **Capitalization and spelling.** German nouns are capitalized; `du`, `dein`, `dir` are lowercase;
  "Hyprpost" (and the source's "Hyperbox") is always capitalized. Write correct umlauts and `ß`: "Wähle", "Prüfe", "Groß",
  "Straße", never "ae/oe/ue/ss" as a substitute. Headings and buttons use sentence case, as the
  source does; no ALL CAPS.

## Glossary

95 core terms. The Note column gives where a term appears, its plural or verb form, and what it
must not be confused with.

| English | German | Note |
| --- | --- | --- |
| Account | Konto | Plural Konten. Settings › Accounts, "Account name" = "Kontoname". Never "Postfach" (a mailbox or folder) and never "Profil". |
| Unified Inbox | Alle Posteingänge | The built-in view that merges all accounts' inboxes; title and "Go to Unified Inbox" = "Zu allen Posteingängen wechseln". Not the account scope "All accounts" = "Alle Konten", and not "Einheitlicher Posteingang". |
| Inbox | Posteingang | One account's inbox; "Moved %1 to Inbox" = "… in den Posteingang verschoben". Capitalized noun. |
| Mailbox / Mailboxes | Postfach / Postfächer | The fixed views in the sidebar (Inbox, Starred, Sent, Drafts, Outbox, Scheduled) and the compact-mode page title "Mailboxes". "all-account mailboxes" = "kontenübergreifende Postfächer". Not Konto, not Ordner. |
| Folder / Folders | Ordner | Plural Ordner. Named collection on the server; "Folders" heading, "Move to folder". A Gmail label is a folder here. |
| Label | Label | Plural Labels, das Label. Gmail's word; Hyprpost treats a label as a Folder. Keep "Label" ("folder or label names" = "Ordner- und Labelnamen"). Not "Etikett". |
| Thread | Thread | Plural Threads, der Thread. Default row in a mail list; "1 thread" / "%1 threads". Never "Kette" and never "Unterhaltung". |
| Message | Nachricht | Plural Nachrichten. One email in one account; "New message", "Message details". Not "Mail" (the workspace or collective) and not "E-Mail" where the source says message. |
| E-mail / Email address | E-Mail / E-Mail-Adresse | Plural E-Mails, die E-Mail. Hyphen, capital E. For addresses and "Email links/notifications" = "E-Mail-Links"/"E-Mail-Benachrichtigungen". Never "Email" or "Mail-Adresse". |
| Mail (workspace) | Mail | Die Mail, plural Mails. The Mail \| Calendar switch, "Go to Mail" = "Zu Mail wechseln", "Go to Calendar" = "Zum Kalender wechseln", "Mail und Kalender", "per Mail". Not "E-Mail" for the workspace and not "Post". |
| Star (verb) | Markieren | Mark a thread; button/tooltip "Markieren", toast "Markiert". Not "Stern" (GitHub) and not "Als gelesen markieren". |
| Unstar | Markierung entfernen | Tooltip/action; toast "Markierung entfernt" (owner's wording). Not "Entmarkieren". |
| Starred | Markiert | Mailbox and view; "No starred threads" = "Keine markierten Threads". Not "Favoriten" and not "Mit Stern". |
| Star (GitHub) | Stern | About page, "Star the original Hyperbox on GitHub" = "Gib dem ursprünglichen Hyperbox auf GitHub einen Stern"; button "Stern geben". Distinct from Markieren. |
| Archive (verb) | Archivieren | Button, menu and action ("Archive thread" = "Thread archivieren"); toast "Archiviert". "Send and archive" = "Senden und archivieren". Not "Löschen" and not "Erledigt". |
| Archive (mailbox) | Archiv | Sidebar and title "Archiv"; "Archived threads are kept here." = "Archivierte Threads bleiben hier."; "Archive is empty" = "Das Archiv ist leer". Same word family as the verb. |
| Archive folder | Archivordner | Setting in Settings › Accounts; "Automatic" = "Automatisch"; "Archive is off" = "Archivieren ist aus". One word, not "Archiv-Ordner". |
| Move | Verschieben | Button and action; "Move to Inbox" = "In den Posteingang verschieben"; "Move to folder" = "In Ordner verschieben"; booking "Move this booking" = "Diese Buchung verschieben". "Move focus" (accessibility) = "Fokus verschieben". Not "bewegen". |
| Delete | Löschen | The default action moves to the Papierkorb; "Delete forever" = "Endgültig löschen". Not "Entfernen" (that is Remove: settings, attachments, keys). |
| Trash | Papierkorb | Mailbox; "Moved %1 to Trash" = "… in den Papierkorb verschoben". Never "Müll". |
| Spam | Spam | Stays. "Mark as spam" = "Als Spam markieren"; "Not spam" = "Kein Spam"; "Spam and Trash" = "Spam und Papierkorb". |
| Sent | Gesendet | Mailbox and toast/status. Not "Gesendete". |
| Draft | Entwurf | Plural Entwürfe, der Entwurf. A message being written; "Draft saved" = "Entwurf gesichert"; "Discard draft" = "Entwurf verwerfen". Not "Verfassen". |
| Drafts | Entwürfe | Mailbox; "No drafts" = "Keine Entwürfe". |
| Compose | Verfassen | Settings section and compose action; "Compose in plain text" = "In reinem Text verfassen". The new-message action is "New message". |
| New message | Neue Nachricht | Menu bar and compose title; follows Message = Nachricht. Not "Neue Mail". |
| Outbox | Postausgang | Local queue of messages waiting to leave; "Outbox is empty" = "Der Postausgang ist leer"; "Open Outbox" = "Postausgang öffnen". Not "Ausgang", not "Warteschlange", and not "Geplant". |
| Scheduled | Geplant | Mailbox for Outbox messages that wait for a send time; "Send later" = "Später senden"; "Scheduled for 15:00" = "Geplant für 15:00". Never "Zurückgestellt" (that is Snooze). |
| Snooze | Zurückstellen | Verb; view/mailbox "Zurückgestellt"; unsnooze "Jetzt zurück in den Posteingang" (owner's words). Hyprpost has no snooze in the UI today: do not use "Zurückgestellt" for Scheduled. Not "Schlummern". |
| Send | Senden | Button; "Sending…" = "Wird gesendet…"; "Send later" = "Später senden"; "Send and archive" = "Senden und archivieren". Past/status is "Gesendet". |
| Sync | Abgleich / abgleichen | Noun "der Abgleich": "Abgleich läuft…", "Abgleich fehlgeschlagen", "Sync window" = "Abgleichzeitraum"; verb "abgleichen"; "Synced just now" = "Gerade abgeglichen". Never "Sync" and never "Synchronisierung". |
| Reply | Antworten | Button and action, infinitive. "Reply all" = "Allen antworten"; "Reply to list" = "An Liste antworten"; noun "Default reply" = "Standardantwort"; "Reply moved" = "Antwort verschoben". |
| Forward | Weiterleiten | Button and action; "Forward as attachment" = "Als Anhang weiterleiten"; "Forwarded message" = "Weitergeleitete Nachricht". `Fwd:` stays in the code. |
| Reminder (mail) | Erinnerung | "Remind me if no reply" = "Erinnern, wenn keine Antwort kommt"; "Cancel if someone replies" = "Abbrechen, wenn jemand antwortet". Not "Nachfassen" and not "Zurückstellen". |
| Undo | Rückgängig | Toast button "Rückgängig"; "Undo: %1" = "Rückgängig: %1"; setting "Undo send" = "Senden rückgängig". Not "Zurück" and not "Widerrufen". |
| Discard | Verwerfen | Draft or changes; "Discard draft" = "Entwurf verwerfen"; toast "Entwurf verworfen"; "Discard the changes…?" = "Änderungen verwerfen?". Not "Löschen". |
| Done | Fertig | Dialog and onboarding confirm (booking, agent command, text editor); "Done opens your booking settings." = "Fertig öffnet deine Buchungseinstellungen." Never "Erledigt". |
| Cancel (dialog) | Abbrechen | Dialog, sign-in, upload and picker; "Cancel sign-in" = "Anmeldung abbrechen". Not "Schließen" unless the source says Close. |
| Cancel (booking/event) | Absagen | "Cancel booking" = "Buchung absagen"; "Canceled by you" = "Von dir abgesagt"; "Cancelled event" = "Abgesagter Termin"; booking email type "Cancel" = "Absage"; "Guests will receive a cancellation." = "Gäste bekommen eine Absage." Never "Abbrechen" for a booking or an event. |
| Close | Schließen | Window, dialog, pane, editor; "Close event editor" = "Termin-Editor schließen". Not "Abbrechen", not "Ausblenden". |
| Dismiss | Ausblenden | A notice, warning, banner or offer ("Dismiss" on a calendar notice, the dismissed update offer). Not "Abbrechen" and not "Schließen". |
| Attachment | Anhang | Plural Anhänge, der Anhang. "Attach files" = "Dateien anhängen"; "Remove attachment" = "Anhang entfernen". |
| Calendar | Kalender | Plural Kalender. A named collection of events one account owns; "Show in calendar" = "Im Kalender anzeigen". Not "Agenda" (that is the agenda view) and not "Terminplan". |
| Unified Calendar | Alle Kalender | The built-in screen that shows every account's calendars; window title "Alle Kalender · Hyprpost". Pairs with "Alle Posteingänge". Not the account scope "All accounts" = "Alle Konten", and not "Einheitlicher Kalender". |
| Event | Termin | Plural Termine, der Termin. One entry in a calendar; "New event" = "Neuer Termin"; "Edit event" = "Termin bearbeiten". Not "Ereignis" (Apple's word) and not "Buchung". |
| Occurrence | dieser Termin / Einzeltermin | One date of a recurring event. In actions use "dieser Termin": "Edit this occurrence" = "Nur diesen Termin bearbeiten"; "Changes apply only to this occurrence." = "Änderungen gelten nur für diesen Termin." As a noun use "Einzeltermin" (plural Einzeltermine), for example "Choose 1 to 730 occurrences." = "Wähle 1 bis 730 Einzeltermine." Not "Instanz", not "Wiederholung", not "Vorkommen". |
| Series | Serie | "All events in the series" = "Alle Termine der Serie"; "Series end" = "Ende der Serie"; "This and following events" = "Dieser und alle folgenden Termine". |
| Recurring event | Wiederkehrender Termin | "Repeat" = "Wiederholen"; "Does not repeat" = "Keine Wiederholung"; "Every weekday" = "Jeden Werktag"; "Repeats from %1" = "Wiederholt sich ab %1". |
| All day | Ganztägig | Toggle and label capitalized ("Ganztägig"); adjective lowercase after a date ("Mi., 3. Dez., ganztägig"). Not "Ganzer Tag". |
| Agenda | Agenda | Die Agenda. The calendar's agenda view; keep "Agenda". Not "Terminliste". |
| No events | Keine Termine | Empty state of the agenda view. |
| Nothing on %1 | Nichts am %1 | Agenda gap for one day; `%1` is a formatted day. |
| Nothing on %1 and %2 | Nichts am %1 und %2 | Agenda empty state for two days; `%1` and `%2` are formatted days. Keep both placeholders. |
| Nothing on %1 to %2 | Nichts von %1 bis %2 | Agenda gap for a range of days; `%1` and `%2` are formatted days. Keep both placeholders. |
| Nothing earlier is synced. / Nothing later is synced. | Frühere Termine werden nicht abgeglichen. / Spätere Termine werden nicht abgeglichen. | End lines at the ends of the synced agenda window. |
| Day %1 of %2 | Tag %1 von %2 | Agenda pager; `%1` and `%2` are numbers. |
| Invitation | Einladung | Message with an event file; "Answer invitations" = "Einladungen beantworten"; "Invitation details" = "Einladungsdetails". |
| Going? | Nimmst du teil? | Invitation prompt; keep the question mark. |
| invites you | %1 lädt dich ein | Invitation line in the agenda; `%1` is the organizer's name. |
| Invite (verb) | Einladen | "Invite people" = "Gäste einladen"; "Save & invite" = "Speichern und einladen". |
| Guest / Attendee | Gast / Gäste | App UI uses Guest for calendar attendees; "Add guests" = "Gäste hinzufügen"; "1 guest" = "1 Gast"; "Send to %1 guests?" = "An %1 Gäste senden?". In prose, a Booking's Invitee is "die buchende Person". Never "Teilnehmer". |
| Organizer | Organisator | "Organizer" status and "%1 is the organizer of this event." = "%1 ist Organisator dieses Termins." Not "Gastgeber" (that is the Booking Host). |
| Accepted / Maybe / Declined | Zugesagt / Vielleicht / Abgesagt | Answer statuses; buttons "Yes / Maybe / No" = "Ja / Vielleicht / Nein"; "Your response" = "Deine Antwort"; "Awaiting response" = "Keine Antwort". For a Booking: "Accept" = "Annehmen", "Decline" = "Ablehnen". |
| Conflict (calendar) | Konflikt | An event changed here and on the server; "Show" = "Anzeigen"; "What is different" = "Was anders ist"; "Yours is kept" = "Deine Version bleibt". |
| Keep mine | Meine Version behalten | Conflict button; columns "Mine"/"Theirs" = "Meine Version"/"Deren Version"; loading "Keeping your version…" = "Deine Version wird behalten…"; toast "Kept your version of “%1”" = "„%1“: Deine Version bleibt". The button says "Meine" because the person speaks; the loading text addresses the person ("Deine"). |
| Use theirs | Version von %1 übernehmen | `%1` is the provider name: `Use %1’s` = "Version von Google übernehmen". Loading "Using their version…" = "Version wird übernommen…". No apostrophe in German. |
| Reminder (calendar) | Erinnerung | "Add a reminder" = "Erinnerung hinzufügen"; "1 hour before" = "1 Stunde vorher". Not "Alarm" and not "Benachrichtigung" (the notification is how it shows). |
| Booking | Buchung | Plural Buchungen, die Buchung. One meeting someone books; it becomes an Event ("Termin") in the Host's calendar. "Booking accepted/declined/canceled/moved" = "Buchung bestätigt/abgelehnt/abgesagt/verschoben". "The booking service" = "Der Buchungsdienst". Not "Reservierung". |
| Booking page | Buchungsseite | Public page where people book; "Your page" = "Deine Seite"; "Open your page in the browser" = "Deine Seite im Browser öffnen". Not "Terminseite". |
| Event type | Terminart | Plural Terminarten, die Terminart. Kinds of meeting people book ("30-Minuten-Termin"); "New event type" = "Neue Terminart"; "Event type settings" = "Einstellungen der Terminart". |
| Host | Gastgeber | The person people book. Not "Organisator" (an Event's role) and not "Besitzer". |
| Hours (booking) | Zeiten | Named weekly hours; "Your hours" = "Deine Zeiten"; "Set your hours" = "Zeiten festlegen"; "Working hours" = "Arbeitszeiten"; "Dates with other hours" = "Tage mit anderen Zeiten". Not "Verfügbarkeit". |
| Link | Link | Plural Links, der Link. "Booking link" = "Buchungslink"; "Copy link" = "Link kopieren"; "Single-use link" = "Einmal-Link"; "Link is on" = "Link ist aktiv"; "Booking is off" = "Buchung ist ausgeschaltet". On/Off on a switch is "An/Aus". |
| Settings | Einstellungen | "Settings › Accounts" = "Einstellungen › Konten"; "Open Settings" = "Einstellungen öffnen". Keep `›` with spaces. |
| Notifications | Benachrichtigungen | Settings section and feature; "Desktop notifications" = "Desktop-Benachrichtigungen"; "Email notifications" = "E-Mail-Benachrichtigungen". "Notify about" = "Benachrichtigen bei". |
| Theme | Theme | Das Theme, plural Themes. Colors with a dark and a light version; keep "Theme" (owner's word). Not "Farbschema" (the desktop's) and not "Design" (a signature design is a "Signaturdesign"). |
| Mode | Modus | "Mode: System / Dark / Light" = "Modus: System / Dunkel / Hell". Not "Theme" for dark or light. |
| Density | Zeilenabstand | Label in Settings › Appearance › Mail list. Not "Dichte" and not "Größe" (that is Text › Size). |
| Compact | Kompakt | One value of Zeilenabstand. |
| Comfortable | Großzügig | The other value of Zeilenabstand; "Comfortable adds a subject line." = "Großzügig zeigt zusätzlich die Betreffzeile." |
| Command palette | Befehlspalette | One word. "Command" row word = "Befehl"; "Search actions and keys" = "Aktionen und Kürzel suchen". Not "Kommando". |
| Keyboard shortcut | Tastenkürzel | Plural Tastenkürzel, das Tastenkürzel. Sheet title "Keyboard shortcuts" = "Tastenkürzel"; one shortcut is also "Kürzel". Not "Shortcut". |
| Key (keyboard) | Taste | Plural Tasten, die Taste. Physical key ("Press a key" = "Taste drücken" while recording). Not "Kürzel" (a shortcut) and not "Schlüssel" (an agent key). |
| Key (keymap) | Kürzel | Plural Kürzel, das Kürzel. An entry in the keymap, one or more presses (for example `G, I`); "your own keys" = "eigene Kürzel"; "built-in key" = "festes Kürzel". Not "Taste". |
| Key (agent/API) | Schlüssel | Plural Schlüssel, der Schlüssel. Agent/API key; "Make a new key" = "Neuen Schlüssel erstellen"; heading "Key" = "Schlüssel". Not "Kürzel". |
| Preset | Vorgabe | Keymap preset (Hyperbox, Superhuman, Gmail, Thunderbird) and agent-access preset (Read only, …); owner's word. Not "Vorlage" and not "Layout" (that is the keyboard's). |
| AI | KI | Die KI. German abbreviation: "Use AI in Hyprpost" = "KI in Hyprpost verwenden"; "Ask AI" = "KI fragen"; "AI log" = "KI-Protokoll". Never "AI" in German text. |
| AI tool | KI-Tool | Plural KI-Tools, das KI-Tool. The program on this computer (Claude Code, Codex, OpenCode, Antigravity); label "Tool" = "Tool", in prose "KI-Tool". Not "Anbieter" (the company behind the model). |
| Provider (AI) | Anbieter | Plural Anbieter, der Anbieter. "The agent’s AI provider sees what it reads." = "Der KI-Anbieter des Agenten sieht, was er liest." Not "Tool". |
| Agent | Agent | Plural Agenten, der Agent. AI program that uses Hyprpost through MCP; "Connect an agent" = "Agent verbinden"; "Remove agent" = "Agent entfernen". Not "Bot" and not "Assistent". |
| Agent access | Agentenzugriff | "Turn on agent access" = "Agentenzugriff einschalten"; "Read only" = "Nur lesen"; "Read and organize" = "Lesen und organisieren"; "Everything" = "Alles"; "Custom" = "Eigene Auswahl". |
| MCP | MCP | Stays. "MCP settings" = "MCP-Einstellungen"; "Connect … through MCP" = "… über MCP verbinden". |
| Snippet | Textbaustein | Plural Textbausteine, der Textbaustein (owner's word). "Add a snippet" = "Textbaustein hinzufügen". Not "Vorlage". |
| Signature | Signatur | Plural Signaturen, die Signatur. "Signature design" = "Signaturdesign"; "Signature editor" = "Signatur-Editor"; "Edit signature" = "Signatur bearbeiten". Not "Unterschrift". |
| App password | App-Passwort | Plural App-Passwörter, das App-Passwort. Hyphen; Google's own German. "App password, 16 letters" = "App-Passwort, 16 Buchstaben"; "App passwords need 2-Step Verification." = "App-Passwörter brauchen die Bestätigung in zwei Schritten." Not the account's normal "Passwort", and not "Applikationspasswort". |
| 2-Step Verification | Bestätigung in zwei Schritten | Google's own German label; "Check 2-Step Verification" = "Bestätigung in zwei Schritten prüfen"; "No calendar. Needs 2-Step Verification." = "Kein Kalender. Braucht die Bestätigung in zwei Schritten." |
| Keychain | Schlüsselbund | Der Schlüsselbund. The system's password store: "Hyprpost keeps it in your system keyring." = "Hyprpost speichert es im Schlüsselbund deines Systems."; "sign-in details from the keyring" = "Anmeldedaten aus dem Schlüsselbund". Not "Keychain" in German text. |
| Sign in / Sign-in | Anmelden / Anmeldung | Verb "anmelden": "Sign in again" = "Erneut anmelden"; "Sign in with Google" = "Mit Google anmelden"; "Signed in" = "Angemeldet". Noun "Anmeldung": "Sign-in expired" = "Anmeldung abgelaufen"; "Passwords and sign-ins" = "Passwörter und Anmeldungen". Not "Login" and not "einloggen". |

## Decided by the owner (2026-12-28)

- **Thread:** Thread / Threads.
- **Archive:** Archivieren / Archiv (verb and mailbox).
- **Sync:** Abgleich / abgleichen; "Synced just now" = "Gerade abgeglichen".
- **Unified Inbox / Unified Calendar:** Alle Posteingänge / Alle Kalender. "Go to Unified Inbox" =
  "Zu allen Posteingängen wechseln". The account scope "All accounts" stays "Alle Konten".
- **Occurrence:** "dieser Termin" in actions ("Edit this occurrence" = "Nur diesen Termin
  bearbeiten"; "Changes apply only to this occurrence." = "Änderungen gelten nur für diesen
  Termin."); noun "Einzeltermin" where a noun is needed.
- **Density:** label "Zeilenabstand"; values "Kompakt" / "Großzügig"; "Comfortable adds a subject
  line." = "Großzügig zeigt zusätzlich die Betreffzeile.".
- **New message:** Neue Nachricht.
- **Dismiss:** Ausblenden.
- **Guest / Attendee:** Gast / Gäste.
- **Conflict (Keep mine / Use theirs):** Meine Version behalten / Version von %1 übernehmen. Toast
  "Kept your version of “%1”" = "„%1“: Deine Version bleibt".
- **Event type:** Terminart.
- **Notifications:** Benachrichtigungen.
- **2-Step Verification:** Bestätigung in zwei Schritten.
- **Keychain:** Schlüsselbund.

## Sample translations

Real source strings, chosen to show the tone.

| Kind | English source | German | What it shows |
| --- | --- | --- | --- |
| Button | Move to folder | In Ordner verschieben | Infinitive, no period. On a narrow button "Verschieben"; the full text stays in the tooltip and `Accessible.name`. |
| Tooltip | What AI does, step by step | Was die KI Schritt für Schritt tut | Tooltip on the AI log: KI, no final period, no exclamation mark. |
| Error with a reason | Hyperbox could not write the file. Choose another folder, then export again. | Hyprpost konnte die Datei nicht schreiben. Wähle einen anderen Ordner und exportiere erneut. | Hyprpost is the subject. What happened first, then the next step, with a du-imperative. |
| Setting and description | Undo send / How long sent mail waits, so you can take it back. | Senden rückgängig / So lange wartet eine gesendete Nachricht, damit du sie zurücknehmen kannst. | Owner's word "Senden rückgängig"; no number or time typed into the text. |
| Empty state | Outbox is empty / Mail waits here until it is sent. | Der Postausgang ist leer / Hier warten Nachrichten, bis sie gesendet werden. | One calm short title; Message = Nachricht; Postausgang, not "Geplant". |
| Confirmation | Remove %1? / Hyperbox deletes %1’s mail from this computer and its sign-in details from the keyring. Mail on the server stays. / Remove account / Cancel | %1 entfernen? / Hyprpost löscht die Mails von %1 auf diesem Computer und die Anmeldedaten aus dem Schlüsselbund. Auf dem Server bleiben die Mails. / Konto entfernen / Abbrechen | No apostrophe: "die Mails von %1". Keyring = Schlüsselbund. "Konto entfernen", not "Konto löschen". |
| Notification | Booking accepted. %1 gets an email. | Buchung bestätigt. %1 bekommt eine E-Mail. | Two short sentences. Booking status "bestätigt"; E-Mail with a hyphen. |
| Setup step | Continue in your browser / Allow Hyperbox to see your calendar, then come back. | Im Browser weitermachen / Erlaube Hyprpost, deinen Kalender zu sehen, und komm dann zurück. | Infinitive button; du-imperative; calm, no exclamation mark. |
| Calendar text | This event / This and following events / All events in the series; Changes apply only to this occurrence. | Dieser Termin / Dieser und alle folgenden Termine / Alle Termine der Serie; Änderungen gelten nur für diesen Termin. | Termin = Event; Serie; occurrence uses "dieser Termin" / "Einzeltermin". No "Ereignis". |
| Longer explanation | Hyperbox sends the AI tool only what a task needs. For a signature: your name, address, company and logo, and the signature from your sent mail. Never a message. | Hyprpost gibt dem KI-Tool nur, was ein Auftrag braucht. Für eine Signatur: deinen Namen, deine Adresse, Firma und Logo sowie die Signatur aus deinen gesendeten Mails. Niemals eine Nachricht. | Short sections, a colon instead of a dash. KI-Tool with a hyphen. The last sentence stands alone. |
