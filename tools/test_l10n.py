#!/usr/bin/env python3
"""Unit tests for tools/l10n.py: python3 tools/test_l10n.py"""

import json
import sys
import tempfile
import textwrap
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import l10n  # noqa: E402


class ValidateTest(unittest.TestCase):
    def test_placeholders_must_match(self):
        self.assertEqual(l10n.validate_translation("Hello %1", "Hallo %1"), [])
        errors = l10n.validate_translation("Hello %1", "Hallo")
        self.assertTrue(any("placeholder" in e for e in errors), errors)
        errors = l10n.validate_translation("%n unread", "%n ungelesen")
        self.assertEqual(errors, [])
        self.assertTrue(any("placeholder" in e for e in l10n.validate_translation("%n unread", "ungelesen")))

    def test_tags_ellipsis_nbsp_keys_and_em_dash(self):
        self.assertTrue(
            any("HTML tag" in e for e in l10n.validate_translation("Open <b>mail</b>", "Mail öffnen"))
        )
        self.assertTrue(any("ellipsis" in e for e in l10n.validate_translation("Save…", "Speichern")))
        self.assertTrue(
            any("non-breaking space" in e for e in l10n.validate_translation("2\u00a0MB", "2 MB"))
        )
        self.assertTrue(
            any(
                "keyboard" in e
                for e in l10n.validate_translation("Press Ctrl Q", "Drücke Strg Q")
            )
        )
        self.assertEqual(l10n.validate_translation("Press Ctrl Q", "Drücke Ctrl Q"), [])
        self.assertEqual(
            l10n.validate_translation("Press Ctrl Enter to send.", "Drücke Ctrl Enter zum Senden."),
            [],
        )
        self.assertTrue(
            any(
                "keyboard" in e
                for e in l10n.validate_translation("Press Ctrl Enter to send.", "Drücke Strg Eingabe.")
            )
        )
        self.assertTrue(any("em dash" in e for e in l10n.validate_translation("Mail", "Mail — neu")))


