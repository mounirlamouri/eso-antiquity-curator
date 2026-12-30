"""Runs the addon's Lua tests outside the game.

Classify.lua calls no game API, so it loads into a plain Lua runtime with
nothing stubbed. reminders_test.lua stubs what Reminders.lua calls and drives
it through logins, reloads and zone changes, then checks the other chat lines
(AntiquityCurator.lua). Everything else that reads the game (Model, UI) is only
exercised in the client.

Usage:  py -3 tests/run.py
Needs:  py -3 -m pip install lupa
"""

import io
import os
import sys

try:
    from lupa import LuaRuntime
except ImportError:
    sys.exit("lupa is not installed. Run: py -3 -m pip install lupa")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = os.path.join(ROOT, "AntiquityCurator")

# Load order matters: Constants.lua creates the global namespace the rest attach to.
SOURCES = [
    os.path.join(ADDON, "Constants.lua"),
    os.path.join(ADDON, "Classify.lua"),
    os.path.join(ROOT, "tests", "classify_test.lua"),
    os.path.join(ROOT, "tests", "reminders_test.lua"),
]


def main():
    lua = LuaRuntime()
    # Constants.lua anchors the saved window position with these game globals.
    lua.execute("CENTER = 128")
    run = lua.eval("""
        function(src, name)
            local fn, err = load(src, name)
            if not fn then return "load: " .. tostring(err) end
            local ok, runErr = pcall(fn)
            if not ok then return tostring(runErr) end
            return ""
        end
    """)

    def load_addon_file(name):
        with io.open(os.path.join(ADDON, name), encoding="utf-8") as handle:
            error = run(handle.read(), "@" + name)
        if error:
            raise RuntimeError(error)

    # reminders_test.lua loads Reminders.lua again for each simulated /reloadui.
    lua.globals().LoadAddonFile = load_addon_file

    for path in SOURCES:
        with io.open(path, encoding="utf-8") as handle:
            source = handle.read()
        error = run(source, "@" + os.path.relpath(path, ROOT))
        if error:
            print(error)
            sys.exit(1)

    print("all tests passed")


if __name__ == "__main__":
    main()
