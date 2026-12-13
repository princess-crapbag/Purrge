"""Release check: every file the .toc loads must exist; Lua files must parse as Lua 5.1,
the language WoW runs, and XML files must be well formed. Run before packaging; exits non-zero on any problem."""
import pathlib
import sys
import xml.etree.ElementTree as ET

import lupa.lua51 as lua

root = pathlib.Path(__file__).resolve().parent.parent
toc = next(root.glob("*.toc"))
files = [line.strip() for line in toc.read_text(encoding="utf-8").splitlines()
         if line.strip() and not line.startswith("#")]
runtime = lua.LuaRuntime()
check = runtime.eval("function(s, name) local f, e = loadstring(s, name) return e end")
problems = 0
for name in files:
    path = root / name.replace("\\", "/")
    if not path.exists():
        print(f"missing: {name}")
        problems += 1
        continue
    if path.suffix.lower() == ".xml":
        try:
            ET.parse(path)
        except ET.ParseError as e:
            print(f"xml error: {name}: {e}")
            problems += 1
        continue
    err = check(path.read_text(encoding="utf-8"), "@" + name)
    if err:
        print(f"syntax error: {err}")
        problems += 1
print(f"{len(files)} files checked, {problems} problem(s)")
sys.exit(1 if problems else 0)
