"""Write skin_preview.png from lua/evil_worm/cl_skin.lua. Needs: pip install lupa"""
import pathlib, struct, zlib
from lupa import LuaRuntime

SIZE = 512
here = pathlib.Path(__file__).resolve().parent
lua = LuaRuntime()
lua.execute("CLIENT = false")
lua.execute((here.parent / "lua/evil_worm/skin.lua").read_text(encoding="utf-8"))
lua.execute((here.parent / "lua/evil_worm/cl_skin.lua").read_text(encoding="utf-8"))
texel = lua.eval("EvilWorm.Skin.Texel")

def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

for style in (1, 2, 3, 4):
    rows = bytearray()
    for y in range(SIZE):
        rows.append(0)
        for x in range(SIZE):
            rows.extend(int(c * 255 + 0.5) for c in texel((x + 0.5) / SIZE, (y + 0.5) / SIZE, style))
    (here / f"skin_preview_{style}.png").write_bytes(
        b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(bytes(rows))) + chunk(b"IEND", b""))
    print(f"skin_preview_{style}.png written")
