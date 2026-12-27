"""Check the syntax of every .lua file in the addon. Needs: pip install lupa"""
import pathlib, sys
from lupa import LuaRuntime

load = LuaRuntime().eval("function(s) local f, e = (loadstring or load)(s) return e end")
bad = 0
for path in pathlib.Path(__file__).resolve().parents[1].rglob("*.lua"):
    error = load(path.read_text(encoding="utf-8"))
    if error:
        bad += 1
        print(path, error)
print("errors:", bad)
sys.exit(1 if bad else 0)
