#!/usr/bin/env python3
"""Localization workflow for Hyperbox (Qt Linguist .ts files).

    l10n.py update [--lang LANG]        lupdate over crates/app/qml and crates/ui/qml; no line
                                        numbers, stable order, finished translations kept and
                                        vanished entries marked
    l10n.py check [--lang LANG] [--summary]
                                        missing/unfinished texts and placeholder, HTML, ellipsis,
                                        non-breaking-space, keyboard-name and em-dash errors
    l10n.py export AREA [--lang LANG]   JSON for translators: source, context, file, line,
                                        developer comment, maximum useful length (if known) and
                                        the other contexts with the same English source
    l10n.py import FILE [--lang LANG]   write translations from that JSON back into the .ts,
                                        checking every rule first

The `.ts` sources live in `crates/app/i18n/hyperbox_<lang>.ts`; the build embeds their `.qm`.
`update` and `check` are tools for translators, releases and agents, never a build step: an
upstream tree or a tree with missing translations still builds and runs in English.
"""

from __future__ import annotations

import argparse
import collections
import fnmatch
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
I18N_DIR = Path("crates/app/i18n")
QML_DIRS = (Path("crates/app/qml"), Path("crates/ui/qml"))
RUST_DIRS = (Path("crates/app/src"),)
RUST_CONTEXT = "Rust"
# Rust calls that carry a translatable source string: name -> numerus.
RUST_CALLS = {"tr": False, "trn": True, "tr_args": False, "trn_args": True}
# Qt plural forms by primary language, for new numerus messages. An existing numerus message
# with the same language sets the count when there is one.
PLURAL_FORMS = {"de": 2, "en": 2, "fr": 2, "es": 2, "it": 2, "pt": 2, "nl": 2, "sv": 2, "da": 2,
                "nb": 2, "fi": 2, "hu": 2, "tr": 2, "pl": 3, "cs": 3, "ro": 3, "ru": 3}

# The translator packages: every QML file belongs to exactly one. Paths are globs; a leading
# `!` excludes a file matched by an earlier glob. `export all` still exports everything.
AREAS = {
    "accounts": (
        "crates/app/qml/Account*.qml",
        "crates/app/qml/AddAccount.qml",
        "crates/app/qml/AddedCalendars.qml",
        "crates/app/qml/StartupProblem.qml",
        "crates/ui/qml/mail/AccountSwitcher.qml",
        "crates/ui/qml/screen/AccountRow.qml",
        "crates/ui/qml/screen/ServiceList.qml",
    ),
    "ai": (
        "crates/app/qml/Agent*.qml",
        "crates/app/qml/AiPage.qml",
        "crates/app/qml/Signature*.qml",
        "crates/app/qml/ComposeSignature.qml",
        "crates/ui/qml/ai/*.qml",
    ),
    "booking": ("crates/app/qml/Booking*.qml",),
    "calendar": (
        "crates/app/qml/Calendar*.qml",
        "crates/app/qml/EventDetailsCard.qml",
        "crates/app/qml/EventDetailsContent.qml",
        "crates/app/qml/EventDetailsPane.qml",
        "crates/app/qml/Invitation*.qml",
        "crates/ui/qml/calendar/*.qml",
        "crates/ui/qml/overlays/DateTimePicker.qml",
    ),
    "compose": (
        "crates/app/qml/ComposeFlow.qml",
        "crates/app/qml/ComposeWindow.qml",
        "crates/app/qml/Draft*.qml",
        "crates/app/qml/HtmlBody.qml",
        "crates/app/qml/Original*.qml",
        "crates/app/qml/OutgoingCard.qml",
        "crates/app/qml/TextEditorFlow.qml",
        "crates/ui/qml/controls/Attachment*.qml",
        "crates/ui/qml/controls/Button.qml",
        "crates/ui/qml/controls/ColorSwatches.qml",
        "crates/ui/qml/controls/CopyField.qml",
        "crates/ui/qml/controls/Select.qml",
        "crates/ui/qml/controls/Spinner.qml",
        "crates/ui/qml/controls/Tabs.qml",
        "crates/ui/qml/feedback/*.qml",
        "crates/ui/qml/foundation/Format.qml",
        "crates/ui/qml/mail/Compose*.qml",
        "crates/ui/qml/mail/FormatBar.qml",
        "crates/ui/qml/mail/InlineReply.qml",
        "crates/ui/qml/mail/LinkPopover.qml",
        "crates/ui/qml/mail/Reply*.qml",
        "crates/ui/qml/mail/RichTextArea.qml",
        "crates/ui/qml/mail/SendButton.qml",
        "crates/ui/qml/mail/SendStatus.qml",
        "crates/ui/qml/mail/SnippetPicker.qml",
        "crates/ui/qml/mail/SpellCheck.qml",
        "crates/ui/qml/overlays/ComposeForm.qml",
        "crates/ui/qml/overlays/Recipient*.qml",
        "crates/ui/qml/overlays/Autocomplete.qml",
        "crates/ui/qml/overlays/Dialog.qml",
        "crates/ui/qml/overlays/Popover.qml",
        "crates/ui/qml/overlays/SearchAssist.qml",
        "crates/ui/qml/preview/*.qml",
    ),
    "keyboard": (
        "crates/app/qml/Keyboard*.qml",
        "crates/ui/qml/overlays/ShortcutSheet.qml",
        "crates/ui/qml/overlays/CommandPalette.qml",
        "crates/ui/qml/controls/Key*.qml",
        "crates/app/qml/GlobalCommands.qml",
        "crates/app/qml/MacMenuBar.qml",
        "crates/app/qml/MenuBarPanel.qml",
        "crates/app/qml/CommandCenter.qml",
        "crates/app/qml/WindowButtons.qml",
        "crates/app/qml/WrapSwitch.qml",
    ),
    "mail": (
        "crates/ui/qml/mail/*.qml",
        "!crates/ui/qml/mail/AccountSwitcher.qml",
        "!crates/ui/qml/mail/Compose*.qml",
        "!crates/ui/qml/mail/FormatBar.qml",
        "!crates/ui/qml/mail/InlineReply.qml",
        "!crates/ui/qml/mail/LinkPopover.qml",
        "!crates/ui/qml/mail/Reply*.qml",
        "!crates/ui/qml/mail/RichTextArea.qml",
        "!crates/ui/qml/mail/SendButton.qml",
        "!crates/ui/qml/mail/SendStatus.qml",
        "!crates/ui/qml/mail/SnippetPicker.qml",
        "!crates/ui/qml/mail/SpellCheck.qml",
        "crates/app/qml/AppShell.qml",
        "crates/app/qml/Mail*.qml",
        "crates/app/qml/Main.qml",
        "crates/app/qml/Message*.qml",
        "crates/app/qml/Outbox*.qml",
        "crates/app/qml/Reader*.qml",
        "crates/app/qml/SearchAssistant.qml",
        "crates/app/qml/SourceView.qml",
        "crates/app/qml/SpellingMenu.qml",
        "crates/app/qml/ThreadPane.qml",
        "crates/app/qml/ListViewOptions.qml",
        "crates/ui/qml/controls/SearchField.qml",
    ),
    "settings": (
        "crates/app/qml/Settings*.qml",
        "crates/app/qml/Theme*.qml",
        "crates/app/qml/FontChoice.qml",
        "crates/app/qml/FaceStyleChoice.qml",
        "crates/app/qml/FileImport.qml",
        "crates/app/qml/ImportExportPage.qml",
        "crates/app/qml/ImportList.qml",
        "crates/app/qml/SnippetSettings.qml",
        "crates/app/qml/ServerFields.qml",
        "crates/app/qml/TextEditorSettings.qml",
        "crates/app/qml/UpdateFlow.qml",
        "crates/app/qml/UsageDataDialog.qml",
        "crates/app/qml/UpdateStatus.qml",
        "crates/ui/qml/screen/*.qml",
        "!crates/ui/qml/screen/AccountRow.qml",
        "!crates/ui/qml/screen/ServiceList.qml",
    ),
    "rust": ("crates/app/src/**/*.rs",),
    "all": (),
}

