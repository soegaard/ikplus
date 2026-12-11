#!/usr/bin/env python3
"""Audit named geometry operands in the shared CPU sprite helpers.

The result is invariant under the supported numeric-to-symbolic presentation
pass. --check reads without writing; an optional --listing checks the four
constants against independently assembled vasm symbol values.
"""
from __future__ import annotations

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re

from equate_layout import format_equate

PROJECT = Path(__file__).resolve().parents[1]
ORIGIN = 0x600
IMAGE_SIZE = 362496
IMAGE_SHA256 = '009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d'
CATALOG_SHA256 = '31c056bd30c4f89b851307d15bb12aa896c38722a904e566b8cc1f2f52f25606'
CENSUS_SHA256 = '4285fc8de49445e48edb11240460179249adf945709d8d71ce2162e0ee2b6811'
START, END_ADDRESS = 0x1BAFE, 0x1C18E
BEGIN = '; BEGIN PLANAR GEOMETRY EQUATES'
END = '; END PLANAR GEOMETRY EQUATES'
LEGACY_BEGIN = '; BEGIN R18 PLANAR GEOMETRY EQUATES'
LEGACY_END = '; END R18 PLANAR GEOMETRY EQUATES'
CONSTANT_ROWS = (
    ('PlanarPlaneBytes', 40, 'plane_stride', 'between adjacent planes in one four-plane scanline'),
    ('PlanarRowBytes', 160, 'scanline_stride', 'between successive four-plane scanlines'),
    ('CollisionMaskRowBytes', 40, 'mask_row_stride', 'between successive one-plane collision-mask rows'),
    ('SceneryStencilRowBytes', 40, 'stencil_row_stride', 'row multiplier in the initial scenery-stencil address'),
)
CONSTANTS = {name: value for name, value, _, _ in CONSTANT_ROWS}
ROW = re.compile(
    r'(?P<prefix>[ \t]*(?P<mnemonic>[A-Za-z][A-Za-z0-9]*(?:\.[A-Za-z])?)[ \t]+)'
    r'(?P<operand>[^;\r\n]*?)(?P<spacing>[ \t]*)'
    r'(?P<comment>;(?P<address>[0-9a-fA-F]{5,6}):[ \t]*'
    r'(?P<encoded>[0-9a-fA-F]+)(?:[ \t]*(?:;[^\r\n]*)?))(?P<newline>\r?\n)?')
ORG = re.compile(r'[ \t]*ORG[ \t]+\$0*600[ \t]*(?:;[^\r\n]*)?', re.I)
DISPLACEMENT = re.compile(r'\(([^,()]+),[ \t]*A[0-7]\)', re.I)
IMMEDIATE = re.compile(r'#([^,]+)')

