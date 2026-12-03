"""Disposable witnesses for mirror boundaries, malformed entries and vendor integrity."""
from pathlib import Path
import hashlib
import json
import tempfile
import unittest

import manage


class SkillManagementTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="openrc-skills-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.write("tools/skills/catalog.json", json.dumps({"format": "openrc-skill-catalog-v1", "skills": ["openrc-example"]}))
        self.source = ".agents/skills/openrc-example/SKILL.md"
        self.target = ".claude/skills/openrc-example/SKILL.md"
        self.write(self.source, '---\nname: openrc-example\ndescription: "A narrow task: inspect its evidence."\n---\n\n# Run the task\nRead its owner.\n')

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def apply(self):
        changes, _ = manage.mirror_plan(self.root)
        for path, data in changes:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)

    def test_planning_is_read_only_and_complete_mirror_is_stable(self):
        changes, rows = manage.mirror_plan(self.root)
        self.assertEqual(len(changes), 1)
        self.assertEqual(rows[0]["name"], "openrc-example")
        self.assertFalse((self.root / self.target).exists())
        self.apply()
        self.assertEqual(manage.mirror_plan(self.root)[0], [])

    def test_changed_reference_is_mirrored_without_touching_other_skills(self):
        foreign = self.write(".claude/skills/local-helper/SKILL.md", "private content\n")
        review = self.write(".agents/skills/code-review/SKILL.md", "codex only\n")
        ref = self.write(".agents/skills/openrc-example/references/steps.md", "first\n")
        self.apply()
        ref.write_text("second\n")
        self.apply()
        self.assertEqual((self.root / ".claude/skills/openrc-example/references/steps.md").read_text(), "second\n")
        self.assertEqual(foreign.read_text(), "private content\n")
        self.assertEqual(review.read_text(), "codex only\n")
        self.assertFalse((self.root / ".claude/skills/code-review").exists())

    def test_retirement_requires_review_instead_of_deleting_unknown_files(self):
        self.apply()
        unknown = self.write(".claude/skills/openrc-example/notes.md", "keep me\n")
        with self.assertRaisesRegex(ValueError, "mirror-only files"):
            manage.mirror_plan(self.root)
        self.assertEqual(unknown.read_text(), "keep me\n")

    def test_unregistered_project_skill_is_not_implicitly_copied(self):
        self.write(".agents/skills/openrc-local/SKILL.md", "local\n")
        with self.assertRaisesRegex(ValueError, "explicit catalog"):
            manage.mirror_plan(self.root)
        self.assertFalse((self.root / self.target).exists())

    def test_duplicate_catalog_entry_fails(self):
        self.write("tools/skills/catalog.json", json.dumps({"format": "openrc-skill-catalog-v1", "skills": ["openrc-example", "openrc-example"]}))
        with self.assertRaisesRegex(ValueError, "invalid explicit"):
            manage.mirror_plan(self.root)

    def test_invalid_name_and_unfinished_template_fail(self):
        path = self.root / self.source
        original = path.read_text()
        for before, after, reason in (("name: openrc-example", "name: mismatch", "directory mismatch"),
                                      ("Read its owner.", "TODO", "unfinished")):
            with self.subTest(reason=reason):
                path.write_text(original.replace(before, after))
                with self.assertRaisesRegex(ValueError, reason):
                    manage.mirror_plan(self.root)

    def test_description_limit_is_checked(self):
        self.write(self.source, '---\nname: openrc-example\ndescription: "' + "x" * 1025 + '"\n---\nTask\n')
        with self.assertRaisesRegex(ValueError, "description exceeds"):
            manage.mirror_plan(self.root)

    def test_invalid_yaml_and_non_string_descriptions_are_refused(self):
        for value in ("x: y", "'unterminated", "null", "true", '"valid" trailing', ">", "[]"):
            with self.subTest(value=value):
                self.write(self.source, "---\nname: openrc-example\ndescription: " + value + "\n---\nTask\n")
                with self.assertRaises(ValueError):
                    manage.mirror_plan(self.root)

    def test_unparsed_yaml_fields_cannot_bypass_the_restricted_format(self):
        path = self.root / self.source
        path.write_text(path.read_text().replace('---\n\n#', 'compatibility: [invalid\n---\n\n#'))
        with self.assertRaisesRegex(ValueError, "only name and description"):
            manage.mirror_plan(self.root)

    def test_symlink_target_is_refused_before_writing(self):
        outside = self.root / "elsewhere"
        outside.mkdir()
        try:
            (self.root / ".claude").symlink_to(outside, target_is_directory=True)
        except OSError as error:
            self.skipTest(f"symlinks unavailable: {error}")
        with self.assertRaisesRegex(ValueError, "symlink"):
            manage.mirror_plan(self.root)
        self.assertEqual(list(outside.iterdir()), [])

    def make_vendor(self):
        data = b"original upstream content\n"
        self.write("tools/blender/skills/sample/SKILL.md", data.decode())
        self.write("tools/blender/skills-manifest.json", json.dumps({"format": "openrc-vendored-skills-v1", "skills": 1,
                   "files": {"sample/SKILL.md": hashlib.sha256(data).hexdigest()}}))

    def test_vendor_bytes_and_file_set_are_checked(self):
        self.make_vendor()
        self.assertEqual(manage.check_vendor(self.root), 1)
        changed = self.root / "tools/blender/skills/sample/SKILL.md"
        changed.write_text("changed\n")
        with self.assertRaisesRegex(ValueError, "bytes/file set"):
            manage.check_vendor(self.root)

    def test_vendor_reintroduction_to_discovery_is_detected(self):
        self.make_vendor()
        self.write(".agents/skills/sample/SKILL.md", "original upstream content\n")
        with self.assertRaisesRegex(ValueError, "reintroduced"):
            manage.check_vendor(self.root)


if __name__ == "__main__":
    unittest.main()
