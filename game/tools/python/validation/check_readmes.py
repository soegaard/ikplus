"""Check that every maintained directory describes and lists its immediate contents."""
import argparse
from pathlib import Path
import re
from urllib.parse import unquote
from common.inventory import maintained_files, maintained_directories
from common.paths import GAME_ROOT

LINK = re.compile(r"\[([^]\n]+)\]\(([^)\n]+)\)")


def check_readmes(root=GAME_ROOT):
    root = Path(root).resolve()
    files = set(maintained_files(root))
    directories = set(maintained_directories(root))
    problems = []
    for directory in sorted(directories):
        readme = directory / "README.md"
        if not readme.is_file():
            problems.append(f"{directory.relative_to(root)}: missing README.md")
            continue
        text = readme.read_text()
        if "## Responsibility" not in text:
            problems.append(f"{readme}: missing responsibility description")
        expected = {p.name for p in files if p.parent == directory}
        expected.update(p.name + "/" for p in directories if p.parent == directory)
        entries = dict(LINK.findall(text))
        for name in sorted(expected):
            if name not in entries:
                problems.append(f"{readme}: missing inventory entry for {name}")
            elif not re.search(r"\| \[" + re.escape(name) + r"\]\([^)]+\) \| \S.+ \|", text):
                problems.append(f"{readme}: missing file description for {name}")
        for label, target in LINK.findall(text):
            if "://" in target or target.startswith("#"):
                continue
            path = directory / unquote(target.split("#", 1)[0])
            if not path.exists():
                problems.append(f"{readme}: broken link {label}: {target}")
    return problems


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=GAME_ROOT)
    args = parser.parse_args()
    problems = check_readmes(args.root)
    print("\n".join(problems) if problems else "PASS: every maintained folder and file has README coverage")
    raise SystemExit(bool(problems))


if __name__ == "__main__":
    main()
