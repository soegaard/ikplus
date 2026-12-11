"""Test helper that treats reflowed full-line comments as continuous prose."""

from __future__ import annotations

import re


class ReflowAwareText(str):
    """A string whose membership test also ignores source-comment line wraps.

    The underlying string is unchanged, so regular expressions, splitlines,
    hashes and source-layout checks still inspect the real listing. Only
    ``needle in text`` gains a second search over adjacent full-line comments.
    """

    def __new__(cls, text: str):
        result = super().__new__(cls, text)
        result._reflowed = re.sub(r"\n;[ \t]*", " ", text)
        return result

    def __contains__(self, needle: object) -> bool:
        return super().__contains__(needle) or (
            isinstance(needle, str) and needle in self._reflowed
        )


def reflow_aware(text: str) -> ReflowAwareText:
    return ReflowAwareText(text)
