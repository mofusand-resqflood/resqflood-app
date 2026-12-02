"""Unit tests for the inventory checker; no Flutter or third-party tools needed."""

import csv
from pathlib import Path
import tempfile
import unittest

from check_source_files import FIELDS, validate_manifest


class SourceFilesCheckerTest(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.manifest = self.root / "docs/source-files.csv"
        self.manifest.parent.mkdir()

    def source(self, path):
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text("// Test fixture, not an app implementation.\n")

    def entry(self, path="lib/services/shared.dart", role="Resident", mapped=None):
        return {
            "role": role,
            "backlog_path": path,
            "repository_path": mapped or path,
            "type": "Service",
            "module": "Test fixture",
            "purpose": "Verify file coverage",
        }

    def write_inventory(self, rows):
        with self.manifest.open("w", encoding="utf-8", newline="") as handle:
            writer = csv.DictWriter(handle, fieldnames=FIELDS)
            writer.writeheader()
            writer.writerows(rows)

    def errors(self):
        return validate_manifest(self.root, self.manifest)[1]

    def test_shared_file_can_appear_once_for_each_role(self):
        self.source("lib/services/shared.dart")
        self.write_inventory([
            self.entry(role="Resident"),
            self.entry(role="First Responder"),
            self.entry(role="Shelter Manager"),
        ])
        self.assertEqual(self.errors(), [])

    def test_missing_source_is_reported(self):
        self.write_inventory([self.entry()])
        self.assertTrue(any("missing file" in error for error in self.errors()))

    def test_existing_canonical_migration_satisfies_a_renamed_path(self):
        canonical = "supabase/migrations/005_responder_schema.sql"
        self.source(canonical)
        self.write_inventory([self.entry(
            path="supabase/migrations/002_responder_schema.sql",
            mapped=canonical,
        )])
        self.assertEqual(self.errors(), [])

    def test_recreating_a_legacy_migration_is_reported(self):
        legacy = "supabase/migrations/002_responder_schema.sql"
        canonical = "supabase/migrations/005_responder_schema.sql"
        self.source(legacy)
        self.source(canonical)
        self.write_inventory([self.entry(path=legacy, mapped=canonical)])
        self.assertTrue(any("legacy path exists" in error for error in self.errors()))

    def test_duplicate_role_source_entry_is_reported(self):
        self.source("lib/services/shared.dart")
        self.write_inventory([self.entry(), self.entry()])
        self.assertTrue(any("duplicate source entry" in error for error in self.errors()))

    def test_inconsistent_shared_mapping_is_reported(self):
        self.source("lib/services/shared.dart")
        self.source("lib/services/other.dart")
        self.write_inventory([
            self.entry(),
            self.entry(role="Shelter Manager", mapped="lib/services/other.dart"),
        ])
        self.assertTrue(any("inconsistent" in error for error in self.errors()))

    def test_paths_cannot_escape_the_repository(self):
        for path in ("../outside.dart", "/outside.dart", "lib\\outside.dart"):
            with self.subTest(path=path):
                self.write_inventory([self.entry(path=path)])
                self.assertTrue(any("inside the repository" in error for error in self.errors()))

    def test_unknown_roles_and_types_are_reported(self):
        self.source("lib/services/shared.dart")
        row = self.entry(role="Unknown role")
        row["type"] = "Unknown type"
        self.write_inventory([row])
        errors = self.errors()
        self.assertTrue(any("unknown role" in error for error in errors))
        self.assertTrue(any("unknown source type" in error for error in errors))

    def test_invalid_headers_and_empty_inventories_are_reported(self):
        self.manifest.write_text("incorrect,columns\n")
        self.assertTrue(any("Inventory columns" in error for error in self.errors()))
        self.write_inventory([])
        self.assertTrue(any("no source-file entries" in error for error in self.errors()))

    def test_incomplete_and_extra_columns_are_reported(self):
        for values in ("Resident,lib/a.dart", ",".join(["value"] * 7)):
            with self.subTest(values=values):
                self.manifest.write_text(
                    ",".join(FIELDS) + "\n" + values + "\n"
                )
                self.assertTrue(any("every column" in error for error in self.errors()))

    def test_missing_inventory_is_reported(self):
        self.assertTrue(any("Cannot read inventory" in error for error in self.errors()))


if __name__ == "__main__":
    unittest.main()
