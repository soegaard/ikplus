"""Stable, space-padded EQU columns without changing expressions or comments.

The normal columns are zero-based 40 (EQU), 48 (value), and 56 (comment).
Longer names/expressions move the necessary column to the next eight-column
boundary; no token is truncated. All other listing lines are retained exactly.
"""

from __future__ import annotations

import re


EQUATE = re.compile(r"^([A-Za-z_]\w*)[ \t]+(EQU)[ \t]+(.*)$", re.IGNORECASE)
EQU_COLUMN = 40
VALUE_COLUMN = 48
COMMENT_COLUMN = 56


def next_column(length, minimum):
    """Leave at least one space, advancing only to an eight-column boundary."""
    return max(minimum, (length // 8 + 1) * 8)


def split_comment(tail):
    """Find an assembly comment, ignoring semicolons within quoted literals."""
    quote = None
    index = 0
    while index < len(tail):
        char = tail[index]
        if quote is not None:
            if char == quote:
                if index + 1 < len(tail) and tail[index + 1] == quote:
                    index += 2
                    continue
                quote = None
        elif char in ("'", '"'):
            quote = char
        elif char == ";":
            return tail[:index].strip(" \t"), tail[index:]
        index += 1
    return tail.strip(" \t"), ""


def parse_equate(line):
    """Return exact name, directive, expression, comment and newline, or None."""
    newline = "\r\n" if line.endswith("\r\n") else "\n" if line.endswith("\n") else ""
    body = line[:-len(newline)] if newline else line
    match = EQUATE.fullmatch(body)
    if match is None:
        return None
    name, directive, tail = match.groups()
    expression, comment = split_comment(tail)
    if not expression:
        raise ValueError(f"Missing EQU expression: {name}")
    return name, directive, expression, comment, newline


def render_equate(row, equ_column, comment_column):
    name, directive, expression, comment, newline = row
    value_column = equ_column + (VALUE_COLUMN - EQU_COLUMN)
    prefix = name.ljust(equ_column) + directive
    prefix = prefix.ljust(value_column) + expression
    if comment:
        prefix = prefix.ljust(comment_column) + comment
    return prefix + newline


def format_equates(source):
    """Align every EQU row; leave instruction/data lines and tokens unchanged."""
    lines = source.splitlines(keepends=True)
    rows = [parse_equate(line) for line in lines]
    present = [row for row in rows if row is not None]
    if not present:
        return source
    equ_column = next_column(max(len(row[0]) for row in present), EQU_COLUMN)
    value_column = equ_column + (VALUE_COLUMN - EQU_COLUMN)
    comment_column = max(
        [equ_column + (COMMENT_COLUMN - EQU_COLUMN)] +
        [next_column(value_column + len(row[2]), COMMENT_COLUMN)
         for row in present if row[3]])
    return "".join(render_equate(row, equ_column, comment_column) if row else line
                   for line, row in zip(lines, rows))


def format_equate(name, expression, comment=""):
    """Render one generated definition; comment includes its semicolon."""
    if not re.fullmatch(r"[A-Za-z_]\w*", name):
        raise ValueError("Invalid EQU identifier")
    if comment and not comment.startswith(";"):
        raise ValueError("An EQU comment must begin with a semicolon")
    if any(char in expression + comment for char in "\r\n"):
        raise ValueError("EQU fields must fit on one line")
    return format_equates(f"{name} EQU {expression}" + (" " + comment if comment else ""))


def canonicalize_block(lines, begin, end, newline="\n"):
    """Migrate validated markers and alignment while preserving local comments."""
    if len(lines) < 2:
        raise ValueError("Incomplete EQU block")
    return format_equates("".join([begin + newline, *lines[1:-1], end + newline]))