LANG_TAGS = {"de": "de_DE", "en": "en_US"}
SKIP_DIRS = set()


class L10nError(Exception):
    pass


# ---- Qt tools -----------------------------------------------------------------------------


def find_tool(name: str) -> Path:
    """Find lupdate or lrelease: the environment, qmake's QT_HOST_BINS, PATH, or a Qt install."""
    env = os.environ.get(name.upper())
    if env and Path(env).is_file():
        return Path(env)
    qmakes = []
    if os.environ.get("QMAKE"):
        qmakes.append(os.environ["QMAKE"])
    qmakes += ["qmake6", "qmake"]
    exe = name + (".exe" if os.name == "nt" else "")
    for key in ("QT_HOST_BINS", "QT_HOST_LIBEXECS"):
        for qmake in qmakes:
            try:
                out = subprocess.run(
                    [qmake, "-query", key], capture_output=True, text=True, check=True
                ).stdout.strip()
            except (OSError, subprocess.CalledProcessError):
                continue
            path = Path(out) / exe
            if path.is_file():
                return path
    found = shutil.which(name) or shutil.which(name + "6")
    if found:
        return Path(found)
    # A developer's Qt install on macOS or Linux, when qmake is not on PATH.
    for pattern in (
        "Qt/*/macos/bin",
        "Qt/*/gcc_64/bin",
        "Qt/*/llvm-mingw_64/bin",
    ):
        for directory in sorted(Path.home().glob(pattern), reverse=True):
            path = directory / exe
            if path.is_file():
                return path
    raise L10nError(
        f"{name} not found: install Qt's Linguist tools (qttools: qt6-tools on Arch, qttools in "
        "Nix, Qt Linguist in the Qt installer) or set QMAKE to a Qt that includes it"
    )


def lang_of_ts(path: Path) -> str:
    stem = path.stem
    if "_" in stem:
        return stem.rsplit("_", 1)[1]
    return stem


def lang_tag(lang: str) -> str:
    return LANG_TAGS.get(lang, lang)


def default_qml_dirs(root: Path) -> list[Path]:
    return [root / d for d in QML_DIRS]


def ts_files(root: Path) -> list[Path]:
    directory = root / I18N_DIR
    if not directory.is_dir():
        return []
    return sorted(directory.glob("*.ts"))


def select_ts(root: Path, lang: str | None) -> Path:
    files = ts_files(root)
    if lang:
        matches = [p for p in files if lang_of_ts(p) == lang]
        if matches:
            return matches[0]
        return root / I18N_DIR / f"hyperbox_{lang}.ts"
    if not files:
        raise L10nError(f"no .ts files in {root / I18N_DIR}; pass --lang")
    if len(files) > 1:
        raise L10nError("more than one language: pass --lang")
    return files[0]


def run_lupdate(
    tool: Path,
    qml_dirs: list[Path],
    out_ts: Path,
    *,
    locations: str = "none",
    target_language: str | None = None,
) -> None:
    missing = [str(d) for d in qml_dirs if not d.is_dir()]
    if missing:
        raise L10nError("QML folder not found: " + ", ".join(missing))
    args = [str(tool), "-silent", "-locations", locations, "-sort-messages"]
    if target_language:
        args += ["-target-language", target_language]
    args += [str(d.resolve()) for d in qml_dirs]
    args += ["-ts", str(out_ts)]
    result = subprocess.run(args, capture_output=True, text=True)
    if result.returncode != 0:
        raise L10nError(
            f"lupdate failed ({result.returncode}):\n{result.stdout}{result.stderr}".rstrip()
        )


# ---- TS model -----------------------------------------------------------------------------


