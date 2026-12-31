"""render.py 目录：把 export.lua 写出的绘制变成图片（目录/名称.png）

贴图、SVG、文字在这里变成位图，绘制和着色器交给 player.exe（真正的 D3D9，在 wine 里跑）。
"""
import json, os, re, struct, subprocess, sys, hashlib
from io import BytesIO
from PIL import Image, ImageDraw, ImageFont

directory = os.path.abspath(sys.argv[1])
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(os.path.dirname(here))
mounts = dict(m.split("=", 1) for m in os.environ.get("SIM_MOUNTS", "").split(";") if m)		# container path → host path


def local(path):
    for inside, outside in mounts.items():
        if path.startswith(inside):
            return outside + path[len(inside):]
    return path if os.path.isabs(path) else os.path.join(root, path)


out = []
assets, shaders, settings = {}, {}, {}
for line in open(directory + "/assets.json", encoding="utf-8", errors="surrogateescape"):
    a = json.loads(line)
    if "shader" in a:
        shaders[a["shader"]] = a
    elif "id" in a:
        assets[a["id"]] = a
    else:
        settings = a
W, H = settings["width"], settings["height"]


def write_texture(name, image, premultiplied=False):
    image = image.convert("RGBA")
    r, g, b, a = image.split()
    with open(f"{directory}/{name}", "wb") as f:
        f.write(struct.pack("<ii", *image.size) + Image.merge("RGBA", (b, g, r, a)).tobytes())


for ident, a in assets.items():
    path = f"{directory}/tex{ident}.bin"
    size = (max(1, int(a["w"])), max(1, int(a["h"])))
    if a["format"] == "blank" or not os.path.exists(path):
        image = Image.new("RGBA", size)
    elif a["format"] == "svg":
        # use $SVG2RAW (built with the MTA client's lunasvg) when present so it draws like the game; only fall back to ImageMagick, which does not support strokes or gradients
        image = None
        if os.environ.get("SVG2RAW"):
            raw = path + ".raw"
            if subprocess.run([os.environ["SVG2RAW"], path, str(size[0]), str(size[1]), raw]).returncode == 0:
                image = Image.frombytes("RGBA", size, open(raw, "rb").read())
        else:
            png = subprocess.run(["convert", "-background", "none", "-density", "384", "svg:" + path, "-resize", f"{size[0]}x{size[1]}!", "png32:-"], capture_output=True)
            image = Image.open(BytesIO(png.stdout)) if png.stdout else None
        if not image:
            print("SVG 画不出来", ident)
            image = Image.new("RGBA", size)
    elif a["format"] == "plain":
        raw = open(path, "rb").read()
        image = Image.frombytes("RGBA", size, raw[:-4], "raw", "BGRA")
    else:
        image = Image.open(path)
    write_texture(f"t{ident}.raw", image)
    out.append(f"tex {ident} t{ident}.raw")

for ident, a in shaders.items():
    source = open(f"{directory}/fx{ident}.fx", encoding="utf-8", errors="replace").read()
    base = local(a["directory"])

    def include(m):
        p = os.path.join(base, m.group(1))
        return open(p, encoding="utf-8", errors="replace").read() if os.path.exists(p) else f"// 没有 {m.group(1)}"
    for _ in range(4):
        source = re.sub(r'#include\s+"([^"]+)"', include, source)
    macros = a.get("macros") or {}
    if isinstance(macros, dict):
        source = "".join(f"#define {k} {v}\n" for k, v in macros.items()) + source
    open(f"{directory}/fx{ident}.fx", "w", encoding="utf-8").write(source)
    out.append(f"fx {ident} fx{ident}.fx")

# text ---------------------------------------------------------------------
fonts, texts, next_id = {}, {}, 1000000
fallback = [local(settings["fonts"] + f) for f in settings["fallbacks"]]
cmaps = {}


def font_at(path, size):
    key = (path, size)
    if key not in fonts:
        fonts[key] = ImageFont.truetype(path, size, layout_engine=ImageFont.Layout.RAQM)
    return fonts[key]


def has(path, ch):
    if path not in cmaps:
        from fontTools.ttLib import TTFont
        cmaps[path] = set(TTFont(path, fontNumber=0, lazy=True).getBestCmap())
    return ord(ch) in cmaps[path]


