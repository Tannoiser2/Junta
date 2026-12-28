# riduce la texture di un glb di Meshy (2k png -> jpg piccolo) per il web
import sys, io
from pygltflib import GLTF2, BufferFormat
from PIL import Image
src, dst, lato = sys.argv[1], sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 512
g = GLTF2().load(src)
g.convert_buffers(BufferFormat.DATAURI) if False else None
blob = g.binary_blob()
nuovi = []
for im in g.images:
    bv = g.bufferViews[im.bufferView]
    dati = blob[bv.byteOffset or 0:(bv.byteOffset or 0) + bv.byteLength]
    img = Image.open(io.BytesIO(dati)).convert('RGB')
    img = img.resize((lato, lato), Image.LANCZOS)
    b = io.BytesIO(); img.save(b, 'JPEG', quality=85)
    nuovi.append((im, b.getvalue()))
# ricostruisco il buffer: dati originali + immagini nuove in coda
out = bytearray(blob)
for im, d in nuovi:
    while len(out) % 4: out.append(0)
    bv = g.bufferViews[im.bufferView]
    bv.byteOffset = len(out); bv.byteLength = len(d)
    out += d
    im.mimeType = 'image/jpeg'
g.buffers[0].byteLength = len(out)
g.set_binary_blob(bytes(out))
g.save_binary(dst)