# Explicit reviewed instruction inventory, populated below. Each row gives
# address, mnemonic, original bytes/operands, canonical operands, the one
# numeric token, its expression/value, and its established register-role use.
TARGETS = (
    {'address': 0x1BB48, 'mnemonic': 'MULU', 'bytes': 'c4fc00a0',
     'original_operands': '#$00a0,D2', 'canonical_operands': '#PlanarRowBytes,D2',
     'token_original': '$00a0', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'display_row_offset'},
    {'address': 0x1BBA4, 'mnemonic': 'MULU', 'bytes': 'c6fc0028',
     'original_operands': '#$0028,D3', 'canonical_operands': '#SceneryStencilRowBytes,D3',
     'token_original': '$0028', 'expression': 'SceneryStencilRowBytes', 'value': 40, 'role': 'stencil_row_offset'},
    {'address': 0x1BBDE, 'mnemonic': 'DIVU', 'bytes': '8afc00a0',
     'original_operands': '#$00a0,D5', 'canonical_operands': '#PlanarRowBytes,D5',
     'token_original': '$00a0', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'flat_display_row_divisor'},
    {'address': 0x1BBE4, 'mnemonic': 'MULU', 'bytes': 'cafc0028',
     'original_operands': '#$0028,D5', 'canonical_operands': '#CollisionMaskRowBytes,D5',
     'token_original': '$0028', 'expression': 'CollisionMaskRowBytes', 'value': 40, 'role': 'flat_mask_row_offset'},
    {'address': 0x1BC30, 'mnemonic': 'MOVE.W', 'bytes': '32280028',
     'original_operands': '(40,A0),D1', 'canonical_operands': '(PlanarPlaneBytes,A0),D1',
     'token_original': '40', 'expression': 'PlanarPlaneBytes', 'value': 40, 'role': 'plane_component_offset'},
    {'address': 0x1BC34, 'mnemonic': 'MOVE.W', 'bytes': '34280050',
     'original_operands': '(80,A0),D2', 'canonical_operands': '(PlanarPlaneBytes*2,A0),D2',
     'token_original': '80', 'expression': 'PlanarPlaneBytes*2', 'value': 80, 'role': 'plane_component_offset'},
    {'address': 0x1BC38, 'mnemonic': 'MOVE.W', 'bytes': '36280078',
     'original_operands': '(120,A0),D3', 'canonical_operands': '(PlanarPlaneBytes*3,A0),D3',
     'token_original': '120', 'expression': 'PlanarPlaneBytes*3', 'value': 120, 'role': 'plane_component_offset'},
    {'address': 0x1BC6A, 'mnemonic': 'LEA', 'bytes': '4dee0028',
     'original_operands': '(40,A6),A6', 'canonical_operands': '(CollisionMaskRowBytes,A6),A6',
     'token_original': '40', 'expression': 'CollisionMaskRowBytes', 'value': 40, 'role': 'mask_row_advance'},
    {'address': 0x1BC7A, 'mnemonic': 'AND.L', 'bytes': 'caa90028',
     'original_operands': '(40,A1),D5', 'canonical_operands': '(PlanarPlaneBytes,A1),D5',
     'token_original': '40', 'expression': 'PlanarPlaneBytes', 'value': 40, 'role': 'plane_component_offset'},
    {'address': 0x1BC80, 'mnemonic': 'MOVE.L', 'bytes': '23450028',
     'original_operands': 'D5,(40,A1)', 'canonical_operands': 'D5,(PlanarPlaneBytes,A1)',
     'token_original': '40', 'expression': 'PlanarPlaneBytes', 'value': 40, 'role': 'plane_component_offset'},
    {'address': 0x1BC86, 'mnemonic': 'AND.L', 'bytes': 'caa90050',
     'original_operands': '(80,A1),D5', 'canonical_operands': '(PlanarPlaneBytes*2,A1),D5',
     'token_original': '80', 'expression': 'PlanarPlaneBytes*2', 'value': 80, 'role': 'plane_component_offset'},
    {'address': 0x1BC8C, 'mnemonic': 'MOVE.L', 'bytes': '23450050',
     'original_operands': 'D5,(80,A1)', 'canonical_operands': 'D5,(PlanarPlaneBytes*2,A1)',
     'token_original': '80', 'expression': 'PlanarPlaneBytes*2', 'value': 80, 'role': 'plane_component_offset'},
    {'address': 0x1BC90, 'mnemonic': 'AND.L', 'bytes': 'c8a90078',
     'original_operands': '(120,A1),D4', 'canonical_operands': '(PlanarPlaneBytes*3,A1),D4',
     'token_original': '120', 'expression': 'PlanarPlaneBytes*3', 'value': 120, 'role': 'plane_component_offset'},
    {'address': 0x1BC96, 'mnemonic': 'MOVE.L', 'bytes': '23440078',
     'original_operands': 'D4,(120,A1)', 'canonical_operands': 'D4,(PlanarPlaneBytes*3,A1)',
     'token_original': '120', 'expression': 'PlanarPlaneBytes*3', 'value': 120, 'role': 'plane_component_offset'},
    {'address': 0x1BC9A, 'mnemonic': 'LEA', 'bytes': '43e900a0',
     'original_operands': '(160,A1),A1', 'canonical_operands': '(PlanarRowBytes,A1),A1',
     'token_original': '160', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'planar_row_advance'},
    {'address': 0x1BC9E, 'mnemonic': 'LEA', 'bytes': '41e800a0',
     'original_operands': '(160,A0),A0', 'canonical_operands': '(PlanarRowBytes,A0),A0',
     'token_original': '160', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'planar_row_advance'},
    {'address': 0x1BCF0, 'mnemonic': 'MULU', 'bytes': 'c4fc00a0',
     'original_operands': '#$00a0,D2', 'canonical_operands': '#PlanarRowBytes,D2',
     'token_original': '$00a0', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'display_row_offset'},
    {'address': 0x1BD60, 'mnemonic': 'OR.W', 'bytes': '80680028',
     'original_operands': '(40,A0),D0', 'canonical_operands': '(PlanarPlaneBytes,A0),D0',
     'token_original': '40', 'expression': 'PlanarPlaneBytes', 'value': 40, 'role': 'plane_component_offset'},
    {'address': 0x1BD64, 'mnemonic': 'OR.W', 'bytes': '80680050',
     'original_operands': '(80,A0),D0', 'canonical_operands': '(PlanarPlaneBytes*2,A0),D0',
     'token_original': '80', 'expression': 'PlanarPlaneBytes*2', 'value': 80, 'role': 'plane_component_offset'},
    {'address': 0x1BD68, 'mnemonic': 'OR.W', 'bytes': '80680078',
     'original_operands': '(120,A0),D0', 'canonical_operands': '(PlanarPlaneBytes*3,A0),D0',
     'token_original': '120', 'expression': 'PlanarPlaneBytes*3', 'value': 120, 'role': 'plane_component_offset'},
    {'address': 0x1BD80, 'mnemonic': 'AND.L', 'bytes': 'c8aa0028',
     'original_operands': '(40,A2),D4', 'canonical_operands': '(PlanarPlaneBytes,A2),D4',
     'token_original': '40', 'expression': 'PlanarPlaneBytes', 'value': 40, 'role': 'plane_component_offset'},
    {'address': 0x1BD84, 'mnemonic': 'AND.L', 'bytes': 'c3a90028',
     'original_operands': 'D1,(40,A1)', 'canonical_operands': 'D1,(PlanarPlaneBytes,A1)',
     'token_original': '40', 'expression': 'PlanarPlaneBytes', 'value': 40, 'role': 'plane_component_offset'},
    {'address': 0x1BD88, 'mnemonic': 'OR.L', 'bytes': '89a90028',
     'original_operands': 'D4,(40,A1)', 'canonical_operands': 'D4,(PlanarPlaneBytes,A1)',
     'token_original': '40', 'expression': 'PlanarPlaneBytes', 'value': 40, 'role': 'plane_component_offset'},
    {'address': 0x1BD8E, 'mnemonic': 'AND.L', 'bytes': 'c8aa0050',
     'original_operands': '(80,A2),D4', 'canonical_operands': '(PlanarPlaneBytes*2,A2),D4',
     'token_original': '80', 'expression': 'PlanarPlaneBytes*2', 'value': 80, 'role': 'plane_component_offset'},
    {'address': 0x1BD92, 'mnemonic': 'AND.L', 'bytes': 'c3a90050',
     'original_operands': 'D1,(80,A1)', 'canonical_operands': 'D1,(PlanarPlaneBytes*2,A1)',
     'token_original': '80', 'expression': 'PlanarPlaneBytes*2', 'value': 80, 'role': 'plane_component_offset'},
    {'address': 0x1BD96, 'mnemonic': 'OR.L', 'bytes': '89a90050',
     'original_operands': 'D4,(80,A1)', 'canonical_operands': 'D4,(PlanarPlaneBytes*2,A1)',
     'token_original': '80', 'expression': 'PlanarPlaneBytes*2', 'value': 80, 'role': 'plane_component_offset'},
    {'address': 0x1BD9C, 'mnemonic': 'AND.L', 'bytes': 'c8aa0078',
     'original_operands': '(120,A2),D4', 'canonical_operands': '(PlanarPlaneBytes*3,A2),D4',
     'token_original': '120', 'expression': 'PlanarPlaneBytes*3', 'value': 120, 'role': 'plane_component_offset'},
    {'address': 0x1BDA0, 'mnemonic': 'AND.L', 'bytes': 'c3a90078',
     'original_operands': 'D1,(120,A1)', 'canonical_operands': 'D1,(PlanarPlaneBytes*3,A1)',
     'token_original': '120', 'expression': 'PlanarPlaneBytes*3', 'value': 120, 'role': 'plane_component_offset'},
    {'address': 0x1BDA4, 'mnemonic': 'OR.L', 'bytes': '89a90078',
     'original_operands': 'D4,(120,A1)', 'canonical_operands': 'D4,(PlanarPlaneBytes*3,A1)',
     'token_original': '120', 'expression': 'PlanarPlaneBytes*3', 'value': 120, 'role': 'plane_component_offset'},
    {'address': 0x1BDA8, 'mnemonic': 'LEA', 'bytes': '45ea00a0',
     'original_operands': '(160,A2),A2', 'canonical_operands': '(PlanarRowBytes,A2),A2',
     'token_original': '160', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'planar_row_advance'},
    {'address': 0x1BDAC, 'mnemonic': 'LEA', 'bytes': '43e900a0',
     'original_operands': '(160,A1),A1', 'canonical_operands': '(PlanarRowBytes,A1),A1',
     'token_original': '160', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'planar_row_advance'},
    {'address': 0x1BDB0, 'mnemonic': 'LEA', 'bytes': '41e800a0',
     'original_operands': '(160,A0),A0', 'canonical_operands': '(PlanarRowBytes,A0),A0',
     'token_original': '160', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'planar_row_advance'},
    {'address': 0x1BE04, 'mnemonic': 'MULU', 'bytes': 'c4fc00a0',
     'original_operands': '#$00a0,D2', 'canonical_operands': '#PlanarRowBytes,D2',
     'token_original': '$00a0', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'display_row_offset'},
    {'address': 0x1BE60, 'mnemonic': 'MULU', 'bytes': 'c6fc0028',
     'original_operands': '#$0028,D3', 'canonical_operands': '#SceneryStencilRowBytes,D3',
     'token_original': '$0028', 'expression': 'SceneryStencilRowBytes', 'value': 40, 'role': 'stencil_row_offset'},
    {'address': 0x1BE78, 'mnemonic': 'DIVU', 'bytes': '80fc00a0',
     'original_operands': '#$00a0,D0', 'canonical_operands': '#PlanarRowBytes,D0',
     'token_original': '$00a0', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'flat_display_row_divisor'},
    {'address': 0x1BE7E, 'mnemonic': 'MULU', 'bytes': 'c0fc0028',
     'original_operands': '#$0028,D0', 'canonical_operands': '#CollisionMaskRowBytes,D0',
     'token_original': '$0028', 'expression': 'CollisionMaskRowBytes', 'value': 40, 'role': 'flat_mask_row_offset'},
    {'address': 0x1BE9E, 'mnemonic': 'OR.W', 'bytes': '80680028',
     'original_operands': '(40,A0),D0', 'canonical_operands': '(PlanarPlaneBytes,A0),D0',
     'token_original': '40', 'expression': 'PlanarPlaneBytes', 'value': 40, 'role': 'plane_component_offset'},
    {'address': 0x1BEA2, 'mnemonic': 'OR.W', 'bytes': '80680050',
     'original_operands': '(80,A0),D0', 'canonical_operands': '(PlanarPlaneBytes*2,A0),D0',
     'token_original': '80', 'expression': 'PlanarPlaneBytes*2', 'value': 80, 'role': 'plane_component_offset'},
    {'address': 0x1BEA6, 'mnemonic': 'OR.W', 'bytes': '80680078',
     'original_operands': '(120,A0),D0', 'canonical_operands': '(PlanarPlaneBytes*3,A0),D0',
     'token_original': '120', 'expression': 'PlanarPlaneBytes*3', 'value': 120, 'role': 'plane_component_offset'},
    {'address': 0x1BEC2, 'mnemonic': 'LEA', 'bytes': '43e90028',
     'original_operands': '(40,A1),A1', 'canonical_operands': '(CollisionMaskRowBytes,A1),A1',
     'token_original': '40', 'expression': 'CollisionMaskRowBytes', 'value': 40, 'role': 'mask_row_advance'},
    {'address': 0x1BEC6, 'mnemonic': 'LEA', 'bytes': '45ea0028',
     'original_operands': '(40,A2),A2', 'canonical_operands': '(CollisionMaskRowBytes,A2),A2',
     'token_original': '40', 'expression': 'CollisionMaskRowBytes', 'value': 40, 'role': 'mask_row_advance'},
    {'address': 0x1BECA, 'mnemonic': 'LEA', 'bytes': '41e800a0',
     'original_operands': '(160,A0),A0', 'canonical_operands': '(PlanarRowBytes,A0),A0',
     'token_original': '160', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'planar_row_advance'},
    {'address': 0x1BF20, 'mnemonic': 'MULU', 'bytes': 'c4fc00a0',
     'original_operands': '#$00a0,D2', 'canonical_operands': '#PlanarRowBytes,D2',
     'token_original': '$00a0', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'display_row_offset'},
    {'address': 0x1BF8E, 'mnemonic': 'AND.L', 'bytes': 'c1a90028',
     'original_operands': 'D0,(40,A1)', 'canonical_operands': 'D0,(PlanarPlaneBytes,A1)',
     'token_original': '40', 'expression': 'PlanarPlaneBytes', 'value': 40, 'role': 'plane_component_offset'},
    {'address': 0x1BF92, 'mnemonic': 'AND.L', 'bytes': 'c1a90050',
     'original_operands': 'D0,(80,A1)', 'canonical_operands': 'D0,(PlanarPlaneBytes*2,A1)',
     'token_original': '80', 'expression': 'PlanarPlaneBytes*2', 'value': 80, 'role': 'plane_component_offset'},
    {'address': 0x1BF96, 'mnemonic': 'AND.L', 'bytes': 'c1a90078',
     'original_operands': 'D0,(120,A1)', 'canonical_operands': 'D0,(PlanarPlaneBytes*3,A1)',
     'token_original': '120', 'expression': 'PlanarPlaneBytes*3', 'value': 120, 'role': 'plane_component_offset'},
    {'address': 0x1BF9A, 'mnemonic': 'LEA', 'bytes': '43e900a0',
     'original_operands': '(160,A1),A1', 'canonical_operands': '(PlanarRowBytes,A1),A1',
     'token_original': '160', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'planar_row_advance'},
    {'address': 0x1BF9E, 'mnemonic': 'LEA', 'bytes': '41e800a0',
     'original_operands': '(160,A0),A0', 'canonical_operands': '(PlanarRowBytes,A0),A0',
     'token_original': '160', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'planar_row_advance'},
    {'address': 0x1BFD8, 'mnemonic': 'MULU', 'bytes': 'c4fc00a0',
     'original_operands': '#$00a0,D2', 'canonical_operands': '#PlanarRowBytes,D2',
     'token_original': '$00a0', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'display_row_offset'},
    {'address': 0x1C04A, 'mnemonic': 'AND.L', 'bytes': 'c2aa0028',
     'original_operands': '(40,A2),D1', 'canonical_operands': '(PlanarPlaneBytes,A2),D1',
     'token_original': '40', 'expression': 'PlanarPlaneBytes', 'value': 40, 'role': 'plane_component_offset'},
    {'address': 0x1C04E, 'mnemonic': 'OR.L', 'bytes': '83a90028',
     'original_operands': 'D1,(40,A1)', 'canonical_operands': 'D1,(PlanarPlaneBytes,A1)',
     'token_original': '40', 'expression': 'PlanarPlaneBytes', 'value': 40, 'role': 'plane_component_offset'},
    {'address': 0x1C054, 'mnemonic': 'AND.L', 'bytes': 'c2aa0050',
     'original_operands': '(80,A2),D1', 'canonical_operands': '(PlanarPlaneBytes*2,A2),D1',
     'token_original': '80', 'expression': 'PlanarPlaneBytes*2', 'value': 80, 'role': 'plane_component_offset'},
    {'address': 0x1C058, 'mnemonic': 'OR.L', 'bytes': '83a90050',
     'original_operands': 'D1,(80,A1)', 'canonical_operands': 'D1,(PlanarPlaneBytes*2,A1)',
     'token_original': '80', 'expression': 'PlanarPlaneBytes*2', 'value': 80, 'role': 'plane_component_offset'},
    {'address': 0x1C05C, 'mnemonic': 'AND.L', 'bytes': 'c0aa0078',
     'original_operands': '(120,A2),D0', 'canonical_operands': '(PlanarPlaneBytes*3,A2),D0',
     'token_original': '120', 'expression': 'PlanarPlaneBytes*3', 'value': 120, 'role': 'plane_component_offset'},
    {'address': 0x1C060, 'mnemonic': 'OR.L', 'bytes': '81a90078',
     'original_operands': 'D0,(120,A1)', 'canonical_operands': 'D0,(PlanarPlaneBytes*3,A1)',
     'token_original': '120', 'expression': 'PlanarPlaneBytes*3', 'value': 120, 'role': 'plane_component_offset'},
    {'address': 0x1C064, 'mnemonic': 'LEA', 'bytes': '45ea00a0',
     'original_operands': '(160,A2),A2', 'canonical_operands': '(PlanarRowBytes,A2),A2',
     'token_original': '160', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'planar_row_advance'},
    {'address': 0x1C068, 'mnemonic': 'LEA', 'bytes': '43e900a0',
     'original_operands': '(160,A1),A1', 'canonical_operands': '(PlanarRowBytes,A1),A1',
     'token_original': '160', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'planar_row_advance'},
    {'address': 0x1C06C, 'mnemonic': 'LEA', 'bytes': '41e800a0',
     'original_operands': '(160,A0),A0', 'canonical_operands': '(PlanarRowBytes,A0),A0',
     'token_original': '160', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'planar_row_advance'},
    {'address': 0x1C0A6, 'mnemonic': 'MULU', 'bytes': 'c4fc00a0',
     'original_operands': '#$00a0,D2', 'canonical_operands': '#PlanarRowBytes,D2',
     'token_original': '$00a0', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'display_row_offset'},
    {'address': 0x1C112, 'mnemonic': 'DIVU', 'bytes': '82fc00a0',
     'original_operands': '#$00a0,D1', 'canonical_operands': '#PlanarRowBytes,D1',
     'token_original': '$00a0', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'flat_display_row_divisor'},
    {'address': 0x1C118, 'mnemonic': 'MULU', 'bytes': 'c2fc0028',
     'original_operands': '#$0028,D1', 'canonical_operands': '#CollisionMaskRowBytes,D1',
     'token_original': '$0028', 'expression': 'CollisionMaskRowBytes', 'value': 40, 'role': 'flat_mask_row_offset'},
    {'address': 0x1C146, 'mnemonic': 'LEA', 'bytes': '47eb0028',
     'original_operands': '(40,A3),A3', 'canonical_operands': '(CollisionMaskRowBytes,A3),A3',
     'token_original': '40', 'expression': 'CollisionMaskRowBytes', 'value': 40, 'role': 'mask_row_advance'},
    {'address': 0x1C14A, 'mnemonic': 'LEA', 'bytes': '49ec0028',
     'original_operands': '(40,A4),A4', 'canonical_operands': '(CollisionMaskRowBytes,A4),A4',
     'token_original': '40', 'expression': 'CollisionMaskRowBytes', 'value': 40, 'role': 'mask_row_advance'},
    {'address': 0x1C156, 'mnemonic': 'AND.L', 'bytes': 'c2aa0028',
     'original_operands': '(40,A2),D1', 'canonical_operands': '(PlanarPlaneBytes,A2),D1',
     'token_original': '40', 'expression': 'PlanarPlaneBytes', 'value': 40, 'role': 'plane_component_offset'},
    {'address': 0x1C15A, 'mnemonic': 'OR.L', 'bytes': '83a90028',
     'original_operands': 'D1,(40,A1)', 'canonical_operands': 'D1,(PlanarPlaneBytes,A1)',
     'token_original': '40', 'expression': 'PlanarPlaneBytes', 'value': 40, 'role': 'plane_component_offset'},
    {'address': 0x1C160, 'mnemonic': 'AND.L', 'bytes': 'c2aa0050',
     'original_operands': '(80,A2),D1', 'canonical_operands': '(PlanarPlaneBytes*2,A2),D1',
     'token_original': '80', 'expression': 'PlanarPlaneBytes*2', 'value': 80, 'role': 'plane_component_offset'},
    {'address': 0x1C164, 'mnemonic': 'OR.L', 'bytes': '83a90050',
     'original_operands': 'D1,(80,A1)', 'canonical_operands': 'D1,(PlanarPlaneBytes*2,A1)',
     'token_original': '80', 'expression': 'PlanarPlaneBytes*2', 'value': 80, 'role': 'plane_component_offset'},
    {'address': 0x1C168, 'mnemonic': 'AND.L', 'bytes': 'c0aa0078',
     'original_operands': '(120,A2),D0', 'canonical_operands': '(PlanarPlaneBytes*3,A2),D0',
     'token_original': '120', 'expression': 'PlanarPlaneBytes*3', 'value': 120, 'role': 'plane_component_offset'},
    {'address': 0x1C16C, 'mnemonic': 'OR.L', 'bytes': '81a90078',
     'original_operands': 'D0,(120,A1)', 'canonical_operands': 'D0,(PlanarPlaneBytes*3,A1)',
     'token_original': '120', 'expression': 'PlanarPlaneBytes*3', 'value': 120, 'role': 'plane_component_offset'},
    {'address': 0x1C170, 'mnemonic': 'LEA', 'bytes': '45ea00a0',
     'original_operands': '(160,A2),A2', 'canonical_operands': '(PlanarRowBytes,A2),A2',
     'token_original': '160', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'planar_row_advance'},
    {'address': 0x1C174, 'mnemonic': 'LEA', 'bytes': '43e900a0',
     'original_operands': '(160,A1),A1', 'canonical_operands': '(PlanarRowBytes,A1),A1',
     'token_original': '160', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'planar_row_advance'},
    {'address': 0x1C178, 'mnemonic': 'LEA', 'bytes': '41e800a0',
     'original_operands': '(160,A0),A0', 'canonical_operands': '(PlanarRowBytes,A0),A0',
     'token_original': '160', 'expression': 'PlanarRowBytes', 'value': 160, 'role': 'planar_row_advance'},
)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def compact(text):
    return re.sub(r'\s+', '', text).upper()