def draw_text(text, path, height, coded):
    """一行文字画成白色（或带颜色码的）位图，高度就是行高"""
    height = max(2, int(round(height)))
    size = max(4, int(round(height / 1.17)))
    main = local(path)
    ascent = int(round(height * 0.8))
    parts, color = [], (255, 255, 255)
    for piece in (re.split(r"(#[0-9a-fA-F]{6})", text) if coded else [text]):
        if coded and re.fullmatch(r"#[0-9a-fA-F]{6}", piece):
            color = tuple(int(piece[i:i + 2], 16) for i in (1, 3, 5))
            continue
        run, used = "", None
        for ch in piece:
            path_ = next((p for p in [main] + fallback if has(p, ch)), main) if not (used and ch in " \u200d\u200c") else used
            if used is not None and path_ != used:
                parts.append((run, used, color))
                run = ""
            run, used = run + ch, path_
        if run:
            parts.append((run, used, color))
    width = sum(font_at(p, size).getlength(t) for t, p, _ in parts)
    image = Image.new("RGBA", (max(1, int(width) + 4), height + 4), (255, 255, 255, 0))
    x = 0
    for t, p, c in parts:
        f = font_at(p, size)
        mask = Image.new("L", image.size, 0)
        ImageDraw.Draw(mask).text((x, ascent), t, font=f, fill=255, anchor="ls")
        image.paste(Image.new("RGBA", image.size, c + (255,)), (0, 0), mask) if len(parts) == 1 else image.alpha_composite(Image.merge("RGBA", (*Image.new("RGB", image.size, c).split(), mask)))
        if len(parts) == 1:
            image = Image.merge("RGBA", (*Image.new("RGB", image.size, c).split(), mask))
        x += f.getlength(t)
    return image, max(width, 1)


def material(m):
    """返回（纹理，着色器），并写出着色器参数"""
    if "shader" in m:
        for k, v in (m.get("values") or {}).items() if isinstance(m.get("values"), dict) else []:
            if isinstance(v, dict) and "texture" in v:
                out.append(f'set {m["shader"]} {k} t {int(v["texture"])}')
            elif isinstance(v, bool):
                out.append(f'set {m["shader"]} {k} f {int(v)}')
            elif isinstance(v, (int, float)):
                out.append(f'set {m["shader"]} {k} f {v}')
            elif isinstance(v, list):
                out.append(f'set {m["shader"]} {k} f ' + " ".join(str(float(x)) for x in v))
        return 0, m["shader"]
    return m["texture"], 0


EDGE = {"wrap": 1, "mirror": 2, "clamp": 3, "border": 4, "mirror-once": 5}
background = os.environ.get("SIM_BACKGROUND", "FF405060")
state = {"target": 0, "blend": "blend", "edge": 3}
out += [f"rt 0 {W} {H}", "target 0"]
shots = []


def use(o, edge=3):
    if o["target"] != state["target"]:
        out.append(f'target {o["target"]}')
        state["target"] = o["target"]
    if o["blend"] != state["blend"]:
        out.append(f'blend {o["blend"]}')
        state["blend"] = o["blend"]
    if edge != state["edge"]:
        out.append(f"edge {edge}")
        state["edge"] = edge


def quad(t, s, color, x, y, w, h, u=0, v=0, uw=1, vh=1, rot=0, cx=0, cy=0):
    out.append(f"quad {t} {s} {int(color) & 0xFFFFFFFF:08x} {x} {y} {w} {h} {u} {v} {uw} {vh} {rot} {cx} {cy}")


created = set()
ops = [json.loads(l) for l in open(directory + "/ops.json", encoding="utf-8", errors="replace")]
frame_ops, pending = [], None


def play(batch):
    for post in (False, True):		# postGUI drawings go on top
        for o in batch:
            if o["target"] == 0 and bool(o.get("post")) != post or o["target"] != 0 and post:
                continue
            one(o)


