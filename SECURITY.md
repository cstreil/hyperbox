# Security policy

Hyprpost reads your mail, holds your account tokens and opens mail from anyone. A security bug in it can expose all of that, so such bugs are fixed first.

Hyprpost is an independent fork of [Hyperbox](https://github.com/daedlock/hyperbox) by Hossam Saraya, not affiliated with him, Hyprland or Omarchy, under GPL-3.0-or-later. Report a vulnerability in Hyprpost to this fork, not to the original project.

## Supported versions

Only the latest release of this fork gets security fixes. Hyprpost updates itself from this fork's GitHub releases, so a fix reaches every install that is online.

## Report a vulnerability

Do not open a public issue for a security bug.

Report it in private on GitHub: [Report a vulnerability](https://github.com/cstreil/hyprpost/security/advisories/new) (the repository's **Security** tab, then **Report a vulnerability**). Only the maintainer of this fork can see the report.

A vulnerability in the original Hyperbox goes to [the original project](https://github.com/daedlock/hyperbox/security/advisories/new).

Please include:
- the Hyprpost version and your system (Settings › About shows both),
- what an attacker can do, and what they need first (send you a mail, be on your network, run code as you),
- the steps or a sample that shows it. Use test accounts and `example.com` addresses: never send real mail, passwords or tokens.

## What happens next

- The maintainer confirms that the report was received, usually within a few days.
- The maintainer tells you if the bug can be reproduced and how the fix is planned.
- The maintainer fixes it in a new release, then publishes a GitHub security advisory. The advisory names you, unless you ask not to be named.

Please allow time to release the fix before you publish the details.

## Scope

In scope, for example:
- a mail that runs code, reads files, or loads remote content when the remote content switch blocks it,
- mail parsing, the HTML engine (litehtml) and attachment handling,
- the IMAP, SMTP, Gmail, Microsoft and CalDAV clients (TLS, redirects, untrusted server replies),
- how Hyprpost keeps passwords and tokens (the system keyring: the Secret Service on Linux, the Keychain on macOS, the Credential Manager on Windows),
- the installers and the self-update,
- the booking pages and the usage data endpoint.

Out of scope:
- an attacker who already runs code as your user,
- bugs in your mail provider, your desktop or your system's libraries (report those upstream; tell the maintainer if Hyprpost makes them worse),
- reports from automated scanners with no working example.