def equate_block(source):
    """Preserve a valid existing block; reject all reserved redefinitions."""
    lines = source.splitlines(keepends=True)
    starts = [i for i, line in enumerate(lines) if line.strip() in (BEGIN, LEGACY_BEGIN)]
    ends = [i for i, line in enumerate(lines) if line.strip() in (END, LEGACY_END)]
    orgs = [i for i, line in enumerate(lines) if ORG.fullmatch(line.rstrip('\r\n'))]
    require(len(orgs) == 1, 'Expected exactly one ORG $600 source anchor')
    require((not starts and not ends) or len(starts) == len(ends) == 1,
            'Missing or duplicate planar equate-block markers')
    found, bounds = {}, None
    if starts:
        lo, hi = starts[0], ends[0]
        require((lines[lo].strip(), lines[hi].strip()) in
                ((BEGIN, END), (LEGACY_BEGIN, LEGACY_END)),
                'Mixed planar equate-block marker versions')
        require(lo < hi < orgs[0], 'Planar equates must precede ORG $600')
        bounds = (lo, hi)
        for line in lines[lo+1:hi]:
            code = line.partition(';')[0].strip()
            if not code:
                continue
            match = re.fullmatch(r'([A-Za-z_]\w*)\s+EQU\s+\$([0-9a-fA-F]+)', code, re.I)
            require(match is not None, 'Unexpected statement in planar equate block')
            name, value = match[1], int(match[2], 16)
            require(name in CONSTANTS and name not in found and CONSTANTS[name] == value,
                    f'Missing, duplicate or changed planar equate: {name}')
            found[name] = value
        require(found == CONSTANTS, 'Incomplete planar equate block')
    reserved = {name.casefold() for name in CONSTANTS}
    for i, line in enumerate(lines):
        if bounds and bounds[0] <= i <= bounds[1]:
            continue
        leading = re.match(r'\s*([A-Za-z_]\w*)', line.partition(';')[0])
        require(leading is None or leading[1].casefold() not in reserved,
                'Planar constant used as a leading identifier outside its generated block')
    return found, bounds, orgs[0]