def one(o):
    global next_id
    kind = o["kind"]
    if kind == "create":
        created.add(o["id"])
        out.append(f'rt {o["id"]} {o["w"]} {o["h"]}')
        state["target"] = None
    elif kind == "copy" and o["id"] in created:       # unused screenshot textures are dropped in export.lua
        out.append(f'copy {o["id"]}')
    elif kind == "clear":
        use(o)
        out.append("clear")
    elif kind == "rect":
        use(o)
        quad(0, 0, o["color"], o["x"], o["y"], o["w"], o["h"])
    elif kind == "image":
        a = assets.get(o["material"].get("texture"))
        use(o, EDGE.get((a or {}).get("edge"), 1))
        t, s = material(o["material"])
        quad(t, s, o["color"], o["x"], o["y"], o["w"], o["h"], o["u"], o["v"], o["uw"], o["vh"], o["rot"], o["cx"], o["cy"])
    elif kind == "line":
        use(o)
        x1, y1, x2, y2, half = o["x"], o["y"], o["w"], o["h"], o["width"] / 2
        length = ((x2 - x1) ** 2 + (y2 - y1) ** 2) ** 0.5 or 1
        nx, ny = -(y2 - y1) / length * half, (x2 - x1) / length * half
        c = f'{int(o["color"]) & 0xFFFFFFFF:08x}'
        out.append(f"prim 5 0 0 4 {x1 + nx} {y1 + ny} {c} 0 0 {x2 + nx} {y2 + ny} {c} 0 0 {x1 - nx} {y1 - ny} {c} 0 0 {x2 - nx} {y2 - ny} {c} 0 0")
    elif kind == "circle":
        use(o)
        import math
        c, m = f'{int(o["color"]) & 0xFFFFFFFF:08x}', f'{int(o["center"]) & 0xFFFFFFFF:08x}'
        n = int(o["segments"])
        pts = [f'{o["x"]} {o["y"]} {m} 0 0']
        for i in range(n + 1):
            r = math.radians(o["from"] + (o["to"] - o["from"]) * i / n)
            pts.append(f'{o["x"] + math.cos(r) * o["r"] * o["ratio"]} {o["y"] + math.sin(r) * o["r"]} {c} 0 0')
        out.append(f"prim 6 0 0 {len(pts)} " + " ".join(pts))
    elif kind == "primitive":
        use(o, 1)
        t, s = material(o["material"]) if o.get("material") else (0, 0)
        types = {"pointlist": 1, "linelist": 2, "linestrip": 3, "trianglelist": 4, "trianglestrip": 5, "trianglefan": 6}
        pts = []
        for v in o["vertices"]:
            v = list(v) + [0xFFFFFFFF, 0, 0][len(v) - 2:]
            pts.append(f"{v[0]} {v[1]} {int(v[2]) & 0xFFFFFFFF:08x} {v[3]} {v[4]}")
        out.append(f'prim {types[o["type"]]} {t} {s} {len(pts)} ' + " ".join(pts))
    elif kind == "text":
        use(o)
        height = o["height"] * o["scaleY"]
        for r in o["runs"] or []:
            key = (r["text"], o["fontPath"], round(height), bool(o.get("coded")))
            if key not in texts:
                image, natural = draw_text(*key)
                next_id += 1
                name = f"x{next_id}.raw"
                write_texture(name, image)
                out.append(f"tex {next_id} {name}")
                texts[key] = (next_id, image.size, natural)
            t, (iw, ih), natural = texts[key]
            sx = r["w"] / natural if r["w"] > 0 else 1		# width uses what the simulator measured
            x, y, w, h, u, v, uw, vh = r["x"], r["y"], iw * sx, ih, 0, 0, 1, 1
            if o.get("clip"):
                l, tp, rt, bt = o["clip"]
                x2, y2 = min(x + w, rt), min(y + h, bt)
                nx, ny = max(x, l), max(y, tp)
                if x2 <= nx or y2 <= ny:
                    continue
                u, v, uw, vh = (nx - x) / w, (ny - y) / h, (x2 - nx) / w, (y2 - ny) / h
                x, y, w, h = nx, ny, x2 - nx, y2 - ny
            color = int(o["color"]) & 0xFFFFFFFF
            if o.get("coded") and "#" in r["text"] and re.search(r"#[0-9a-fA-F]{6}", r["text"]):
                color = color & 0xFF000000 | 0xFFFFFF
            cx, cy = (o["cx"] - x - w / 2, o["cy"] - y - h / 2) if o["cx"] or o["cy"] else (0, 0)
            quad(t, 0, color, x, y, w, h, u, v, uw, vh, o["rot"], cx, cy)


batch, shot = [], None
for o in ops + [{"kind": "frame", "id": -1}]:
    if o["kind"] == "frame":
        play(batch)
        if shot:
            out.append(f"save 0 {shot}.out")
            shots.append(shot)
        batch, shot = [], o.get("shot")
        if shot:
            out.append("target 0")
            out.append(f"fill {background}")
            state["target"] = 0
    else:
        batch.append(o)
open(directory + "/run.txt", "w").write("\n".join(out) + "\n")

image = os.environ.get("SIM_IMAGE", "zz-fxr")
player = here + "/player.exe"
if not os.path.exists(player) or os.path.getmtime(player) < os.path.getmtime(here + "/player.cpp"):
    subprocess.run(["docker", "run", "--rm", "--network", "none", "-u", f"{os.getuid()}", "-v", here + ":/s", "--entrypoint", "sh", image, "-c", "x86_64-w64-mingw32-g++ -static -O1 /s/player.cpp -o /s/player.exe -I/fxc2 -ld3d9 -ld3dx9_43 -ld3dcompiler_47 -lgdi32 -luser32"], check=True)
if os.environ.get("SIM_PREPARE_ONLY") == "1":
    sys.exit(0)
result = subprocess.run(["docker", "run", "--rm", "--network", "none", "-v", directory + ":/w", "-v", here + ":/s:ro", "-w", "/w", "-e", "LIBGL_ALWAYS_SOFTWARE=1", "-e", "WINEDEBUG=-all", image, "bash", "-c", "cp /s/player.exe /fxc2/player.exe; xvfb-run -a wine /fxc2/player.exe run.txt 2>&1 | tr -d '\\r'; chown -R %d /w" % os.getuid()], capture_output=True, text=True, errors="replace")
print(result.stdout[-3000:], result.stderr[-500:])
for name in shots:
    raw = open(f"{directory}/{name}.out", "rb").read()
    size = struct.unpack("<ii", raw[:8])
    Image.frombytes("RGBA", size, raw[8:], "raw", "BGRA").convert("RGB").save(f"{directory}/{name}.png")
for f in os.listdir(directory):
    if f.endswith((".raw", ".out")):
        os.remove(f"{directory}/{f}")
print("画好", len(shots), "张：", " ".join(f"{directory}/{n}.png" for n in shots[:6]))
