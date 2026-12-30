//! Finished English texts from crates without Qt (core, sync, backends, booking, tokens) and
//! from internal errors. They are translated here at the app boundary by looking up the English
//! text as it is: `tr(source)` finds the catalog entry, and an unknown text stays English.
//! Formatted texts use a template: the app parses the known English shape and fills the translated
//! template with the same values.

use hyperbox_core::contract::{Blocked, Error};

use crate::i18n::{tr, tr_args};

/// Translates a finished English text: a catalog lookup first, then the known formatted shapes.
/// An unknown text stays English.
pub fn text(source: &str) -> String {
    if source.is_empty() {
        return String::new();
    }
    let translated = tr(source);
    if translated != source {
        return translated;
    }
    if let Some(inner) = source.strip_prefix("sign-in failed: ") {
        let inner = text(inner);
        return tr_args("sign-in failed: %1", &[&inner]);
    }
    if let Some(inner) = source.strip_prefix("offline: ") {
        let inner = text(inner);
        return tr_args("offline: %1", &[&inner]);
    }
    if let Some(inner) = source.strip_prefix("server error: ") {
        let inner = text(inner);
        return tr_args("server error: %1", &[&inner]);
    }
    if let Some(inner) = source.strip_prefix("refused by the server: ") {
        let inner = text(inner);
        return tr_args("refused by the server: %1", &[&inner]);
    }
    if let Some(inner) = source.strip_prefix("sync must start again: ") {
        let inner = text(inner);
        return tr_args("sync must start again: %1", &[&inner]);
    }
    if let Some(inner) = source.strip_prefix("not found: ") {
        let inner = text(inner);
        return tr_args("not found: %1", &[&inner]);
    }
    if let Some(inner) = source.strip_prefix("cannot parse message: ") {
        let inner = text(inner);
        return tr_args("cannot parse message: %1", &[&inner]);
    }
    if let Some(inner) = source.strip_prefix("storage: ") {
        let inner = text(inner);
        return tr_args("storage: %1", &[&inner]);
    }
    if source == "the disk is full" {
        return tr("the disk is full");
    }
    if source == "sign-ins need a file with a password" {
        return tr("sign-ins need a file with a password");
    }
    if let Some(detail) = source.strip_prefix("the file is damaged: ") {
        let detail = text(detail);
        return tr_args("the file is damaged: %1", &[&detail]);
    }
    if let Some(rest) = source.strip_prefix("No ")
        && let Some(issuer) = rest.strip_suffix(" sign-in is saved for this account.")
    {
        return tr_args("No %1 sign-in is saved for this account.", &[&issuer]);
    }
    if let Some(base) = source.strip_suffix(" Your version is kept.") {
        let base = text(base);
        return tr_args("%1 Your version is kept.", &[&base]);
    }
    if let Some(what) = source
        .strip_prefix("The file has no ")
        .and_then(|rest| rest.strip_suffix('.'))
    {
        let what = text(what);
        return tr_args("The file has no %1.", &[&what]);
    }
    if let Some(inner) = source.strip_prefix("Hyperbox cannot send through Microsoft: ") {
        let inner = text(inner);
        return tr_args("Hyperbox cannot send through Microsoft: %1", &[&inner]);
    }
    if let Some(inner) = source.strip_prefix("Hyperbox cannot open Microsoft mail: ") {
        let inner = text(inner);
        return tr_args("Hyperbox cannot open Microsoft mail: %1", &[&inner]);
    }
    if let Some(rest) = source.strip_prefix("The search has ")
        && let Some((words, tail)) = rest.split_once(" words. Use ")
        && let Some(most) = tail.strip_suffix(" words or fewer.")
    {
        return tr_args(
            "The search has %1 words. Use %2 words or fewer.",
            &[&words, &most],
        );
    }
    if let Some(key) = source
        .strip_prefix("Type a value after \"")
        .and_then(|rest| rest.strip_suffix(":\"."))
    {
        return tr_args("Type a value after \"%1:\".", &[&key]);
    }
    if let Some(rest) = source.strip_prefix('"') {
        if let Some((quoted, hint)) = rest.split_once("\" is not known. Use ") {
            let hint = hint.strip_suffix('.').unwrap_or(hint);
            return tr_args("\"%1\" is not known. Use %2.", &[&quoted, &hint]);
        }
        if let Some((quoted, example)) = rest.split_once("\" is not a date. Use a date like ") {
            let example = example.strip_suffix('.').unwrap_or(example);
            return tr_args(
                "\"%1\" is not a date. Use a date like %2.",
                &[&quoted, &example],
            );
        }
    }
    source.to_owned()
}

/// The Display text of a core `Error`, translated: the known prefixes and the inner message.
/// English is unchanged.
pub fn error_text(error: &Error) -> String {
    text(&error.to_string())
}

