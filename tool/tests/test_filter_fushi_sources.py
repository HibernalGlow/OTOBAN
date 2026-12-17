import importlib.util
import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[1] / "filter_fushi_sources.py"
SPEC = importlib.util.spec_from_file_location("filter_fushi_sources", SCRIPT)
FILTER = importlib.util.module_from_spec(SPEC)
assert SPEC.loader is not None
SPEC.loader.exec_module(FILTER)


class SafeRepoPathTests(unittest.TestCase):
    def test_accepts_relative_source_path(self):
        self.assertEqual(FILTER.safe_repo_path("native/web_core/src/lib.rs").as_posix(),
                         "native/web_core/src/lib.rs")

    def test_rejects_absolute_and_parent_paths(self):
        for value in ("/tmp/file", "../secret", "native/../../secret"):
            with self.subTest(value=value), self.assertRaises(ValueError):
                FILTER.safe_repo_path(value)

    def test_rejects_archive_path_traversal(self):
        import io
        import tarfile

        data = io.BytesIO()
        with tarfile.open(fileobj=data, mode="w") as archive:
            info = tarfile.TarInfo("../../outside")
            info.size = 1
            archive.addfile(info, io.BytesIO(b"x"))
        with tempfile.TemporaryDirectory() as temp:
            with self.assertRaises(ValueError):
                FILTER.extract_archive(data.getvalue(), Path(temp) / "stage")

    def test_excluded_article_inputs_are_removed_from_expected_vectors(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            expected = root / "native/fushi_web_core/tests/vectors/article/expected.json"
            expected.parent.mkdir(parents=True)
            expected.write_text(
                json.dumps(
                    {
                        "note": "upstream note",
                        "cases": [
                            {"file": "private.html"},
                            {"file": "synthetic.html"},
                        ],
                    }
                ),
                encoding="utf-8",
            )
            FILTER.prune_excluded_article_vectors(
                root,
                [
                    FILTER.safe_repo_path(
                        "native/fushi_web_core/tests/vectors/article/inputs/private.html"
                    )
                ],
            )
            result = json.loads(expected.read_text(encoding="utf-8"))
            self.assertEqual(result["cases"], [{"file": "synthetic.html"}])
            self.assertIn("synthetic article vectors", result["note"])


class FilterSyncTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.source = self.root / "source"
        self.source.mkdir()
        subprocess.run(["git", "init", "--quiet", "--initial-branch=main", str(self.source)],
                       check=True)
        subprocess.run(["git", "-C", str(self.source), "config", "user.name", "Filter Test"],
                       check=True)
        subprocess.run(["git", "-C", str(self.source), "config", "user.email", "filter@example.test"],
                       check=True)
        (self.source / "LICENSE").write_text("license\n", encoding="utf-8")
        (self.source / "native/core/src/lib.rs").parent.mkdir(parents=True)
        (self.source / "native/core/src/lib.rs").write_text("pub fn value() -> u8 { 7 }\n",
                                                             encoding="utf-8")
        (self.source / "native/core/src/private.html").write_text("excluded\n", encoding="utf-8")
        (self.source / "native/core/target/cache.bin").parent.mkdir(parents=True)
        (self.source / "native/core/target/cache.bin").write_bytes(b"generated")
        subprocess.run(["git", "-C", str(self.source), "add", "LICENSE", "native/core"],
                       check=True)
        subprocess.run(["git", "-C", str(self.source), "commit", "--quiet", "-m", "fixture"],
                       check=True)
        self.revision = subprocess.run(
            ["git", "-C", str(self.source), "rev-parse", "HEAD"],
            check=True, stdout=subprocess.PIPE, text=True,
        ).stdout.strip()
        self.manifest = {
            "repository": "https://example.test/upstream.git",
            "ref": "main",
            "revision": self.revision,
            "snapshot_root": "upstream/fushi",
            "paths": ["LICENSE", "native/core"],
        }

    def tearDown(self):
        self.temp.cleanup()

    def test_sync_writes_only_filtered_paths_and_check_is_read_only(self):
        with patch.object(FILTER, "ROOT", self.root / "otoban"):
            self.assertTrue(FILTER.sync(self.source, self.manifest, check_only=False))
            target = self.root / "otoban/upstream/fushi"
            self.assertTrue((target / "LICENSE").is_file())
            self.assertTrue((target / "native/core/src/lib.rs").is_file())
            self.assertFalse((target / ".git").exists())
            self.assertTrue(FILTER.sync(self.source, self.manifest, check_only=True))
            (target / "native/core/src/lib.rs").write_text("modified\n", encoding="utf-8")
            self.assertFalse(FILTER.sync(self.source, self.manifest, check_only=True))

    def test_missing_upstream_path_fails_before_sync(self):
        manifest = {**self.manifest, "paths": ["missing/path"]}
        with patch.object(FILTER, "ROOT", self.root / "otoban"):
            with self.assertRaises(subprocess.CalledProcessError):
                FILTER.sync(self.source, manifest, check_only=False)

    def test_exclusions_are_applied_and_recorded(self):
        manifest = {
            **self.manifest,
            "exclude_paths": ["native/core/src/private.html"],
            "transformations": ["test-filter"],
        }
        with patch.object(FILTER, "ROOT", self.root / "otoban"):
            self.assertTrue(FILTER.sync(self.source, manifest, check_only=False))
            target = self.root / "otoban/upstream/fushi"
            self.assertFalse((target / "native/core/src/private.html").exists())
            self.assertFalse((target / "native/core/target/cache.bin").exists())
            metadata = (target / "otoban-upstream.json").read_text(encoding="utf-8")
            self.assertIn("native/core/src/private.html", metadata)
            self.assertIn("test-filter", metadata)

    def test_sync_preserves_local_generated_directories(self):
        with patch.object(FILTER, "ROOT", self.root / "otoban"):
            self.assertTrue(FILTER.sync(self.source, self.manifest, check_only=False))
            target = self.root / "otoban/upstream/fushi"
            caches = {
                ".dart_tool/pub/cache.bin": b"dart",
                "native/core/target/debug/cache.bin": b"cargo",
                "native/core/build/cache.bin": b"build",
                "packages/demo/__pycache__/cache.bin": b"python",
            }
            for relative, content in caches.items():
                path = target / relative
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(content)

            self.assertTrue(FILTER.sync(self.source, self.manifest, check_only=False))
            for relative, content in caches.items():
                self.assertEqual((target / relative).read_bytes(), content)

    def test_adapted_required_symbols_checked_and_exported(self):
        dest_rel = "packages/demo/adapted.dart"
        manifest = {
            **self.manifest,
            "adapted_sources": [
                {
                    "source": "native/core/src/lib.rs",
                    "destination": dest_rel,
                    "required_symbols": ["pub fn value"],
                }
            ],
        }
        with patch.object(FILTER, "ROOT", self.root / "otoban"):
            dest_file = self.root / "otoban" / dest_rel
            dest_file.parent.mkdir(parents=True, exist_ok=True)
            dest_file.write_text("// adapted\n", encoding="utf-8")
            self.assertTrue(FILTER.sync(self.source, manifest, check_only=False))
            self.assertTrue(FILTER.sync(self.source, manifest, check_only=True))

            export_dir = self.root / "exported"
            count = FILTER.export_adapted_sources(self.source, manifest, export_dir)
            self.assertEqual(count, 1)
            self.assertTrue((export_dir / "native/core/src/lib.rs").is_file())

            dest_file.unlink()
            self.assertFalse(FILTER.sync(self.source, manifest, check_only=True))

            bad_manifest = {
                **manifest,
                "adapted_sources": [
                    {
                        "source": "native/core/src/lib.rs",
                        "destination": dest_rel,
                        "required_symbols": ["renamed_upstream_symbol"],
                    }
                ],
            }
            with self.assertRaises(ValueError):
                FILTER.sync(self.source, bad_manifest, check_only=True)


if __name__ == "__main__":
    unittest.main()