def canonical_block(newline):
    lines = [BEGIN,
             '; Byte distances used by selected shared CPU sprite instructions; not runtime addresses.',
             '; Equal values retain separate names for four-plane, collision-mask and stencil roles.',
             '; Stencil row advancement through A5 remains dynamic and is not replaced.']
    lines += [format_equate(name, f'${value:04X}', f'; {meaning}')
              for name, value, _, meaning in CONSTANT_ROWS]
    return newline.join(lines + [END]) + newline


def token_span(operand, target, equates):
    """Locate exactly one supported value while checking all other operands."""
    pattern = IMMEDIATE if target['token_original'].startswith('$') else DISPLACEMENT
    matches = list(pattern.finditer(operand))
    require(len(matches) == 1, f'Expected one geometry operand at ${target["address"]:05X}')
    match = matches[0]
    raw_token = match[1]
    token = re.sub(r'\s+', '', raw_token)
    if token.upper() == target['token_original'].upper():
        pass
    else:
        require(token == target['expression'], 'Unknown or noncanonical planar expression')
        names = re.findall(r'[A-Za-z_]\w*', token)
        require(all(name in equates and equates[name] == CONSTANTS[name] for name in names),
                'Undefined planar expression outside a complete equate block')
    start = match.start(1) + len(raw_token) - len(raw_token.lstrip())
    end = match.end(1) - (len(raw_token) - len(raw_token.rstrip()))
    restored = operand[:start] + target['token_original'] + operand[end:]
    require(compact(restored) == compact(target['original_operands']),
            f'Original operand/register changed at ${target["address"]:05X}')
    return start, end


