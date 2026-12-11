"""Locate full-line editorial comments without consuming IRA address markers."""

from __future__ import annotations

import re
from equate_layout import split_comment

ADDRESS = re.compile(r";\s*([0-9a-fA-F]{5,6})(?::|\s|$)")
ADDRESS_ONLY = re.compile(r"^\s*;\s*([0-9a-fA-F]{5,6})\s*$")
RAW_DATA_COMMENT = re.compile(r"^\s*;\s*(?:DC|DS)\.[BWL]\b", re.IGNORECASE)
LABEL = re.compile(r"^\s*[A-Za-z_][A-Za-z0-9_]*:\s*$")


def comment_groups(text):
    """Return comment text, placement and source-row indices at each address.

    IRA sometimes emits a standalone address comment before a string or a
    formatted data row. It is an address marker, not editorial prose. A
    commented-out DC spelling is likewise retained as technical source text.
    A marker and the following row describe one address, not two instructions.
    """
    groups, comments, indices, labels, offsets = {}, [], [], [], []
    marker = marker_index = None
    for index, line in enumerate(text.splitlines()):
        if line.lstrip().startswith(";"):
            match = ADDRESS_ONLY.fullmatch(line)
            if match:
                if marker is not None:
                    raise ValueError("Address markers without an intervening data row")
                marker, marker_index = int(match[1], 16), index
            elif not RAW_DATA_COMMENT.match(line):
                comments.append(line.lstrip()[1:].strip())
                indices.append(index)
            continue
        if LABEL.fullmatch(line):
            labels.append(index)
            offsets.append(len(comments))
            continue
        if not line.strip():
            continue
        match = ADDRESS.search(split_comment(line)[1])
        if match is None and marker is None:
            continue
        address = int(match[1], 16) if match else marker
        if marker is not None and address != marker:
            raise ValueError("Standalone and inline address markers disagree")
        if address in groups:
            raise ValueError(f"Duplicate addressed listing row: ${address:06X}")
        groups[address] = {
            "comments": comments, "label_offsets": offsets,
            "comment_indices": indices, "label_indices": labels,
            "row_index": index, "entry_index": marker_index if marker is not None else index,
        }
        comments, indices, labels, offsets = [], [], [], []
        marker = marker_index = None
    if marker is not None:
        raise ValueError("Trailing address marker without a data row")
    return groups


def rewrite_comments(text, replacements):
    """Replace only selected full-line comments, preserving all other bytes."""
    groups = comment_groups(text)
    lines = text.splitlines(keepends=True)
    remove, insert = set(), {}
    newline = "\r\n" if "\r\n" in text else "\n"
    if newline == "\r\n" and "\n" in text.replace("\r\n", ""):
        raise ValueError("Mixed source newline conventions")
    for address, replacement in replacements.items():
        if address not in groups:
            raise ValueError(f"Missing comment address ${address:06X}")
        group = groups[address]
        banner, comments = replacement["banner"], replacement["comments"]
        if any(not isinstance(s, str) or s != s.strip() or "\n" in s or "\r" in s
               for s in banner + comments):
            raise ValueError("Invalid editorial comment line")
        remove.update(group["comment_indices"])
        labels = group["label_indices"]
        before = labels[0] if labels else group["entry_index"]
        after = labels[-1] + 1 if labels else before
        if banner:
            insert.setdefault(before, []).extend(["-" * 78, *banner, "-" * 78])
        insert.setdefault(after, []).extend(comments)
    output = []
    for index, line in enumerate(lines):
        output.extend("; " + note + newline for note in insert.get(index, []))
        if index not in remove:
            output.append(line)
    return "".join(output)