def _message_from_xml(element: ET.Element) -> dict:
    source = element.findtext("source") or ""
    comment = element.findtext("comment") or ""
    extracomment = element.findtext("extracomment") or ""
    numerus = element.get("numerus") == "yes"
    translation_el = element.find("translation")
    type_ = None
    if translation_el is not None:
        type_ = translation_el.get("type")
    forms = translation_el.findall("numerusform") if translation_el is not None else []
    if numerus:
        translation: str | list[str] = [f.text or "" for f in forms]
    else:
        translation = (translation_el.text or "") if translation_el is not None else ""
    message = {
        "source": source,
        "comment": comment,
        "extracomment": extracomment,
        "numerus": numerus,
        "type": type_,
        "translation": translation,
    }
    return message


def parse_ts(path: Path) -> dict:
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError as error:
        raise L10nError(f"{path}: {error}") from error
    contexts: dict[str, list[dict]] = {}
    for context_el in root.findall("context"):
        name = context_el.findtext("name") or ""
        contexts.setdefault(name, []).extend(
            _message_from_xml(m) for m in context_el.findall("message")
        )
    return {
        "version": root.get("version") or "2.1",
        "language": root.get("language"),
        "contexts": contexts,
    }


def _message_sort_key(message: dict):
    translation = message["translation"]
    text = "\u0000".join(translation) if isinstance(translation, list) else translation
    return (
        message["source"],
        message.get("comment") or "",
        message.get("extracomment") or "",
        1 if message.get("type") == "vanished" else 0,
        text,
    )


def serialize_ts(doc: dict) -> str:
    root = ET.Element("TS", {"version": doc.get("version") or "2.1"})
    if doc.get("language"):
        root.set("language", doc["language"])
    for name in sorted(doc["contexts"]):
        messages = sorted(doc["contexts"][name], key=_message_sort_key)
        if not messages:
            continue
        context_el = ET.SubElement(root, "context")
        ET.SubElement(context_el, "name").text = name
        for message in messages:
            attrs = {}
            if message["numerus"]:
                attrs["numerus"] = "yes"
            message_el = ET.SubElement(context_el, "message", attrs)
            ET.SubElement(message_el, "source").text = message["source"]
            if message.get("comment"):
                ET.SubElement(message_el, "comment").text = message["comment"]
            if message.get("extracomment"):
                ET.SubElement(message_el, "extracomment").text = message["extracomment"]
            translation_attrs = {}
            if message.get("type"):
                translation_attrs["type"] = message["type"]
            translation_el = ET.SubElement(message_el, "translation", translation_attrs)
            if message["numerus"]:
                forms = message["translation"]
                if isinstance(forms, str):
                    forms = [forms]
                for form in forms:
                    ET.SubElement(translation_el, "numerusform").text = form
            else:
                translation_el.text = (
                    message["translation"] if isinstance(message["translation"], str) else ""
                )
    ET.indent(root, space="    ")
    return (
        '<?xml version="1.0" encoding="utf-8"?>\n<!DOCTYPE TS>\n'
        + ET.tostring(root, encoding="unicode")
        + "\n"
    )


def write_ts(path: Path, doc: dict) -> bool:
    text = serialize_ts(doc)
    if path.is_file() and path.read_text(encoding="utf-8") == text:
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")
    return True


def key_of(context: str, message: dict):
    return (context, message["source"], message.get("comment") or "")


# ---- Update -------------------------------------------------------------------------------


def update_ts(
    ts_path: Path,
    *,
    root: Path = ROOT,
    qml_dirs: list[Path] | None = None,
    tool: Path | None = None,
    lang: str | None = None,
) -> bool:
    """Runs lupdate over the QML for one .ts, then writes the canonical stable form.

    The Rust messages are read from the app's `tr()`/`trn()` calls and merged into the `Rust`
    context after lupdate: lupdate never sees them, so it cannot mark them vanished. Their own
    vanished entries are kept by the merge.
    """
    tool = tool or find_tool("lupdate")
    qml_dirs = qml_dirs or default_qml_dirs(root)
    ts_path.parent.mkdir(parents=True, exist_ok=True)
    language = lang_of_ts(ts_path) if lang is None else lang
    old_doc = parse_ts(ts_path) if ts_path.is_file() else None
    old_rust = old_doc["contexts"].get(RUST_CONTEXT, []) if old_doc else []
    with tempfile.TemporaryDirectory(prefix="hbx-l10n-") as tmp:
        work = Path(tmp) / ts_path.name
        if old_doc:
            qml_doc = dict(old_doc)
            qml_doc["contexts"] = {
                name: messages
                for name, messages in old_doc["contexts"].items()
                if name != RUST_CONTEXT
            }
            work.write_text(serialize_ts(qml_doc), encoding="utf-8")
        else:
            work.write_text(
                '<?xml version="1.0" encoding="utf-8"?>\n<!DOCTYPE TS>\n'
                f'<TS version="2.1" language="{lang_tag(language)}">\n</TS>\n',
                encoding="utf-8",
            )
        run_lupdate(tool, qml_dirs, work, locations="none")
        doc = parse_ts(work)
        if not doc.get("language"):
            doc["language"] = lang_tag(language)
        rust = extract_rust_messages(root=root)
        forms = _plural_forms(doc, old_doc, doc.get("language") or lang_tag(language))
        merged = _merge_rust_messages(old_rust, rust, forms)
        if merged:
            doc["contexts"][RUST_CONTEXT] = merged
        else:
            doc["contexts"].pop(RUST_CONTEXT, None)
        return write_ts(ts_path, doc)


def update_all(
    *,
    root: Path = ROOT,
    lang: str | None = None,
    qml_dirs: list[Path] | None = None,
    tool: Path | None = None,
) -> list[tuple[Path, bool]]:
    if lang:
        targets = [root / I18N_DIR / f"hyperbox_{lang}.ts"]
    else:
        targets = ts_files(root)
        if not targets:
            raise L10nError(f"no .ts files in {root / I18N_DIR}; pass --lang")
    return [(path, update_ts(path, root=root, qml_dirs=qml_dirs, tool=tool, lang=lang)) for path in targets]