def canonical_operand(operand, target, equates):
    start, end = token_span(operand, target, equates)
    return operand[:start] + target['expression'] + operand[end:]


def decode_geometry_operand(raw):
    """Decode only the reviewed four-byte 68000 instruction forms directly.

    This decoder does not use the existing general effective-address analyzer.
    Every selected value is the extension word at +2, but the opcode decides
    whether that word is an unsigned immediate or a signed d16 displacement.
    """
    require(len(raw) == 4, 'Geometry instruction is not the pinned four-byte form')
    op = int.from_bytes(raw[:2], 'big')
    unsigned = int.from_bytes(raw[2:], 'big')
    signed = int.from_bytes(raw[2:], 'big', signed=True)
    ea_mode, ea_register = (op >> 3) & 7, op & 7
    if op & 0xF1FF in (0xC0FC, 0x80FC):
        return {'kind': 'immediate', 'value': unsigned, 'width': 2,
                'access': 'constant_input', 'register': f'D{(op >> 9) & 7}',
                'decoded_mnemonic': 'MULU' if op & 0xF000 == 0xC000 else 'DIVU'}
    require(ea_mode == 5 or ((op >> 6) & 7 == 5 and op >> 12 in (2, 3)),
            'Selected instruction has no d16 address-register operand')
    result = {'kind': 'displacement', 'value': signed, 'register': f'A{ea_register}'}
    if op & 0xF1C0 == 0x41C0:
        require(ea_mode == 5, 'LEA geometry addressing changed')
        result.update(width=0, access='address', decoded_mnemonic='LEA',
                      destination_register=f'A{(op >> 9) & 7}')
    elif op >> 12 in (2, 3):
        width = 4 if op >> 12 == 2 else 2
        destination_mode = (op >> 6) & 7
        destination_register = (op >> 9) & 7
        if ea_mode == 5 and destination_mode == 0:
            result.update(width=width, access='read', decoded_mnemonic=f'MOVE.{"L" if width == 4 else "W"}',
                          data_register=f'D{destination_register}')
        else:
            require(ea_mode == 0 and destination_mode == 5, 'MOVE geometry addressing changed')
            result.update(width=width, access='write', register=f'A{destination_register}',
                          data_register=f'D{ea_register}', decoded_mnemonic=f'MOVE.{"L" if width == 4 else "W"}')
    elif op >> 12 in (8, 12):
        opmode = (op >> 6) & 7
        require(ea_mode == 5 and opmode in (1, 2, 5, 6), 'Logical geometry form changed')
        width = 2 if opmode in (1, 5) else 4
        base = 'OR' if op >> 12 == 8 else 'AND'
        result.update(width=width, access='read' if opmode < 4 else 'read_write',
                      decoded_mnemonic=f'{base}.{"W" if width == 2 else "L"}',
                      data_register=f'D{(op >> 9) & 7}')
    else:
        raise ValueError(f'Unsupported geometry opcode ${op:04X}')
    return result


