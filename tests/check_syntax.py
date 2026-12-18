"""Fails if any addon source file does not parse.

The unit tests only load Constants.lua and Classify.lua, and they run on
lupa's default Lua, which is newer than the game's. This compiles every .lua
file under AntiquityCurator/ with Lua 5.1, the version ESO runs, so a typo in
UI.lua or a construct 5.1 lacks (goto, //, bit operators) fails here instead
of at login. It also checks every .xml file is well-formed.

Usage:  py -3 tests/check_syntax.py
Needs:  py -3 -m pip install lupa
"""

import os
import sys
import xml.etree.ElementTree as ElementTree

try:
    from lupa import lua51
except ImportError:
    sys.exit("lupa with its Lua 5.1 runtime is not installed. Run: py -3 -m pip install lupa")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = os.path.join(ROOT, "AntiquityCurator")


def addon_files(suffix):
    found = []
    for folder, _, names in os.walk(ADDON):
        found += [os.path.join(folder, n) for n in names if n.endswith(suffix)]
    return sorted(found)


def main():
    lua = lua51.LuaRuntime()
    if lua.eval("_VERSION") != "Lua 5.1":
        sys.exit("lupa.lua51 is not Lua 5.1: " + lua.eval("_VERSION"))
    # Compile only: loadstring parses the chunk and never runs it.
    compile_error = lua.eval("""
        function(source, name)
            local fn, err = loadstring(source, name)
            return fn and "" or tostring(err)
        end
    """)

    problems = []
    lua_files = addon_files(".lua")
    for path in lua_files:
        relative = os.path.relpath(path, ROOT).replace(os.sep, "/")
        with open(path, "rb") as handle:
            error = compile_error(handle.read(), "@" + relative)
        if error:
            problems.append(error)

    xml_files = addon_files(".xml")
    for path in xml_files:
        relative = os.path.relpath(path, ROOT).replace(os.sep, "/")
        try:
            ElementTree.parse(path)
        except ElementTree.ParseError as error:
            problems.append(f"{relative}: {error}")

    if problems:
        sys.exit("\n".join(problems))
    print(f"{len(lua_files)} Lua files compile as Lua 5.1, {len(xml_files)} XML files are well-formed")


if __name__ == "__main__":
    main()