# ---- Extraction with locations (export and check) ----------------------------------------


def _rust_unescape(text: str) -> str:
    """Decodes the escapes of a Rust normal string literal."""
    escapes = {"n": "\n", "r": "\r", "t": "\t", "\\": "\\", '"': '"', "'": "'", "0": "\0"}
    out: list[str] = []
    i = 0
    while i < len(text):
        char = text[i]
        if char != "\\":
            out.append(char)
            i += 1
            continue
        i += 1
        if i >= len(text):
            raise ValueError("unterminated escape")
        esc = text[i]
        if esc in escapes:
            out.append(escapes[esc])
            i += 1
        elif esc == "x" and i + 2 < len(text):
            out.append(chr(int(text[i + 1 : i + 3], 16)))
            i += 3
        elif esc == "u" and i + 1 < len(text) and text[i + 1] == "{":
            end = text.find("}", i + 2)
            if end < 0:
                raise ValueError("bad unicode escape")
            out.append(chr(int(text[i + 2 : end].replace("_", ""), 16)))
            i = end + 1
        elif esc == "\n":
            i += 1
            while i < len(text) and text[i] in " \t\r\n":
                i += 1
        else:
            raise ValueError(f"unknown escape \\{esc}")
    return "".join(out)


def _parse_rust_literal(text: str, index: int) -> tuple[str, int] | None:
    """A Rust string literal at `index`: (decoded value, index after the closing quote)."""
    i = index
    if i < len(text) and text[i] == "b":
        i += 1
    if i < len(text) and text[i] == "r":
        i += 1
        hashes = 0
        while i < len(text) and text[i] == "#":
            hashes += 1
            i += 1
        if i < len(text) and text[i] == '"':
            marker = '"' + "#" * hashes
            end = text.find(marker, i + 1)
            if end < 0:
                return None
            return text[i + 1 : end], end + len(marker)
        return None
    if i >= len(text) or text[i] != '"':
        return None
    i += 1
    raw_start = i
    while i < len(text):
        if text[i] == "\\":
            i += 2
        elif text[i] == '"':
            try:
                return _rust_unescape(text[raw_start:i]), i + 1
            except ValueError:
                return None
        else:
            i += 1
    return None


def _skip_rust_block_comment(text: str, index: int) -> int:
    depth = 1
    i = index + 2
    while i < len(text) and depth:
        if text.startswith("/*", i):
            depth += 1
            i += 2
        elif text.startswith("*/", i):
            depth -= 1
            i += 2
        else:
            i += 1
    return i


def _scan_rust_file(path: Path, root: Path) -> list[dict]:
    text = path.read_text(encoding="utf-8")
    rel = str(path.resolve().relative_to(root.resolve())).replace(os.sep, "/")
    messages: list[dict] = []
    i = 0
    n = len(text)
    while i < n:
        char = text[i]
        if char == "/" and i + 1 < n and text[i + 1] == "/":
            newline = text.find("\n", i)
            i = n if newline < 0 else newline + 1
        elif char == "/" and i + 1 < n and text[i + 1] == "*":
            i = _skip_rust_block_comment(text, i)
        elif char == '"':
            parsed = _parse_rust_literal(text, i)
            i = parsed[1] if parsed else i + 1
        elif char == "'":
            if i + 1 < n and text[i + 1] == "\\":
                end = text.find("'", i + 2)
                i = end + 1 if end >= 0 else i + 1
            elif i + 2 < n and text[i + 2] == "'":
                i += 3
            else:
                i += 1
        elif char.isalpha() or char == "_":
            parsed = _parse_rust_literal(text, i)
            if parsed:
                i = parsed[1]
                continue
            j = i
            while j < n and (text[j].isalnum() or text[j] == "_"):
                j += 1
            ident = text[i:j]
            i = j
            if ident not in RUST_CALLS:
                continue
            k = i
            while k < n and text[k].isspace():
                k += 1
            if k >= n or text[k] != "(":
                continue
            k += 1
            while k < n and text[k].isspace():
                k += 1
            parsed = _parse_rust_literal(text, k)
            if not parsed:
                continue
            source, end = parsed
            after = end
            while after < n and text[after].isspace():
                after += 1
            numerus = RUST_CALLS[ident]
            if after >= n or text[after] not in (")", ","):
                continue
            if numerus and text[after] != ",":
                continue
            line = text.count("\n", 0, k) + 1
            messages.append(
                {
                    "source": source,
                    "comment": "",
                    "extracomment": "",
                    "numerus": numerus,
                    "type": None,
                    "translation": [""] if numerus else "",
                    "context": RUST_CONTEXT,
                    "file": rel,
                    "line": line,
                    "_path": path,
                }
            )
            i = end
        else:
            i += 1
    return messages


def _mask_rust_code(text: str) -> str:
    """Blanks comments and string/char literals with spaces, keeping line breaks and offsets."""
    out = list(text)
    n = len(text)

    def blank(start: int, end: int) -> None:
        for j in range(start, min(end, n)):
            if out[j] != "\n":
                out[j] = " "

    i = 0
    while i < n:
        char = text[i]
        if char == "/" and i + 1 < n and text[i + 1] == "/":
            end = text.find("\n", i)
            end = n if end < 0 else end
            blank(i, end)
            i = end
        elif char == "/" and i + 1 < n and text[i + 1] == "*":
            end = _skip_rust_block_comment(text, i)
            blank(i, end)
            i = end
        elif char == '"':
            parsed = _parse_rust_literal(text, i)
            end = parsed[1] if parsed else i + 1
            blank(i, end)
            i = end
        elif char == "'":
            if i + 1 < n and text[i + 1] == "\\":
                end = text.find("'", i + 2)
                end = end + 1 if end >= 0 else i + 1
                blank(i, end)
                i = end
            elif i + 2 < n and text[i + 2] == "'":
                blank(i, i + 3)
                i += 3
            else:
                i += 1
        else:
            i += 1
    return "".join(out)


