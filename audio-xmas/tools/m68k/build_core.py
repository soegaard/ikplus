"""Compile the memory and audio-register harness with a local Musashi 3.1 source tree."""

import argparse
from pathlib import Path
from shutil import copy2
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True,
                        help="Directory containing the MAME 0.37b5 m68000 source files")
    parser.add_argument("--build-dir", type=Path, required=True)
    args = parser.parse_args()
    names = ("m68k.h", "m68kconf.h", "m68kcpu.h", "m68kops.h", "m68kcpu.c",
             "m68kdasm.c", "m68kops.c", "m68kopac.c", "m68kopdm.c", "m68kopnz.c")
    build = args.build_dir.resolve()
    build.mkdir(parents=True, exist_ok=False)
    for name in names:
        copy2(args.source / name, build / name)
    copy2(Path(__file__).with_name("bridge.c"), build / "bridge.c")
    config = build / "m68kconf.h"
    text = config.read_text()
    old = "#define M68K_INSTRUCTION_HOOK       OPT_OFF"
    if old not in text:
        raise ValueError("Expected Musashi 3.1's m68kconf.h")
    config.write_text(text.replace(old, old.replace("OPT_OFF", "OPT_ON")))
    mac = sys.platform == "darwin"
    mode = ["-dynamiclib"] if mac else ["-shared", "-fPIC"]
    library = "libm68k.dylib" if mac else "libm68k.so"
    subprocess.run(["cc", "-O2", "-w", "-DM68K_COMPILE_FOR_MAME=0", *mode, "-o", library,
                    "bridge.c", *(name for name in names if name.endswith(".c"))],
                   cwd=build, check=True)
    print(build / library)


if __name__ == "__main__":
    main()
