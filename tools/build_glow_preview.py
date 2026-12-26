"""Previews the glows without the game: runs the real Glow.lua on mocked frames and draws what it does.

Usage: python tools/build_glow_preview.py path/to/lua51.dll   (needs Pillow)
Writes tools/glow_preview.html (plays all tiers) and media/glow_preview.png (contact sheet).
"""
import base64
import io
import json
import math
import os
import sys
import tempfile

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.join(ROOT, "tests"))
from run import dll_path, run  # noqa: E402

FPS, SECONDS, ICON = 60, 12, 36
LOOKS = [("bronze", "Bronze"), ("silver", "Silver"), ("gold", "Gold"), ("divine", "Top: Divine"), ("class", "Top: Class (mage)")]
DUMP = r'''
math.randomseed(7)
local out = assert(io.open(OUT, "w"))
for _, look in ipairs({ "bronze", "silver", "gold", "divine", "class" }) do
    local Mock = assert(loadfile("tests/mock_frames.lua"))()
    RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
    UnitClass = function() return "Mage", "MAGE" end
    local ns = {}
    assert(loadfile("Glow.lua"))("RainbowUpgrade", ns)
    ns.Glow.SetStyle({ topStyle = look, intensity = INTENSITY })
    local b = CreateFrame("Button"); b:SetSize(36, 36)
    ns.Glow.Show(b, (look == "divine" or look == "class") and "rainbow" or look)
    for i = 0, FRAMES - 1 do
        for _, d in ipairs(Mock.Draw(b)) do
            local m = d.mask
            out:write(table.concat({ look, i, d.file:match("(%w+)%.tga"), d.blend, d.mirror and 1 or 0, d.flip and 1 or 0,
                m and m.file:match("(%w+)%.tga") or "-", m and m.w or 0,
                ("%.3f,%.3f,%.3f"):format(d.color[1], d.color[2], d.color[3]),
                ("%.2f %.2f %.2f %.2f %.1f %.3f"):format(d.x, d.y, d.w, d.h, d.rot, d.alpha) }, " "), "\n")
        end
        Mock.Advance(1 / FPS)
    end
end
out:close()
'''


def record(dll):
    """{look: [frame: [(layer index, x, y, w, h, rot, alpha)]]} and the list of layers"""
    path = os.path.join(tempfile.mkdtemp(), "glow.txt")
    head = f"OUT={json.dumps(path.replace(os.sep, '/'))} FRAMES={FPS * SECONDS} FPS={FPS} INTENSITY=0.9\n"
    error = run(dll, head + DUMP)
    if error:
        sys.exit(error)
    layers, index, looks = [], {}, {k: [[] for _ in range(FPS * SECONDS)] for k, _ in LOOKS}
    for line in open(path):
        p = line.split()
        key = tuple(p[2:9])
        if key not in index:
            index[key] = len(layers)
            layers.append({"tex": p[2], "blend": p[3], "mirror": int(p[4]), "flip": int(p[5]), "mask": None if p[6] == "-" else p[6],
                           "maskSize": float(p[7]), "color": [float(c) for c in p[8].split(",")]})
        looks[p[0]][int(p[1])].append([index[key]] + [float(v) for v in p[9:]])
    os.remove(path)
    return layers, looks


def sample_icon(n=128):
    """A stand-in item icon (drawn here, not game art)"""
    im = Image.new("RGB", (n, n))
    px = im.load()
    for y in range(n):
        for x in range(n):
            k = 1 - min(1, math.hypot(x - n * .45, y - n * .4) / n)
            px[x, y] = (int(20 + 45 * k), int(24 + 50 * k), int(38 + 62 * k))
    d = ImageDraw.Draw(im)
    d.polygon([(104, 14), (112, 22), (54, 84), (44, 74)], fill=(168, 176, 190))
    d.polygon([(104, 14), (108, 18), (49, 79), (44, 74)], fill=(214, 220, 230))
    d.line([(32, 66), (62, 96)], fill=(150, 104, 52), width=9)
    d.line([(44, 84), (24, 104)], fill=(92, 58, 36), width=10)
    d.ellipse([15, 99, 31, 115], fill=(150, 104, 52))
    return im.filter(ImageFilter.GaussianBlur(0.8))


TEX = {}