def _rust_constant_uses(
    text: str, rel: str
) -> tuple[dict[str, str], list[tuple[str, str, int]]]:
    """String constants defined in a file, and the calls that pass a constant name to tr()."""
    masked = _mask_rust_code(text)
    constants: dict[str, str] = {}
    for match in re.finditer(
        r"\bconst\s+([A-Z][A-Z0-9_]*)\s*:\s*&(?:'static\s+)?str\s*=", masked
    ):
        k = match.end()
        while k < len(text) and text[k].isspace():
            k += 1
        parsed = _parse_rust_literal(text, k)
        if parsed:
            constants[match.group(1)] = parsed[0]
    uses: list[tuple[str, str, int]] = []
    for match in re.finditer(
        r"\b(?:tr|trn|tr_args|trn_args)\s*\(\s*([A-Z][A-Z0-9_]*)\b", masked
    ):
        line = masked.count("\n", 0, match.start()) + 1
        uses.append((match.group(1), rel, line))
    return constants, uses


def extract_rust_messages(*, root: Path = ROOT) -> list[dict]:
    """The messages in the app's `tr()`/`trn()`/`tr_args()`/`trn_args()` calls."""
    found: dict[str, dict] = {}
    constants: dict[str, str] = {}
    constant_uses: list[tuple[str, str, int]] = []
    for directory in RUST_DIRS:
        base = root / directory
        if not base.is_dir():
            continue
        for path in sorted(base.rglob("*.rs")):
            rel = str(path.resolve().relative_to(root.resolve())).replace(os.sep, "/")
            file_constants, file_uses = _rust_constant_uses(
                path.read_text(encoding="utf-8"), rel
            )
            constants.update(file_constants)
            constant_uses.extend(file_uses)
            for message in _scan_rust_file(path, root):
                previous = found.get(message["source"])
                if previous is None:
                    found[message["source"]] = message
                elif previous["numerus"] != message["numerus"]:
                    raise L10nError(
                        f'{message["file"]}:{message["line"]}: "{message["source"]}" is called '
                        "both with and without a plural"
                    )
    for name, rel, line in constant_uses:
        if name not in constants:
            continue
        value = constants[name]
        if value not in found:
            raise L10nError(
                f'{rel}:{line}: tr({name}) uses "{value}", which is not in the Rust catalog; '
                f'add tr("{value}") to a catalog test (external_texts.rs)'
            )
    return sorted(found.values(), key=lambda m: (m["file"], m["line"] or 0, m["source"]))


def _plural_forms(doc: dict | None, old_doc: dict | None, language: str) -> int:
    for candidate in (doc, old_doc):
        if not candidate:
            continue
        for messages in candidate["contexts"].values():
            for message in messages:
                if message.get("numerus") and isinstance(message.get("translation"), list):
                    if message["translation"]:
                        return len(message["translation"])
    primary = language.split("_")[0].lower()
    return PLURAL_FORMS.get(primary, 2)


def _merge_rust_messages(old: list[dict], new: list[dict], forms: int) -> list[dict]:
    """Keeps Rust translations, marks removed ones vanished and adds new ones unfinished."""
    old_by_key = {(m["source"], m.get("comment") or ""): m for m in old}
    seen: set[tuple[str, str]] = set()
    merged: list[dict] = []
    for message in new:
        key = (message["source"], message.get("comment") or "")
        if key in seen:
            continue
        seen.add(key)
        previous = old_by_key.get(key)
        if previous and previous.get("numerus") == message["numerus"]:
            kept = dict(previous)
            if kept.get("type") == "vanished":
                kept["type"] = None
            kept["source"] = message["source"]
            kept["comment"] = message.get("comment") or previous.get("comment") or ""
            kept["extracomment"] = message.get("extracomment") or previous.get("extracomment") or ""
            if kept["numerus"]:
                translations = kept["translation"]
                if not isinstance(translations, list):
                    translations = [translations]
                translations = list(translations)
                while len(translations) < forms:
                    translations.append("")
                kept["translation"] = translations[:forms]
            merged.append(kept)
        else:
            merged.append(
                {
                    "source": message["source"],
                    "comment": message.get("comment") or "",
                    "extracomment": message.get("extracomment") or "",
                    "numerus": message["numerus"],
                    "type": "unfinished",
                    "translation": [""] * forms if message["numerus"] else "",
                }
            )
    for key, previous in old_by_key.items():
        if key in seen:
            continue
        kept = dict(previous)
        kept["type"] = "vanished"
        if kept["numerus"] and not isinstance(kept["translation"], list):
            kept["translation"] = [kept["translation"]]
        merged.append(kept)
    return merged