def analyze(image, source):
    require(len(image) == IMAGE_SIZE and sha(image) == IMAGE_SHA256, 'Unexpected reference image')
    catalog = json.loads((PROJECT/'docs/sprite-contracts.json').read_text())
    require(sha(json.dumps(catalog, sort_keys=True, separators=(',', ':')).encode()) == CATALOG_SHA256,
            'Retained R8 sprite catalog changed')
    require(catalog['geometry']['stencil']['row_stride'] == 'A5; demonstrated scenery callers pass 40',
            'Dynamic stencil stride contract changed')
    contexts = [item for item in catalog['regions'] if START <= item['start'] < END_ADDRESS]
    require(len(contexts) == 9 and contexts[0]['start'] == START and
            contexts[-1]['end_exclusive'] == END_ADDRESS, 'Shared helper context extent changed')
    for context in contexts:
        require(sha(image[context['start']-ORIGIN:context['end_exclusive']-ORIGIN]) == context['sha256'],
                'Retained helper bytes changed')
    equates, _, _ = equate_block(source)
    rows, matches = {}, {}
    for line in source.splitlines(keepends=True):
        match = ROW.fullmatch(line)
        if not match:
            continue
        address = int(match['address'], 16)
        if not START <= address < END_ADDRESS:
            continue
        require(address not in rows, 'Duplicate shared sprite instruction address')
        raw = bytes.fromhex(match['encoded'])
        require(raw == image[address-ORIGIN:address-ORIGIN+len(raw)], 'Sprite opcode comment changed')
        rows[address] = [address, match['mnemonic'].upper(), raw.hex()]
        matches[address] = match
    census = [value for _, value in sorted(rows.items())]
    require(len(census) == 508 and sha(json.dumps(census, separators=(',', ':')).encode()) == CENSUS_SHA256,
            'Shared sprite instruction census changed or contains a missing/malformed row')
    pc = START
    while pc < END_ADDRESS:
        require(pc in rows, f'Missing shared sprite instruction at ${pc:05X}')
        pc += len(rows[pc][2]) // 2
    require(pc == END_ADDRESS, 'Shared sprite instruction crosses the pinned end')
    rewrites, accesses = [], []
    for target in TARGETS:
        address = target['address']
        require(rows.get(address) == [address, target['mnemonic'], target['bytes']],
                f'Pinned geometry instruction changed at ${address:05X}')
        token_span(matches[address]['operand'], target, equates)
        decoded = decode_geometry_operand(bytes.fromhex(target['bytes']))
        require(decoded['decoded_mnemonic'] == target['mnemonic'] and decoded['value'] == target['value'],
                'Independently decoded geometry extension differs')
        expression = target['expression']
        factor = int(expression.rsplit('*', 1)[1]) if '*' in expression else 1
        name = expression.split('*')[0]
        require(CONSTANTS[name] * factor == decoded['value'], 'Geometry expression has a different value')
        context = next(x for x in contexts if x['start'] <= address < x['end_exclusive'])
        rewrites.append({key: target[key] for key in
                         ('address', 'mnemonic', 'bytes', 'original_operands', 'canonical_operands')}
                        | {'roles': [target['role']]})
        accesses.append({'address': address, **decoded, 'expression': expression,
                         'role': target['role'], 'context': context['label'],
                         'extension_address': address+2, 'extension_bytes': target['bytes'][4:]})
    require(len(rewrites) == 72 and len({x['address'] for x in rewrites}) == 72,
            'Expected exactly 72 distinct geometry instructions')
    kinds = Counter(x['kind'] for x in accesses)
    roles = Counter(x['role'] for x in accesses)
    require(dict(kinds) == {'immediate': 14, 'displacement': 58}, 'Geometry operand counts changed')
    dynamic = [{'address': 0x1BC46, 'bytes': 'd9cd', 'operation': 'ADDA.L A5,A4'},
               {'address': 0x1BEAE, 'bytes': 'd9cd', 'operation': 'ADDA.L A5,A4'}]
    for item in dynamic:
        require(rows[item['address']][2] == item['bytes'] and item['address'] not in {x['address'] for x in rewrites},
                'Dynamic stencil stride was changed')
    return {'schema_version': 1, 'version': 'R18',
            'provenance': {'origin': ORIGIN, 'image_bytes': IMAGE_SIZE, 'image_sha256': IMAGE_SHA256,
                           'retained_sprite_catalog_sha256': CATALOG_SHA256,
                           'instruction_census_sha256': CENSUS_SHA256},
            'summary': {'equates_total': 4, 'rewritten_instructions': 72, 'named_operands': 72,
                        'immediate_operands': 14, 'displacement_operands': 58,
                        'pinned_instruction_rows': 508, 'pinned_instruction_bytes': 1680,
                        'contexts': len(contexts), 'dynamic_stencil_increments_retained': 2,
                        'new_runtime_labels': 0, 'new_instruction_bytes': 0},
            'constants': [{'name': name, 'value': value, 'kind': kind, 'meaning': meaning}
                          for name, value, kind, meaning in CONSTANT_ROWS],
            'role_counts': dict(sorted(roles.items())), 'contexts': contexts,
            'instruction_rewrites': rewrites, 'accesses': accesses,
            'dynamic_stencil_increments': dynamic, 'instruction_census': census,
            'limits': [
                'These constants describe the established input/prepared register roles of the shared CPU helpers, not arbitrary raw entries.',
                'PlanarPlaneBytes separates planes within a scanline; PlanarRowBytes advances a full four-plane row.',
                'Collision masks and scenery stencil calculations retain separate names despite equal numeric row sizes.',
                'Stencil row advancement remains the caller-supplied A5 and is not forced to the initial-address multiplier.',
                'The flat-offset division/remainder algorithm and its word widths, clipping, row counts and memory footprints are unchanged.',
                'No hardware Blitter usage, new callable routine, live game observation or timing evidence is claimed.']}