def texture(name):
    if name not in TEX:
        TEX[name] = Image.open(os.path.join(ROOT, "media", "glow", name + ".tga")).getchannel("A")
    return TEX[name]


def stamp(alpha, w, h, rot, x, y, size):
    """Places an alpha texture on a square canvas of `size` px, centred at x, y (y down)"""
    out = Image.new("L", (size, size))
    im = alpha.resize((max(1, round(w)), max(1, round(h))), Image.LANCZOS)
    if rot:
        im = im.rotate(rot, Image.BICUBIC, expand=True)
    out.paste(im, (round(x - im.width / 2), round(y - im.height / 2)))
    return out


def render(layers, frame, icon, scale, cell, bg=(17, 17, 22)):
    """One icon with its glow; scale = px per game unit, cell = canvas size in game units"""
    size = round(cell * scale)
    img = Image.new("RGB", (size, size), bg)
    side = round(ICON * scale)
    mid = size / 2
    img.paste(icon.resize((side, side), Image.LANCZOS), (round(mid - side / 2), round(mid - side / 2)))
    for i, x, y, w, h, rot, a in frame:
        L = layers[i]
        t = texture(L["tex"])
        if L["mirror"]:
            t = t.transpose(Image.FLIP_LEFT_RIGHT)
        if L["flip"]:
            t = t.transpose(Image.FLIP_TOP_BOTTOM)
        m = stamp(t, w * scale, h * scale, rot, mid + x * scale, mid - y * scale, size)
        if L["mask"]:
            s = L["maskSize"] * scale
            m = ImageChops.multiply(m, stamp(texture(L["mask"]), s, s, 0, mid, mid, size))
        m = m.point(lambda v, a=a: v * a)
        color = tuple(round(c * 255) for c in L["color"])
        if L["blend"] == "ADD":
            img = ImageChops.add(img, Image.composite(Image.new("RGB", img.size, color), Image.new("RGB", img.size), m))
        else:
            img.paste(color, (0, 0), m)
    return img


def sheet(layers, looks, icon):
    rows = [("bronze", [0.1, 0.35, 1.2, 2.2, 3.4, 4.6, 6.0, 8.0]), ("silver", [0.1, 0.35, 0.7, 2.6, 3.2, 3.7, 4.4, 6.0]),
            ("gold", [0.15, 0.45, 0.65, 0.85, 1.6, 2.6, 4.4, 7.2]), ("divine", [0.15, 0.3, 0.38, 0.5, 0.75, 1.1, 3.0, 7.0]),
            ("class", [0.15, 0.3, 0.38, 0.5, 0.75, 1.1, 3.0, 7.0])]
    big, small, cell = 2.4, 1, 72
    w, h = round(cell * big), round(cell * big) + 18
    left = 150
    out = Image.new("RGB", (left + w * 8 + 10, (h + 8) * len(rows) + 10), (17, 17, 22))
    d = ImageDraw.Draw(out)
    try:
        font, tiny = ImageFont.truetype("segoeui.ttf", 17), ImageFont.truetype("segoeui.ttf", 12)
    except OSError:
        font = tiny = ImageFont.load_default()
    for r, (look, times) in enumerate(rows):
        y = 6 + r * (h + 8)
        d.text((12, y + 14), dict(LOOKS)[look], font=font, fill=(235, 235, 240))
        d.text((12, y + 40), "real size (36 px)", font=tiny, fill=(140, 140, 150))
        for c, t in enumerate(times):
            frame = looks[look][round(t * FPS)]
            out.paste(render(layers, frame, icon, big, cell), (left + c * w, y + 16))
            d.text((left + c * w + w / 2 - 12, y), f"{t:.2f}s", font=tiny, fill=(140, 140, 150))
        for c, t in enumerate((times[3], times[7])):
            out.paste(render(layers, looks[look][round(t * FPS)], icon, small, cell), (4 + c * 72, y + 62))
    return out