def extract_messages(
    *,
    root: Path = ROOT,
    qml_dirs: list[Path] | None = None,
    tool: Path | None = None,
) -> list[dict]:
    """The messages in the QML and Rust now, with their first location, from lupdate."""
    tool = tool or find_tool("lupdate")
    qml_dirs = qml_dirs or default_qml_dirs(root)
    # Under the root, so lupdate's relative locations resolve back into it.
    try:
        holder = tempfile.TemporaryDirectory(prefix=".l10n-", dir=root)
    except OSError:
        holder = tempfile.TemporaryDirectory(prefix="hbx-l10n-")
    with holder as tmp:
        work = Path(tmp) / "extract.ts"
        work.write_text(
            '<?xml version="1.0" encoding="utf-8"?>\n<!DOCTYPE TS>\n<TS version="2.1"></TS>\n',
            encoding="utf-8",
        )
        run_lupdate(tool, qml_dirs, work, locations="absolute")
        root_el = ET.parse(work).getroot()
        extracted = []
        for context_el in root_el.findall("context"):
            context = context_el.findtext("name") or ""
            for message_el in context_el.findall("message"):
                message = _message_from_xml(message_el)
                message["context"] = context
                location = None
                location_el = message_el.find("location")
                if location_el is not None:
                    filename = location_el.get("filename") or ""
                    line_text = (location_el.get("line") or "").lstrip("+")
                    try:
                        line = int(line_text)
                    except ValueError:
                        line = None
                    path = (work.parent / filename).resolve()
                    for candidate in ((root / filename).resolve(), (Path.cwd() / filename).resolve()):
                        if not path.is_file() and candidate.is_file():
                            path = candidate
                    try:
                        rel = path.relative_to(root.resolve())
                        display = str(rel)
                    except ValueError:
                        display = filename
                    location = (display, line, path)
                message["file"] = location[0] if location else ""
                message["line"] = location[1] if location else None
                message["_path"] = location[2] if location else None
                extracted.append(message)
        extracted.extend(extract_rust_messages(root=root))
        return extracted


def _qml_comment_and_max(message: dict) -> tuple[str, int | None]:
    """The nearest developer comment above the qsTr() line and an `l10n-max: N` annotation."""
    path: Path | None = message.get("_path")
    line = message.get("line")
    if not path or not line:
        return message.get("extracomment") or "", None
    try:
        lines = path.read_text(encoding="utf-8").splitlines()
    except OSError:
        return message.get("extracomment") or "", None
    index = max(0, min(len(lines) - 1, line - 1))
    max_length = None
    for candidate in [lines[index]] + list(reversed(lines[max(0, index - 4) : index])):
        found = re.search(r"l10n-max\s*[:=]\s*(\d+)", candidate)
        if found and max_length is None:
            max_length = int(found.group(1))
    # A contiguous block of // comments directly above the line.
    comments: list[str] = []
    j = index - 1
    while j >= 0:
        stripped = lines[j].strip()
        if stripped.startswith("//"):
            text = stripped[2:].strip()
            if text and not re.match(r"^[%:~]|^l10n-max\b", text):
                comments.append(text)
            j -= 1
            continue
        break
    above = " ".join(reversed(comments)).strip()
    comment = above or (message.get("extracomment") or "").strip()
    if not comment:
        source_line = lines[index]
        trailing = re.search(r"//\s*(.+)$", source_line)
        if trailing:
            comment = trailing.group(1).strip()
    return comment, max_length


def _limits(root: Path) -> dict:
    path = root / I18N_DIR / "limits.json"
    if not path.is_file():
        return {}
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}


def _max_length(root: Path, context: str, source: str, annotation: int | None) -> int | None:
    if annotation is not None:
        return annotation
    limits = _limits(root)
    if isinstance(limits.get(context), dict) and isinstance(limits[context].get(source), int):
        return limits[context][source]
    value = limits.get(f"{context}/{source}")
    return value if isinstance(value, int) else None


def _area_files(area: str, root: Path, qml_dirs: list[Path]) -> set[str] | None:
    """Relative paths in `area`, or None for everything."""
    if area == "all":
        return None
    if area.lower() == "rust":
        files = set()
        for directory in RUST_DIRS:
            base = root / directory
            if not base.is_dir():
                continue
            for path in sorted(base.rglob("*.rs")):
                try:
                    rel = str(path.resolve().relative_to(root.resolve())).replace(os.sep, "/")
                except ValueError:
                    rel = str(path)
                files.add(rel)
        return files
    candidate = Path(area)
    if candidate.is_absolute():
        candidate = candidate.resolve()
        try:
            candidate = candidate.relative_to(root.resolve())
        except ValueError:
            pass
    elif (root / candidate).exists():
        pass
    else:
        candidate = None
    if candidate is not None:
        target = root / candidate
        if target.is_file():
            return {str(candidate).replace(os.sep, "/")}
        files = set()
        for path in sorted(target.rglob("*.qml")):
            try:
                rel = str(path.resolve().relative_to(root.resolve())).replace(os.sep, "/")
            except ValueError:
                rel = str(path)
            files.add(rel)
        return files
    patterns = AREAS.get(area.lower())
    files = set()
    for directory in qml_dirs:
        for path in sorted(directory.rglob("*.qml")):
            try:
                rel = str(path.resolve().relative_to(root.resolve())).replace(os.sep, "/")
            except ValueError:
                rel = str(path)
            if patterns is None:
                if area.lower() in rel.lower():
                    files.add(rel)
                continue
            included = [p for p in patterns if not p.startswith("!")]
            excluded = [p[1:] for p in patterns if p.startswith("!")]
            if any(fnmatch.fnmatch(rel.lower(), p.lower()) for p in included) and not any(
                fnmatch.fnmatch(rel.lower(), p.lower()) for p in excluded
            ):
                files.add(rel)
    return files


