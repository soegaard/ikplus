"""Check subsystem boundaries, command registration and relative module dependencies."""
import argparse
import ast
import json
from pathlib import Path
import subprocess
from common.inventory import maintained_files
from common.paths import GAME_ROOT, TOOL_ROOT
from common.racket import racket_executable


def check_layout(root=GAME_ROOT):
    root = Path(root).resolve()
    problems = []
    files = maintained_files(root)
    for path in files:
        relative = path.relative_to(root)
        if path.suffix == ".py" and relative.parts[:2] != ("tools", "python"):
            problems.append(f"{relative}: Python belongs under tools/python")
        if relative.parts[0] in ("physics", "bomb"):
            problems.append(f"{relative}: retired subsystem path")
        if path.suffix == ".py":
            tree = ast.parse(path.read_text(), filename=str(path))
            for node in ast.walk(tree):
                if isinstance(node, ast.Call):
                    name = ast.unparse(node.func)
                    if name.startswith("sys.path.") or name == "runpy.run_path":
                        problems.append(f"{relative}: cross-script path manipulation")
            # Writing work must live in a function or the explicit main guard.
            for statement in tree.body:
                if isinstance(statement, (ast.FunctionDef, ast.ClassDef, ast.If)):
                    continue
                for node in ast.walk(statement):
                    if isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute):
                        if node.func.attr in ("save", "write_bytes", "write_text", "mkdir"):
                            problems.append(f"{relative}: import-time write")
    if root == GAME_ROOT.resolve():
        result = subprocess.run([racket_executable(), str(TOOL_ROOT.parent / "racket/module-inventory.rkt"), str(root)],
                                text=True, capture_output=True, check=True)
        modules = json.loads(result.stdout)
        for row in modules:
            path = root / row["path"]
            for dependency in row["requires"]:
                if dependency in (".", ".."):
                    continue
                target = (path.parent / dependency).resolve()
                if not target.is_file():
                    problems.append(f"{row['path']}: unresolved require {dependency}")
                    continue
                relative = target.relative_to(root)
                if relative.parts[0] == "tools" and not row["path"].startswith("tools/") and "/tests/" not in row["path"]:
                    problems.append(f"{row['path']}: runtime imports development tools")
                if row["path"].startswith("bonus/common/") and relative.parts[:2] in (("bonus", "ball"), ("bonus", "bomb")):
                    problems.append(f"{row['path']}: common bonus code depends on a specific bonus")
                if relative.parts[0] == "app" and row["path"].split("/")[0] in ("fight", "title", "highscore", "audio", "input", "game", "graphics", "scenery", "bonus"):
                    if row["path"] not in ("scenery/render.rkt", "bonus/ball/render.rkt") and "/tests/" not in row["path"]:
                        problems.append(f"{row['path']}: model depends on application")
        from run import COMMANDS
        for command, module in COMMANDS.items():
            if not (TOOL_ROOT / (module.replace(".", "/") + ".py")).is_file():
                problems.append(f"{command}: missing command module {module}")
        manifest = json.loads((root / "tests/suites.json").read_text())
        accounted = {row["path"] for row in manifest}
        if len(accounted) != len(manifest):
            problems.append("tests/suites.json: duplicate test registration")
        for row in manifest:
            if not (root / row["path"]).is_file():
                problems.append(f"tests/suites.json: missing {row['path']}")
        for row in modules:
            if row["test_submodule"] and row["path"] not in accounted:
                problems.append(f"{row['path']}: unclassified test submodule")
        for path in files:
            if (path.name.endswith("-tests.rkt") and path != TOOL_ROOT.parent / "racket/run-tests.rkt"
                    and str(path.relative_to(root)) not in accounted):
                problems.append(f"{path}: unclassified tests")
    return problems


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=GAME_ROOT)
    args = parser.parse_args()
    problems = check_layout(args.root)
    print("\n".join(problems) if problems else "PASS: subsystem boundaries, imports, tests and Python commands")
    raise SystemExit(bool(problems))


if __name__ == "__main__":
    main()
