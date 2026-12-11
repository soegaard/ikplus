"""Locate prepared game assets independently of the invocation directory."""
from pathlib import Path

TOOL_ROOT = Path(__file__).resolve().parents[1]
GAME_ROOT = TOOL_ROOT.parents[1]
REPO_ROOT = GAME_ROOT.parent
ASSET_ROOT = GAME_ROOT / "assets"
SOURCE_ROOT = REPO_ROOT / "amiga" / "ikplus-amiga-source-r66"