def check_listing(text):
    values = {}
    for match in re.finditer(r'^([A-Za-z_]\w*)\s+[AE]:([0-9a-fA-F]+)\s*$', text, re.M):
        if match[1] in CONSTANTS:
            require(match[1] not in values, 'Duplicate planar equate in assembler symbols')
            values[match[1]] = int(match[2], 16)
    require(values == CONSTANTS, 'Assembled planar-equate values differ')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--image', type=Path, default=PROJECT/'build/reconstructed.bin')
    parser.add_argument('--source', type=Path, default=PROJECT/'source/ikplus.asm')
    parser.add_argument('--listing', type=Path)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    try:
        result = analyze(args.image.read_bytes(), args.source.read_bytes().decode('utf-8'))
        target = PROJECT/'docs/planar-operands.json'
        if args.check:
            require(json.loads(target.read_text()) == result, 'Planar operand catalog differs')
        else:
            target.write_text(json.dumps(result, indent=2) + '\n')
        if args.listing:
            check_listing(args.listing.read_text())
    except (ValueError, OSError) as error:
        parser.exit(1, f'FAIL: {error}\n')
    print(json.dumps({'status': 'PASS', **result['summary'], 'assembler_equates_checked': bool(args.listing)}))


if __name__ == '__main__':
    main()