/// The text for people of a `Blocked` reason (`Error::Blocked` and the account state).
pub fn blocked(reason: Blocked) -> String {
    match reason {
        Blocked::AdminConsent => tr("Your organization's admin must allow Hyperbox first."),
        Blocked::SmtpAuthOff => tr("Your organization turned off sending mail over SMTP."),
        Blocked::TrustChanged => tr("The mail server on this computer shows a new certificate."),
    }
}

/// The label of an imported theme's kind for the import dialog.
pub fn token_kind_label(kind: hyperbox_tokens::import::Kind) -> String {
    use hyperbox_tokens::import::Kind;
    match kind {
        Kind::Hyperbox => tr("A Hyperbox theme"),
        Kind::Kde => tr("A KDE color scheme"),
        Kind::Qt6ct => tr("A qt6ct color scheme"),
        Kind::Base16 => tr("A base16 scheme"),
        Kind::Base24 => tr("A base24 scheme"),
        Kind::Pywal => tr("pywal colors"),
        Kind::Matugen => tr("matugen colors"),
        Kind::Gtk => tr("GTK 4 colors"),
    }
}

#[cfg(test)]
mod catalog {
    use crate::i18n::tr;

    /// Every constant finished text from a crate without Qt that reaches the UI. The calls keep
    /// each text in the Rust catalog; `text()` translates it by looking up the English source.
    #[test]
    fn known_finished_texts_are_in_the_catalog() {
        let _ = [
            // Core contract: errors and archive problems.
            tr("Delivery was not confirmed. Check Sent before you retry."),
            tr("Another device sent, changed or deleted this draft. Check Sent before you retry."),
            tr("Hyperbox could not save what the server answered."),
            tr("This account has no Archive folder. Choose one in Settings › Accounts."),
            tr(
                "The archive folder you chose is not on the server. Choose another in Settings › Accounts.",
            ),
            tr("This account does not support server search."),
            tr("Folder paging is unavailable."),
            tr("Draft sync is unavailable for this account."),
            tr("Gmail cannot search for this literal."),
            tr("Gmail cannot search for is:automated."),
            tr("Select the account before searching Gmail."),
            tr("Hyperbox cannot change events of this calendar yet."),
            tr("This account has no Inbox folder."),
            tr("The folder is not in this account."),
            tr("This account does not sync."),
            tr("This account is not connected."),
            tr("The folder is not in this account."),
            tr("This account has no Inbox folder."),
            // Core sync and calendar texts shown in the app.
            tr(
                "Hyperbox cannot send changes to this calendar yet. Your change is kept on this computer.",
            ),
            tr("This event was deleted on another device."),
            tr("Hyperbox cannot add a video meeting to an event in this calendar."),
            tr("Change the whole series in the provider's own calendar app."),
            tr("Answer this invitation in the provider's own calendar app."),
            tr("This event changed on another device. Your version is kept."),
            tr("The calendar did not accept this change."),
            tr("A calendar repeated a page"),
            tr("This event is no longer available."),
            tr("A stored event of this series is damaged."),
            tr("This event holds a time or a rule that cannot be written."),
            tr(
                "This change names the whole series instead of one occurrence. Open the event again and repeat the change.",
            ),
            tr(
                "Change the following occurrences of this series in the provider's own calendar app.",
            ),
            tr("Hyperbox does not know yet who sends this calendar's invitations."),
            tr("The event changed again while Hyperbox wrote it."),
            tr("Hyperbox cannot read this invitation."),
            tr("Hyperbox cannot write this event."),
            tr("This invitation is gone."),
            tr("The organizer cancelled this event."),
            tr("You are not a guest of this event."),
            tr("Hyperbox cannot write an answer to this invitation."),
            tr("Choose an answer."),
            tr("The deleted messages are gone."),
            tr("The folder of the deleted message is gone. Move the message from Trash."),
            tr("An IMAP message must stay in a folder. Choose a folder to move it to."),
            tr("Microsoft repeated a page of the mail list. Retrying later."),
            tr("The mail list for the move is not complete."),
            tr("The draft changed before it could enter the Outbox."),
            tr("The message is already being sent."),
            tr("The send is no longer active."),
            tr("The message is being sent and cannot be stopped now."),
            tr("The server repeated a sync page. Retrying shortly."),
            tr("Sign in to refresh this folder."),
            tr("A folder page contained a change outside its window."),
            tr("Sign in to search this account."),
            tr("Invalid draft attachment ID."),
            tr("A selected attachment is missing from the draft."),
            tr("This draft is already in the Outbox."),
            tr("This draft attachment is no longer available."),
            tr("Save the draft before sending."),
            tr("Could not read the draft."),
            tr("Connect this account and try again."),
            tr("The attachment cache is open already."),
            tr("The attachment cache is not open."),
            tr("The message has no such attachment."),
            tr("The sync engine is shut down."),
            tr("The account syncs already."),
            tr("The message did not download in time."),
            tr("An expanded message is no longer available."),
            tr("The reply is not in the account it is sent from."),
            tr("The queue has an attachment without a message."),
            // Tokens: theme import and read errors, and the color names in formatted errors.
            tr("The file is larger than 64 KB."),
            tr("It is not a theme."),
            tr("It is not a Hyperbox theme."),
            tr("The theme has no dark or light version."),
            tr("The color list is not valid."),
            tr("The color list is too short."),
            tr("Untitled theme"),
            tr("window color"),
            tr("base00 color"),
            tr("base0D color"),
            tr("base05 color"),
            tr("base08 color"),
            // Booking: failures and demo-service messages.
            tr("Booking cannot reach the service. Your links still work."),
            tr("Booking needs you to sign in again."),
            tr("The booking service is busy. Hyperbox tries again soon."),
            tr("The booking service refused this change."),
            tr("The booking service cannot reach your calendar now."),
            tr("This booking item is gone."),
            tr("Hyperbox could not write this booking change."),
            tr("The booking service sent an answer Hyperbox cannot read."),
            tr("The booking service address is not valid."),
            tr("The calendar sign-in expired."),
            tr("Sign in again."),
            tr("Pick one calendar to add bookings to."),
            tr("Not a schedule."),
            tr("An event type uses this schedule."),
            tr("No such call."),
            // App errors from code shared with agents and logs; the UI translates at its boundary.
            tr("This thread is gone."),
            tr("This message is no longer in this thread."),
            tr("This thread is no longer available."),
            tr("This account is no longer available."),
            tr("Choose a folder in this account."),
            tr("Select a calendar event or calendar."),
            tr("Choose a calendar that you can edit."),
            tr("Enter a title for the event."),
            tr("Choose an end after the start."),
            tr("Enter valid guest addresses."),
            tr("A named time zone is needed for repeating events."),
            tr("This event changed. Reopen it before editing."),
            tr("Enter a valid email address for each guest."),
            tr("Enter an event title."),
            tr("This event changed. Reopen it before continuing."),
            tr("Open the invitation on your own calendar."),
            tr("This action is unavailable for this event."),
            tr("Choose a valid event scope."),
            tr("Refresh this calendar before changing a series."),
            tr("Refresh this occurrence before changing the series."),
            tr("Choose an account for the draft."),
            tr("This draft is no longer available."),
            tr("Open a message in Drafts."),
            tr("The draft is in the Outbox or has already been removed."),
            tr("The draft changed."),
            tr("Its last change is not saved. Open the draft to save it."),
            tr("The draft was not saved."),
            tr("The composer closed."),
            tr("The Hyperbox window is not ready yet. Try again in a moment."),
            tr("The Hyperbox window did not answer. Try again in a moment."),
            // Notification buttons and browser sign-in copy passed through constants.
            tr("Yes"),
            tr("Maybe"),
            tr("No"),
            tr(
                "Google’s sign-in page is open. Approve access there and you will come straight back here.",
            ),
            tr("Waiting for Google…"),
            tr(
                "Microsoft’s sign-in page is open. Sign in there and you will come straight back here.",
            ),
            tr("Waiting for Microsoft…"),
            tr(
                "Fastmail’s sign-in page is open. Sign in there and you will come straight back here.",
            ),
            tr("Waiting for Fastmail…"),
            tr("No answer from the booking service. Check your connection, then try again."),
            // Logo read errors from hyperbox-signature, shown in the signature editor.
            tr("The logo is too large. Use an image of at most 1 MB."),
            tr("Use a PNG, JPEG or GIF image for the logo."),
            tr("Hyperbox could not read this image."),
            tr("The logo is too large. Use an image of at most 2048 px on each side."),
            // The person's own servers: settings validation and image uploads.
            tr("The server address is not valid."),
            tr("The server address must not hold a user name or password."),
            tr(
                "The server address must start with https://. Plain http is allowed only for localhost.",
            ),
            tr("The server address must not hold a path, query or fragment."),
            tr("The upload key is not valid."),
            tr("The sign-up key is not valid."),
            tr("The booking server does not accept this sign-up key."),
            tr("Enter the booking server address first."),
            tr("Enter the booking server address in Settings › Booking first."),
            tr("Enter the booking server's sign-up key in Settings › Booking first."),
            tr("Enter the image server address first."),
            tr("Hyperbox could not save the upload key in your keyring."),
            tr("The image host key or address is not valid."),
        ];
    }
}
