"""Run Lua 5.4 fixtures headlessly with the installed BizHawk Lua DLL."""
import ctypes as c
import os
from pathlib import Path
import sys


def run(path, compile_only=False, fixture_data=None):
    lua = c.CDLL(os.environ.get('DQ9_LUA_DLL', r'C:\Games\bizhawk\dll\lua54.dll'))
    bindings = {
        'luaL_newstate': (c.c_void_p, ()),
        'luaL_openlibs': (None, (c.c_void_p,)),
        'luaL_loadfilex': (c.c_int, (c.c_void_p, c.c_char_p, c.c_char_p)),
        'lua_pushlstring': (c.c_void_p, (c.c_void_p, c.c_char_p, c.c_size_t)),
        'lua_setglobal': (None, (c.c_void_p, c.c_char_p)),
        'lua_pcallk': (c.c_int, (c.c_void_p, c.c_int, c.c_int, c.c_int, c.c_void_p, c.c_void_p)),
        'lua_tolstring': (c.c_char_p, (c.c_void_p, c.c_int, c.c_void_p)),
        'lua_close': (None, (c.c_void_p,)),
    }
    for name, (ret, args) in bindings.items():
        fn = getattr(lua, name)
        fn.restype, fn.argtypes = ret, args
    state = lua.luaL_newstate()
    if not state:
        raise RuntimeError('Could not create a Lua state.')
    try:
        lua.luaL_openlibs(state)
        if fixture_data is not None:
            lua.lua_pushlstring(state, fixture_data, len(fixture_data))
            lua.lua_setglobal(state, b'DQ9_FIXTURE_DATA')
        status = lua.luaL_loadfilex(state, os.fsencode(path), None)
        if status == 0 and not compile_only:
            status = lua.lua_pcallk(state, 0, 0, 0, None, None)
        if status:
            raise RuntimeError(lua.lua_tolstring(state, -1, None).decode('utf-8', errors='replace'))
    finally:
        lua.lua_close(state)


if __name__ == '__main__':
    compile_only = sys.argv[1] == '--compile'
    for path in sys.argv[2 if compile_only else 1:]:
        run(Path(path), compile_only)
        print(f'PASS {path}')
