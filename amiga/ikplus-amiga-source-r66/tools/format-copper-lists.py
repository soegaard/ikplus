#!/usr/bin/env python3
"""Format three pinned Copper DATA programs with external include-file names.

Each original label and banner remains at its address. Data-half labels split
a pair into two DC.W rows. Only numeric directives and the exact emitted
register expressions are accepted; no assembler expression is evaluated.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import re
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]
IMAGE_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
EXPECTED = (("SceneCopperList",0xBF0,0xE74,"PlainDisplayCopperList"),
            ("PlainDisplayCopperList",0xE74,0xEBC,"SceneAccentColorChoices"),
            ("TitleWipeCopperList",0x2D3C,0x2E90,"ResidualRandomCounter"))
EXPRESSIONS = {"diwstrt":0x8E,"diwstop":0x90,"intreq":0x9C,"bplcon0":0x100,
               "INTF_SETCLR+INTF_COPER":0x8010,
               **{f"bplpt+${i*2:02X}":0xE0+i*2 for i in range(8)},
               **{f"color+${i*2:02X}":0x180+i*2 for i in range(16)}}


def reader():
    spec=importlib.util.spec_from_file_location("copper_numeric_reader",PROJECT/"tools/format-contact-tables.py")
    if spec is None or spec.loader is None:
        raise ValueError("Cannot load strict data reader")
    module=importlib.util.module_from_spec(spec); spec.loader.exec_module(module)
    return module


def normalize(text: str, metadata: dict, module) -> str:
    """Replace only whitelisted output tokens inside the three bounded lists."""
    replacements=[]
    for program in metadata["lists"]:
        _,start=module.label_bounds(text,program["label"])
        end,_=module.label_bounds(text,program["following_label"])
        lines=[]
        for line in text[start:end].splitlines(keepends=True):
            body,sep,comment=line.partition(";")
            match=re.fullmatch(r"([ \t]*DC\.[BWL][ \t]+)(.*?)([ \t]*\n?)",body)
            if match:
                tokens=match[2].split(",")
                tokens=[f"${EXPRESSIONS[t.strip()]:04X}" if t.strip() in EXPRESSIONS else t for t in tokens]
                line=match[1]+",".join(tokens)+match[3]+sep+comment
            lines.append(line)
        replacements.append((start,end,"".join(lines)))
    for start,end,body in sorted(replacements,reverse=True):
        text=text[:start]+body+text[end:]
    return text


def phrase(record: dict) -> str:
    if record["kind"]=="end_wait": return "Copper end wait: $FFFF/$FFFE"
    if record["kind"]=="wait":
        return f"Copper WAIT line >= ${record['vertical_position']:02X}; horizontal comparison masked"
    name=record["register_name"]; value=record["value"]
    if name=="INTREQ": return f"Copper MOVE INTREQ: request interrupt after line ${record['after_wait_line']:02X}"
    if "color_index" in record:
        return f"Copper MOVE {name}: RGB ${value:03X}, after line ${record['after_wait_line']:02X}"
    return f"Copper MOVE {name}, ${value:04X}"


def format_piece(program: dict, start: int, end: int) -> str:
    base=program["runtime_address"]; records=program["instructions"]; lines=[]
    a=start
    while a<end:
        record=records[(a-base)//4]; within=(a-base)%4
        if within not in (0,2): raise ValueError("Label is not word aligned")
        words=record["words"]
        operands=[f"${w:04X}" for w in words]
        if record["kind"]=="move":
            operands[0]=record["register_expression"]
            if record["register_name"]=="INTREQ": operands[1]="INTF_SETCLR+INTF_COPER"
        if within==0 and end-a>=4:
            value=",".join(operands); count=4; comment=phrase(record)
        else:
            value=operands[within//2]; count=2
            comment=("Copper register half: " if within==0 else "Copper value half: ")+phrase(record)
        lines.append(f"\tDC.W\t{value}\t;{a:05x}: {comment}\n"); a+=count
    return "".join(lines)


def validate(metadata: dict, original: Path | None) -> None:
    if metadata.get("schema_version")!=1 or metadata.get("provenance",{}).get("sha256")!=IMAGE_SHA256:
        raise ValueError("Unexpected Copper manifest provenance")
    programs=metadata.get("lists",[])
    if len(programs)!=3: raise ValueError("Expected exactly three lists")
    raw=original.read_bytes() if original else None
    if raw is not None and (len(raw)!=362496 or hashlib.sha256(raw).hexdigest()!=IMAGE_SHA256):
        raise ValueError("Original image differs from reference")
    for spec,program in zip(EXPECTED,programs):
        name,start,end,following=spec
        if (program["label"],program["runtime_address"],program["end_address_exclusive"],program["following_label"])!=spec:
            raise ValueError("Unexpected list address/boundary")
        data=bytes.fromhex(program["bytes_hex"])
        if len(data)!=end-start or hashlib.sha256(data).hexdigest()!=program["sha256"]:
            raise ValueError("Copper table length/hash differs")
        if raw is not None and raw[start-0x600:end-0x600]!=data:
            raise ValueError("Copper manifest differs from raw image")
        labels=program["labels"]
        if not labels or labels[0]!={"runtime_address":start,"name":name}:
            raise ValueError("Missing initial list label")
        if len({x["runtime_address"] for x in labels})!=len(labels):
            raise ValueError("Duplicate list label address")
        if any(x["runtime_address"]%2 or not start<=x["runtime_address"]<end for x in labels):
            raise ValueError("List label outside a word boundary")
        encoded=b"".join(b"".join(w.to_bytes(2,"big") for w in r["words"]) for r in program["instructions"])
        if encoded!=data: raise ValueError("Decoded Copper pairs differ from table bytes")


def main() -> None:
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source",type=Path); parser.add_argument("--original",type=Path)
    args=parser.parse_args()
    metadata=json.loads((PROJECT/"docs/display-copper.json").read_text()); validate(metadata,args.original)
    module=reader(); text=normalize(args.source.read_text(),metadata,module); replacements=[]; pieces=[]
    for program in metadata["lists"]:
        labels=program["labels"]+[{"runtime_address":program["end_address_exclusive"],"name":program["following_label"]}]
        data=bytes.fromhex(program["bytes_hex"])
        for current,following in zip(labels,labels[1:]):
            a,b=current["runtime_address"],following["runtime_address"]
            got,start,end=module.read_table(text,current["name"],following["name"],b-a)
            expected=data[a-program["runtime_address"]:b-program["runtime_address"]]
            if got!=expected: raise ValueError(f"Source bytes differ at {current['name']}")
            replacements.append((start,end,format_piece(program,a,b)))
            pieces.append((current["name"],following["name"],expected))
    formatted=text
    for start,end,replacement in sorted(replacements,reverse=True):
        formatted=formatted[:start]+replacement+formatted[end:]
    numeric=normalize(formatted,metadata,module)
    for name,following,expected in pieces:
        if module.read_table(numeric,name,following,len(expected))[0]!=expected:
            raise ValueError(f"Formatted bytes changed at {name}")
    args.source.write_text(formatted)
    print("PASS: 3 Copper programs / 264 pairs / 1056 unchanged DATA bytes")


if __name__=="__main__": main()