def export_area(
    area: str,
    *,
    root: Path = ROOT,
    lang: str | None = None,
    qml_dirs: list[Path] | None = None,
    tool: Path | None = None,
) -> dict:
    ts_path = select_ts(root, lang)
    language = lang_of_ts(ts_path)
    ts_doc = parse_ts(ts_path) if ts_path.is_file() else {"contexts": {}}
    translations = {}
    for context, messages in ts_doc["contexts"].items():
        for message in messages:
            if message.get("type") == "vanished":
                continue
            translations[key_of(context, message)] = message
    extracted = extract_messages(root=root, qml_dirs=qml_dirs, tool=tool)
    area_files = _area_files(area, root, qml_dirs or default_qml_dirs(root))
    by_source = {}
    for message in extracted:
        by_source.setdefault(message["source"], []).append(message)
    strings = []
    for message in extracted:
        if area_files is not None and message["file"] not in area_files:
            continue
        ts_message = translations.get(key_of(message["context"], message))
        translation = ts_message["translation"] if ts_message else (
            [] if message["numerus"] else ""
        )
        if message["context"] == RUST_CONTEXT:
            comment, annotation = message.get("comment") or "", None
        else:
            comment, annotation = _qml_comment_and_max(message)
        entry = {
            "source": message["source"],
            "context": message["context"],
            "translation": translation,
            "comment": comment,
            "file": message["file"],
            "line": message["line"],
            "maxLength": _max_length(
                root, message["context"], message["source"], annotation
            ),
        }
        if message.get("comment"):
            entry["disambiguation"] = message["comment"]
        if message["numerus"]:
            entry["numerus"] = True
        others = [
            {"context": other["context"], "file": other["file"], "line": other["line"]}
            for other in by_source.get(message["source"], [])
            if other["context"] != message["context"]
        ]
        if others:
            entry["duplicates"] = sorted(
                others, key=lambda item: (item["context"], item["file"], item["line"] or 0)
            )
        strings.append(entry)
    strings.sort(key=lambda e: (e["file"], e["line"] or 0, e["context"], e["source"]))
    return {"language": language, "area": area, "strings": strings}


# ---- Validation and check -----------------------------------------------------------------


PLACEHOLDER = re.compile(r"%(?:L)?(\d+|n)")
HTML_TAG = re.compile(r"<[^>]+>")
KEY_NAME = (
    r"(?:F\d{1,2}|Enter|Return|Esc|Escape|Tab|Space|Backspace|Delete|Up|Down|Left|Right"
    r"|Home|End|PageUp|PageDown|[A-Za-z0-9]|[+\-\[\]\\;/,.'`])"
)
KEY_CHORD = re.compile(
    rf"(?<!\w)(?:Ctrl|Alt|Shift|Meta|Cmd|⌘|⌥|⇧)(?:\s*[+ ]\s*{KEY_NAME}(?!\w))+"
)
KEY_MODIFIER = re.compile(r"\b(?:Ctrl|Alt|Shift|Meta|Cmd)\b|[⌘⌥⇧]")
KEY_ESC = re.compile(r"\bEsc\b")
KBD = re.compile(r"<kbd>(.*?)</kbd>", re.DOTALL)


def keyboard_names(text: str) -> list[str]:
    """Key names and chords that must stay exactly as in the source."""
    names = [f"kbd:{m.group(1)}" for m in KBD.finditer(text)]
    names += KEY_CHORD.findall(text)
    names += KEY_MODIFIER.findall(text)
    names += KEY_ESC.findall(text)
    return sorted(names)


def validate_translation(source: str, translation: str) -> list[str]:
    """Problems with one translated text: placeholders, HTML, ellipsis, NBSP, keys, em dash."""
    errors: list[str] = []
    if "—" in translation:
        errors.append("em dash (use a comma or a colon)")
    source_placeholders = collections.Counter(PLACEHOLDER.findall(source))
    translation_placeholders = collections.Counter(PLACEHOLDER.findall(translation))
    if source_placeholders != translation_placeholders:
        errors.append(
            f"placeholder mismatch (source {sorted(source_placeholders.elements())}, "
            f"translation {sorted(translation_placeholders.elements())})"
        )
    source_tags = collections.Counter(HTML_TAG.findall(source))
    translation_tags = collections.Counter(HTML_TAG.findall(translation))
    if source_tags != translation_tags:
        errors.append("HTML tag mismatch")
    if source.count("…") != translation.count("…"):
        errors.append("ellipsis … mismatch")
    if source.count("\u00a0") != translation.count("\u00a0"):
        errors.append("non-breaking space mismatch")
    source_keys = keyboard_names(source)
    translation_keys = keyboard_names(translation)
    # Only texts that name keys must keep them; plain words such as German "Alt" are not keys.
    if source_keys and source_keys != translation_keys:
        errors.append(
            f"keyboard name mismatch (source {source_keys}, translation {translation_keys})"
        )
    return errors


def validate_message(message: dict) -> list[str]:
    """Checks one .ts message (a single text or every plural form)."""
    if message["numerus"]:
        forms = message["translation"]
        if not isinstance(forms, list):
            forms = [forms]
        errors = []
        for index, form in enumerate(forms, 1):
            if form == "":
                continue
            for error in validate_translation(message["source"], form):
                errors.append(f"form {index}: {error}")
        return errors
    translation = message["translation"]
    if not translation:
        return []
    return validate_translation(message["source"], translation)


def _is_unfinished(message: dict) -> bool:
    if message.get("type") == "unfinished":
        return True
    translation = message["translation"]
    if message["numerus"]:
        forms = translation if isinstance(translation, list) else [translation]
        return not forms or any(form == "" for form in forms)
    return not translation


def check_language(
    ts_path: Path,
    extracted: list[dict],
    *,
    root: Path = ROOT,
) -> dict:
    ts_doc = parse_ts(ts_path)
    active: dict[tuple, dict] = {}
    vanished: set[tuple] = set()
    for context, messages in ts_doc["contexts"].items():
        for message in messages:
            key = key_of(context, message)
            if message.get("type") == "vanished":
                vanished.add(key)
            else:
                active[key] = message
    missing: list[str] = []
    unfinished: list[str] = []
    invalid: list[str] = []
    for message in extracted:
        key = key_of(message["context"], message)
        if key not in active:
            where = message["file"] + (f":{message['line']}" if message.get("line") else "")
            missing.append(f'{message["context"]}: "{message["source"]}" ({where})')
    for key, message in active.items():
        context, source, _ = key
        if _is_unfinished(message):
            unfinished.append(f'{context}: "{source}"')
        elif message.get("type") == "unfinished":
            unfinished.append(f'{context}: "{source}"')
        for error in validate_message(message):
            invalid.append(f'{context}: "{source}" -> {error}')
    return {
        "path": ts_path,
        "missing": missing,
        "unfinished": unfinished,
        "invalid": invalid,
    }


