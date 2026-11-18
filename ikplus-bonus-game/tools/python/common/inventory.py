"""Enumerate maintained files; generated captures and caches are outside the inventory."""
from pathlib import Path

EXCLUDED = frozenset(("compiled", "__pycache__", ".git", "periscope-captures",
                      "ambient-captures", "bird-captures", "pacman-captures", "leaf-captures"))


def maintained_files(root):
    root = Path(root)
    return sorted(path for path in root.rglob("*")
                  if path.is_file() and not EXCLUDED.intersection(path.relative_to(root).parts)
                  and path.name != ".DS_Store"
                  and path.suffix != ".pyc"
                  and not (path.parent == root and path.suffix in (".csv", ".log")))


def maintained_directories(root):
    root = Path(root)
    directories = {root}
    for path in maintained_files(root):
        directories.update(parent for parent in path.parents if parent == root or root in parent.parents)
    return sorted(directories)
