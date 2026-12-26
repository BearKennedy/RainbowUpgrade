"""Runs tests/*_test.lua with a Lua 5.1 / LuaJIT DLL you already have.

Usage: python tests/run.py path/to/lua51.dll   (or set LUA_DLL)
RGU_SCORING=path/to/Scoring.lua tests another version of the scoring file.
"""
import ctypes
import glob
import os
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


def run(dll, code):
    """Runs a chunk of Lua in the addon folder; returns an error message or None."""
    os.chdir(ROOT)
    lua = ctypes.CDLL(os.path.abspath(dll))
    lua.luaL_newstate.restype = ctypes.c_void_p
    lua.luaL_openlibs.argtypes = [ctypes.c_void_p]
    lua.luaL_loadstring.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
    lua.lua_pcall.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int]
    lua.lua_tolstring.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
    lua.lua_tolstring.restype = ctypes.c_char_p
    L = lua.luaL_newstate()
    lua.luaL_openlibs(L)
    if lua.luaL_loadstring(L, code.encode()) or lua.lua_pcall(L, 0, 0, 0):
        return lua.lua_tolstring(L, -1, None).decode(errors="replace")


def dll_path():
    path = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("LUA_DLL")
    return os.path.abspath(path) if path else None


if __name__ == "__main__":
    dll = dll_path() or sys.exit(__doc__)
    os.chdir(ROOT)
    errors = [run(dll, f'dofile("tests/{os.path.basename(t)}")') for t in sorted(glob.glob("tests/*_test.lua"))]
    if any(errors):
        sys.exit("\n".join(e for e in errors if e))
