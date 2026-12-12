# Reempaqueta un pak de UnrealPak (v8) en el formato v3 que usan los mods del juego.
# Uso: python3 pak3b.py <entrada.pak> <salida.pak>
import struct, hashlib, sys
# Con Blender: blender --background --python pak3b.py -- <entrada> <salida>
ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
MAGIC = 0x5A6F12E1
src = open(ARGS[0], 'rb').read()
tail = src[-400:]
at = tail.rfind(struct.pack('<I', MAGIC))
assert at >= 0, 'no es un pak'
ver, ioff, isz = struct.unpack_from('<Iqq', tail, at + 4)
idx = src[ioff:ioff + isz]
ml = struct.unpack_from('<i', idx, 0)[0]; mount = idx[4:4 + ml - 1].decode(); p = 4 + ml
n = struct.unpack_from('<i', idx, p)[0]; p += 4
files = []
for _ in range(n):
    l = struct.unpack_from('<i', idx, p)[0]; name = idx[p + 4:p + 4 + l - 1].decode(); p += 4 + l
    o, s, u = struct.unpack_from('<qqq', idx, p); p += 24
    cm = struct.unpack_from('<I', idx, p)[0]; p += 4; h = idx[p:p + 20]; p += 20
    assert cm == 0, 'entrada comprimida: ' + name
    enc = idx[p]; p += 1; bs = struct.unpack_from('<I', idx, p)[0]; p += 4
    assert not enc, 'entrada cifrada: ' + name
    data = src[o + 53:o + 53 + s]
    assert hashlib.sha1(data).digest() == h, name
    full = (mount + name).replace('../../../', '')
    files.append((full, data))
print('version', ver, 'montaje', mount, [f[0] for f in files])
def fstr(s):
    b = s.encode() + b'\0'; return struct.pack('<i', len(b)) + b
out = bytearray(); index = bytearray(fstr('../../../') + struct.pack('<i', len(files)))
for name, data in files:
    off = len(out); h = hashlib.sha1(data).digest()
    out += struct.pack('<qqqI', 0, len(data), len(data), 0) + h + b'\0' + struct.pack('<I', 0) + data
    index += fstr(name) + struct.pack('<qqqI', off, len(data), len(data), 0) + h + b'\0' + struct.pack('<I', 0)
ioff = len(out); out += index
out += struct.pack('<IIqq', MAGIC, 3, ioff, len(index)) + hashlib.sha1(index).digest()
open(ARGS[1], 'wb').write(out); print('escrito', len(out))
