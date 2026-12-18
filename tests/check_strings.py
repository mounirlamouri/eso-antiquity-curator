"""Fails if the addon uses an SI_ACUR_* string id that en.lua does not define.

An undefined id is nil in the game, so GetString(SI_ACUR_TYPO) shows an empty
label and a text="SI_ACUR_TYPO" attribute shows the raw id. This collects every
SI_ACUR_* name in the addon's .lua and .xml files, outside comments, and checks
Localization/en.lua defines it. Strings en.lua defines but nothing uses are
listed without failing.

Usage:  py -3 tests/check_strings.py
"""

import os
import re
import sys
import xml.etree.ElementTree as ElementTree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = os.path.join(ROOT, "AntiquityCurator")
LOCALIZATION = os.path.join(ADDON, "Localization")

STRING_ID = re.compile(r"\bSI_ACUR_\w+")
DEFINITION = re.compile(r'^\s*ZO_CreateStringId\("(SI_\w+)"', re.MULTILINE)
LONG_BRACKET = re.compile(r"\[(=*)\[")


def strip_lua_comments(source):
    """The source with its comments removed and its strings kept.

    Walks the text once so a "--" inside a string is not taken for a comment
    and a quote inside a comment does not open a string.
    """
    out = []
    i, n = 0, len(source)
    while i < n:
        if source.startswith("--", i):
            bracket = LONG_BRACKET.match(source, i + 2)
            if bracket:
                close = "]" + bracket.group(1) + "]"
                end = source.find(close, bracket.end())
                i = n if end < 0 else end + len(close)
            else:
                end = source.find("\n", i)
                i = n if end < 0 else end
            continue
        char = source[i]
        bracket = LONG_BRACKET.match(source, i) if char == "[" else None
        if bracket:
            close = "]" + bracket.group(1) + "]"
            end = source.find(close, bracket.end())
            end = n if end < 0 else end + len(close)
            out.append(source[i:end])
            i = end
        elif char in "\"'":
            j = i + 1
            while j < n and source[j] != char and source[j] != "\n":
                j += 2 if source[j] == "\\" else 1
            out.append(source[i:j + 1])
            i = j + 1
        else:
            out.append(char)
            i += 1
    return "".join(out)


def ids_in_xml(path):
    """Ids in attribute values and in element text (inline Lua handlers).

    The parser drops <!-- --> comments; Lua comments in handlers are stripped.
    """
    found = set()
    for element in ElementTree.parse(path).iter():
        for value in element.attrib.values():
            found |= set(STRING_ID.findall(value))
        if element.text:
            found |= set(STRING_ID.findall(strip_lua_comments(element.text)))
    return found


def main():
    with open(os.path.join(LOCALIZATION, "en.lua"), encoding="utf-8") as handle:
        defined = set(DEFINITION.findall(handle.read()))

    used = {}
    for folder, _, names in os.walk(ADDON):
        if os.path.samefile(folder, LOCALIZATION):
            continue
        for name in sorted(names):
            path = os.path.join(folder, name)
            relative = os.path.relpath(path, ADDON).replace(os.sep, "/")
            if name.endswith(".lua"):
                with open(path, encoding="utf-8") as handle:
                    ids = set(STRING_ID.findall(strip_lua_comments(handle.read())))
            elif name.endswith(".xml"):
                ids = ids_in_xml(path)
            else:
                continue
            for string_id in ids:
                used.setdefault(string_id, []).append(relative)

    missing = sorted(set(used) - defined)
    if missing:
        sys.exit("\n".join(f"{', '.join(used[s])} uses {s}, which en.lua does not define" for s in missing))

    unused = sorted(s for s in defined - set(used) if s.startswith("SI_ACUR_"))
    print(f"{len(used)} SI_ACUR_* ids used, all defined in en.lua")
    if unused:
        print("defined but not used (not an error): " + ", ".join(unused))


if __name__ == "__main__":
    main()
