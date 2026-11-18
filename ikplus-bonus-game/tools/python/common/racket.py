"""Invoke the project's selected Racket for runtime data checks."""
import json
import os
from pathlib import Path
import shutil
import subprocess
from common.paths import REPO_ROOT, TOOL_ROOT


def racket_executable():
    configured = os.environ.get("IKPLUS_RACKET")
    if configured:
        return configured
    sibling = REPO_ROOT.parent / "racket/racket/bin/racket"
    if sibling.is_file():
        return str(sibling)
    executable = shutil.which("racket")
    if executable:
        return executable
    raise RuntimeError("Set IKPLUS_RACKET to the Racket executable used by run-macos.sh")


def runtime_tables():
    result = subprocess.run(
        [racket_executable(), str(TOOL_ROOT.parent / "racket/validation-data.rkt")],
        check=True, text=True, capture_output=True)
    return json.loads(result.stdout)