PAGE = """<!doctype html><meta charset="utf-8"><title>RainbowUpgrade glow preview</title>
<style>body{background:#111116;color:#e8e8ee;font:15px/1.5 system-ui,sans-serif;margin:24px}p{color:#9a9aa6;max-width:70ch}
#g{display:flex;flex-wrap:wrap;gap:20px}figure{margin:0;text-align:center}canvas{display:block;margin:auto}
button{font:inherit;padding:6px 14px;margin-right:8px;cursor:pointer}label{margin-right:8px}</style>
<h1 style="font-size:20px">Glow preview</h1>
<p>Recorded from the real Glow.lua, at large and real (36 px) size. Each loop starts with the arrival of a new item, then rests.</p>
<p><button id="r">Replay arrival</button><label>Speed <input id="s" type="range" min="0.1" max="1" step="0.1" value="1"></label></p>
<div id="g"></div>
<script>
const D=/*DATA*/;
const imgs={},load=Object.entries(D.tex).map(([k,v])=>new Promise(ok=>{const i=new Image;i.onload=()=>{imgs[k]=i;ok()};i.src=v}));
const tints={};
function tint(L){const k=L.tex+L.color;if(tints[k])return tints[k];const i=imgs[L.tex],c=document.createElement('canvas');c.width=i.width;c.height=i.height;
 const x=c.getContext('2d');x.drawImage(i,0,0);x.globalCompositeOperation='source-in';x.fillStyle='rgb('+L.color.map(v=>v*255)+')';x.fillRect(0,0,c.width,c.height);return tints[k]=c}
const tmp=document.createElement('canvas');
function put(x,img,cx,cy,w,h,rot,L){x.save();x.translate(cx,cy);x.rotate(-rot*Math.PI/180);x.scale(L&&L.mirror?-1:1,L&&L.flip?-1:1);x.drawImage(img,-w/2,-h/2,w,h);x.restore()}
function draw(c,frame,S){const x=c.getContext('2d'),m=c.width/2;x.globalCompositeOperation='source-over';x.globalAlpha=1;x.fillStyle='#111116';x.fillRect(0,0,c.width,c.height);
 x.drawImage(imgs.icon,m-18*S,m-18*S,36*S,36*S);
 for(const [i,X,Y,W,H,R,A] of frame){const L=D.layers[i];let img=tint(L);x.globalAlpha=A;x.globalCompositeOperation=L.blend=='ADD'?'lighter':'source-over';
  if(L.mask){tmp.width=tmp.height=c.width;const t=tmp.getContext('2d');put(t,img,m+X*S,m-Y*S,W*S,H*S,R,L);t.globalCompositeOperation='destination-in';put(t,imgs[L.mask],m,m,L.maskSize*S,L.maskSize*S,0);x.drawImage(tmp,0,0)}
  else put(x,img,m+X*S,m-Y*S,W*S,H*S,R,L)}}
Promise.all(load).then(()=>{const r=devicePixelRatio||1,cs=[];for(const [k,name] of D.looks){const f=document.createElement('figure');f.innerHTML='<b>'+name+'</b>';
 for(const S of [4,1]){const c=document.createElement('canvas');c.width=c.height=76*S*r;c.style.width=c.style.height=76*S+'px';f.append(c);cs.push([c,k,S*r])}g.append(f)}
 let t=0,last=0;document.getElementById('r').onclick=()=>t=0;
 (function go(now){t=(t+(now-last)/1000*s.value)%D.seconds;last=now;for(const [c,k,S] of cs)draw(c,D.frames[k][Math.floor(t*D.fps)]||[],S);requestAnimationFrame(go)})(0)});
</script>
"""


def main():
    dll = dll_path() or sys.exit(__doc__)
    layers, looks = record(dll)
    icon = sample_icon()

    def uri(im):
        buf = io.BytesIO()
        im.save(buf, "PNG", optimize=True)
        return "data:image/png;base64," + base64.b64encode(buf.getvalue()).decode()

    names = {L["tex"] for L in layers} | {L["mask"] for L in layers if L["mask"]}
    data = {"fps": FPS, "seconds": SECONDS, "looks": LOOKS, "layers": layers, "frames": looks, "tex": {"icon": uri(icon)}}
    for n in names:
        a = texture(n)
        im = Image.new("RGBA", a.size, (255, 255, 255, 0))
        im.putalpha(a)
        data["tex"][n] = uri(im)
    with open(os.path.join(ROOT, "tools", "glow_preview.html"), "w", encoding="utf-8", newline="\n") as f:
        f.write(PAGE.replace("/*DATA*/", json.dumps(data, separators=(",", ":"))))
    sheet(layers, looks, icon).save(os.path.join(ROOT, "media", "glow_preview.png"), optimize=True)
    print("wrote tools/glow_preview.html and media/glow_preview.png")


if __name__ == "__main__":
    main()