class UpdateTest(unittest.TestCase):
    def setUp(self):
        try:
            self.tool = l10n.find_tool("lupdate")
        except l10n.L10nError as error:
            self.skipTest(str(error))
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        qml = self.root / "crates/app/qml"
        qml.mkdir(parents=True)
        (self.root / "crates/ui/qml").mkdir(parents=True)
        (qml / "Mail.qml").write_text(
            textwrap.dedent(
                """\
                import QtQuick
                Item {
                    Text { text: qsTr("Hello") }
                    Text { text: qsTr("Bye") }
                    Text { text: qsTr("Old %1") }
                    Text { text: qsTr("New") }
                }
                """
            ),
            encoding="utf-8",
        )
        self.ts = self.root / "crates/app/i18n/hyperbox_de.ts"
        self.ts.parent.mkdir(parents=True)
        self.ts.write_text(
            textwrap.dedent(
                """\
                <?xml version="1.0" encoding="utf-8"?>
                <!DOCTYPE TS>
                <TS version="2.1" language="de_DE">
                <context>
                    <name>Mail</name>
                    <message>
                        <source>Hello</source>
                        <translation>Hallo</translation>
                    </message>
                    <message>
                        <source>Old</source>
                        <translation>Alt</translation>
                    </message>
                </context>
                </TS>
                """
            ),
            encoding="utf-8",
        )

    def tearDown(self):
        self.tmp.cleanup()

    def test_update_keeps_translations_marks_vanished_and_is_stable(self):
        wrote = l10n.update_ts(self.ts, root=self.root, tool=self.tool)
        self.assertTrue(wrote)
        first = self.ts.read_text(encoding="utf-8")
        doc = l10n.parse_ts(self.ts)
        messages = doc["contexts"]["Mail"]
        by_source = {m["source"]: m for m in messages}
        self.assertEqual(by_source["Hello"]["translation"], "Hallo")
        self.assertIsNone(by_source["Hello"]["type"])
        self.assertEqual(by_source["Old"]["type"], "vanished")
        self.assertEqual(by_source["Old"]["translation"], "Alt")
        self.assertEqual(by_source["New"]["type"], "unfinished")
        self.assertNotIn("<location", first)

        wrote_again = l10n.update_ts(self.ts, root=self.root, tool=self.tool)
        self.assertFalse(wrote_again)
        self.assertEqual(self.ts.read_text(encoding="utf-8"), first)

    def test_check_finds_missing_and_unfinished(self):
        l10n.update_ts(self.ts, root=self.root, tool=self.tool)
        # Make one finished translation invalid and leave New unfinished.
        doc = l10n.parse_ts(self.ts)
        doc["contexts"]["Mail"] = [
            message for message in doc["contexts"]["Mail"] if message["source"] != "Bye"
        ]
        for message in doc["contexts"]["Mail"]:
            if message["source"] == "Old %1":
                message["translation"] = "Alt"
                message["type"] = None
        l10n.write_ts(self.ts, doc)
        results = l10n.check_all(root=self.root, lang="de", tool=self.tool)
        self.assertEqual(len(results), 1)
        result = results[0]
        self.assertTrue(any("Old %1" in line for line in result["invalid"]), result)
        self.assertTrue(any("New" in line for line in result["unfinished"]), result)
        self.assertTrue(any("Bye" in line for line in result["missing"]), result)

    def test_export_has_location_comment_and_max_length(self):
        qml = self.root / "crates/app/qml/Mail.qml"
        qml.write_text(
            textwrap.dedent(
                """\
                import QtQuick
                Item {
                    // The greeting shown at the top.
                    // l10n-max: 12
                    Text { text: qsTr("Hello %1") }
                }
                """
            ),
            encoding="utf-8",
        )
        l10n.update_ts(self.ts, root=self.root, tool=self.tool)
        payload = l10n.export_area("mail", root=self.root, lang="de", tool=self.tool)
        entry = next(e for e in payload["strings"] if e["source"] == "Hello %1")
        self.assertEqual(entry["context"], "Mail")
        self.assertTrue(entry["file"].endswith("crates/app/qml/Mail.qml"), entry)
        self.assertEqual(entry["line"], 5)
        self.assertIn("The greeting shown at the top.", entry["comment"])
        self.assertEqual(entry["maxLength"], 12)

        other = self.root / "crates/app/qml/Other.qml"
        other.write_text('import QtQuick\nItem { Text { text: qsTr("Hello %1") } }\n', encoding="utf-8")
        l10n.update_ts(self.ts, root=self.root, tool=self.tool)
        payload = l10n.export_area("mail", root=self.root, lang="de", tool=self.tool)
        entry = next(e for e in payload["strings"] if e["source"] == "Hello %1" and e["context"] == "Mail")
        self.assertEqual(entry["duplicates"][0]["context"], "Other", entry)
        self.assertEqual(entry["duplicates"][0]["line"], 2)

    def test_import_validates_before_writing(self):
        l10n.update_ts(self.ts, root=self.root, tool=self.tool)
        payload = {
            "language": "de",
            "strings": [
                {"context": "Mail", "source": "Hello", "translation": "Hallo"},
                {"context": "Mail", "source": "New", "translation": "Neu"},
            ],
        }
        code, errors = l10n.import_translations(payload, root=self.root, lang="de")
        self.assertEqual((code, errors), (0, []))
        doc = l10n.parse_ts(self.ts)
        by_source = {m["source"]: m for m in doc["contexts"]["Mail"]}
        self.assertEqual(by_source["New"]["translation"], "Neu")
        self.assertIsNone(by_source["New"]["type"])

        # A missing placeholder is refused and nothing changes.
        before = self.ts.read_text(encoding="utf-8")
        bad = {
            "language": "de",
            "strings": [{"context": "Mail", "source": "New", "translation": "Neu %1"}],
        }
        code, errors = l10n.import_translations(bad, root=self.root, lang="de")
        self.assertEqual(code, 1)
        self.assertTrue(any("placeholder" in e for e in errors), errors)
        self.assertEqual(self.ts.read_text(encoding="utf-8"), before)


class PackageTest(unittest.TestCase):
    def test_every_qml_file_with_texts_belongs_to_exactly_one_package(self):
        root = l10n.ROOT
        qml_dirs = l10n.default_qml_dirs(root)
        names = [name for name in l10n.AREAS if name != "all"]
        areas = {name: l10n._area_files(name, root, qml_dirs) for name in names}
        for message in l10n.extract_messages(root=root):
            rel = message["file"]
            hits = [name for name in names if rel in areas[name]]
            self.assertEqual(len(hits), 1, f"{rel}: {hits}")
        self.assertGreaterEqual(len(names), 6)
        self.assertLessEqual(len(names), 8)


if __name__ == "__main__":
    unittest.main(verbosity=2)