def check_all(
    *,
    root: Path = ROOT,
    lang: str | None = None,
    qml_dirs: list[Path] | None = None,
    tool: Path | None = None,
) -> list[dict]:
    targets = [select_ts(root, lang)] if lang else ts_files(root)
    if not targets:
        raise L10nError(f"no .ts files in {root / I18N_DIR}")
    extracted = extract_messages(root=root, qml_dirs=qml_dirs, tool=tool)
    return [check_language(path, extracted, root=root) for path in targets]


# ---- Import -------------------------------------------------------------------------------


def import_translations(
    payload: dict | list,
    *,
    root: Path = ROOT,
    lang: str | None = None,
    ts_path: Path | None = None,
) -> tuple[int, list[str]]:
    if isinstance(payload, dict):
        entries = payload.get("strings", [])
        lang = lang or payload.get("language")
    else:
        entries = payload
    if not isinstance(entries, list):
        raise L10nError("import JSON must be an object with a strings list")
    target = ts_path or select_ts(root, lang)
    doc = parse_ts(target) if target.is_file() else None
    if doc is None:
        raise L10nError(f"{target}: no such .ts file")
    index: dict[tuple, list[tuple[str, dict]]] = {}
    for context, messages in doc["contexts"].items():
        for message in messages:
            if message.get("type") == "vanished":
                continue
            index.setdefault((context, message["source"]), []).append((context, message))
    errors: list[str] = []
    updates: list[tuple[dict, str | list[str]]] = []
    for entry in entries:
        if not isinstance(entry, dict):
            errors.append("entry is not an object")
            continue
        translation = entry.get("translation")
        if translation is None or translation == "" or translation == []:
            continue
        context = entry.get("context", "")
        source = entry.get("source", "")
        candidates = index.get((context, source), [])
        disambiguation = entry.get("disambiguation")
        if disambiguation is not None:
            candidates = [c for c in candidates if c[1].get("comment") == disambiguation]
        if len(candidates) != 1:
            errors.append(
                f'{context}: "{source}" is {"not in" if not candidates else "ambiguous in"} {target.name}'
            )
            continue
        _, message = candidates[0]
        if message.get("type") == "vanished":
            errors.append(f'{context}: "{source}" is vanished')
            continue
        if message["numerus"]:
            if not isinstance(translation, list) or not translation:
                errors.append(f'{context}: "{source}" needs a list of plural forms')
                continue
            expected = len(message["translation"]) if isinstance(message["translation"], list) else 1
            if expected and len(translation) != expected:
                errors.append(f'{context}: "{source}" needs {expected} plural forms')
                continue
            for form in translation:
                if not isinstance(form, str) or not form:
                    errors.append(f'{context}: "{source}" has an empty plural form')
                    continue
                for error in validate_translation(message["source"], form):
                    errors.append(f'{context}: "{source}" -> {error}')
        else:
            if not isinstance(translation, str):
                errors.append(f'{context}: "{source}" needs a text translation')
                continue
            for error in validate_translation(message["source"], translation):
                errors.append(f'{context}: "{source}" -> {error}')
        updates.append((message, translation))
    if errors:
        return 1, errors
    for message, translation in updates:
        message["translation"] = translation
        message["type"] = None
    write_ts(target, doc)
    return 0, []


# ---- CLI ----------------------------------------------------------------------------------


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)

    p_update = sub.add_parser("update", help="run lupdate and write stable .ts files")
    p_update.add_argument("--lang", help="create or update hyperbox_<lang>.ts")

    p_check = sub.add_parser("check", help="report missing, unfinished and invalid translations")
    p_check.add_argument("--lang")
    p_check.add_argument("--summary", action="store_true")

    p_export = sub.add_parser("export", help="write translator JSON for an area")
    p_export.add_argument("area")
    p_export.add_argument("--lang")
    p_export.add_argument("--out")

    p_import = sub.add_parser("import", help="write translator JSON into the .ts file")
    p_import.add_argument("file")
    p_import.add_argument("--lang")

    args = parser.parse_args(argv)
    try:
        if args.command == "update":
            changed = update_all(lang=args.lang)
            for path, wrote in changed:
                print(f"{'updated' if wrote else 'unchanged'} {path.relative_to(ROOT)}")
            return 0
        if args.command == "check":
            results = check_all(lang=args.lang)
            bad = False
            for result in results:
                path = result["path"]
                try:
                    shown = path.relative_to(ROOT)
                except ValueError:
                    shown = path
                print(
                    f"{shown}: {len(result['missing'])} missing, "
                    f"{len(result['unfinished'])} unfinished, "
                    f"{len(result['invalid'])} invalid"
                )
                if result["missing"] or result["unfinished"] or result["invalid"]:
                    bad = True
                if not args.summary:
                    for line in result["missing"]:
                        print(f"  missing: {line}")
                    for line in result["unfinished"]:
                        print(f"  unfinished: {line}")
                    for line in result["invalid"]:
                        print(f"  invalid: {line}")
            return 1 if bad else 0
        if args.command == "export":
            payload = export_area(args.area, lang=args.lang)
            text = json.dumps(payload, ensure_ascii=False, indent=2) + "\n"
            if args.out:
                Path(args.out).write_text(text, encoding="utf-8")
            else:
                sys.stdout.write(text)
            return 0
        if args.command == "import":
            raw = sys.stdin.read() if args.file == "-" else Path(args.file).read_text(encoding="utf-8")
            try:
                payload = json.loads(raw)
            except json.JSONDecodeError as error:
                raise L10nError(f"{args.file}: {error}") from error
            code, errors = import_translations(payload, lang=args.lang)
            for error in errors:
                print(f"error: {error}", file=sys.stderr)
            if code == 0:
                print("imported")
            return code
    except L10nError as error:
        print(f"l10n.py: {error}", file=sys.stderr)
        return 2
    return 2


if __name__ == "__main__":
    sys.exit(main())
