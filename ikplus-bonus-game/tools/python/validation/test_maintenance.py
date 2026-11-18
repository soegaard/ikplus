"""Exercise missing README entries, broken links and forbidden Python placement."""
from pathlib import Path
import tempfile
import unittest
from validation.check_layout import check_layout
from validation.check_readmes import check_readmes


class MaintenanceTests(unittest.TestCase):
    def test_python_outside_tools(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "stray.py").write_text("pass\n")
            self.assertTrue(any("Python belongs" in item for item in check_layout(root)))

    def test_inventory_and_links(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "data.json").write_text("{}")
            readme = root / "README.md"
            readme.write_text("# Data\n\n## Responsibility\nPrepared data.\n\n"
                              "| [README.md](README.md) | Directory inventory. |\n")
            self.assertTrue(any("data.json" in item for item in check_readmes(root)))
            with readme.open("a") as stream:
                stream.write("| [data.json](data.json) | Prepared data fixture. |\n")
            self.assertEqual(check_readmes(root), [])
            with readme.open("a") as stream:
                stream.write("[missing](missing.json)\n")
            self.assertTrue(any("broken link" in item for item in check_readmes(root)))

    def test_ignored_caches(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "__pycache__").mkdir()
            (root / "__pycache__/cache.py").write_text("pass")
            self.assertEqual(check_layout(root), [])


def main():
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(MaintenanceTests)
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    raise SystemExit(not result.wasSuccessful())


if __name__ == "__main__":
    main()
