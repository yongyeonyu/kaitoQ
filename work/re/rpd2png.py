import struct, os, sys, glob
from PIL import Image
sys.path.insert(0, "re")
from rpd_unpack import unpack_rpd

def rpd_to_image(data):
    h0,h1,h2,h3 = struct.unpack("<IIII", data[:16])
    hdr, buf = unpack_rpd(data)
    assert buf[:4] == b"\x28\x00\x00\x00", buf[:4]
    biSize, w, h, planes, bpp, comp, sizeimg, xppm, yppm, clrused, clrimp = struct.unpack("<IiiHHIIiiII", buf[:40])
    topdown = h < 0
    h = abs(h)
    pal_off = biSize
    npal = clrused if clrused else (1 << bpp if bpp <= 8 else 0)
    if npal > 256: npal = 256
    pal = []
    for i in range(npal):
        b,g,r,_ = buf[pal_off+i*4: pal_off+i*4+4]
        pal.append((r,g,b))
    pix_off = pal_off + npal*4
    stride = ((w*bpp + 31)//32)*4
    raw = buf[pix_off:pix_off+stride*h]
    if len(raw) < stride*h:
        raise ValueError(f"short pixel data {len(raw)} < {stride*h}")
    im = Image.new("P", (w, h))
    px = bytearray(w*h)
    if bpp == 8:
        for y in range(h):
            px[y*w:(y+1)*w] = raw[y*stride:y*stride+w]
    elif bpp == 4:
        for y in range(h):
            row = raw[y*stride:(y+1)*stride]
            for x in range(w):
                b = row[x//2]
                px[y*w+x] = (b >> 4) if x % 2 == 0 else (b & 0xF)
    elif bpp == 1:
        for y in range(h):
            row = raw[y*stride:(y+1)*stride]
            for x in range(w):
                px[y*w+x] = (row[x//8] >> (7 - (x % 8))) & 1
    elif bpp == 24:
        rgb = raw
        im2 = Image.frombytes("RGB", (w, h), rgb)
        # rows are BGR in DIB
        r,g,b = im2.split()
        im2 = Image.merge("RGB", (b,g,r))
        if not topdown: im2 = im2.transpose(Image.FLIP_TOP_BOTTOM)
        return im2, dict(w=w,h=h,bpp=bpp,pal=npal,sizeimg=sizeimg,total=len(buf))
    else:
        raise ValueError(f"unsupported bpp {bpp}")
    im.frombytes(bytes(px))
    im.putpalette([c for rgb in pal for c in rgb] + [0]*(768-len(pal)*3))
    if not topdown:
        im = im.transpose(Image.FLIP_TOP_BOTTOM)
    return im, dict(w=w,h=h,bpp=bpp,pal=npal,sizeimg=sizeimg,total=len(buf))

if __name__ == "__main__":
    os.makedirs("re/rpd_png", exist_ok=True)
    files = sorted(glob.glob("image/fs/GAME/DATA/*.RPD"))
    fails = []
    for f in files:
        d = open(f,"rb").read()
        name = os.path.basename(f)[:-4]
        try:
            im, info = rpd_to_image(d)
            im.save(f"re/rpd_png/{name}.png")
            print(f"{name}: {info}")
        except Exception as e:
            fails.append((name, str(e)))
            print(f"{name}: FAIL {type(e).__name__} {e}")
    print("FAILS:", fails)
