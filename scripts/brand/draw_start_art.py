#!/usr/bin/env python3
"""Draws the a.k mark for the start of the app: launcher icons, launch screens,
web first paint and the Flutter boot loader. Every size is drawn from the cells
in ak_mark.json; nothing is scaled up from a picture.

    python -I scripts/brand/draw_start_art.py           writes the files
    python -I scripts/brand/draw_start_art.py --check   fails if a committed file differs

It also writes start_art.lock.json (a hash per file), which
scripts/ci/start_art.test.mjs checks without Python. Needs Pillow.
"""
import hashlib
import io
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
LOCK = HERE / "start_art.lock.json"
SOURCE = json.loads((HERE / "ak_mark.json").read_text(encoding="utf-8"))

# The family grounds and member squares, light and dark.
LIGHT = {"ground": "#f4f5f2", "ink": "#11181b", "art": "#ed1c24", "kubus": "#12897b"}
DARK = {"ground": "#11181b", "ink": "#eaece7", "art": "#ff6b6b", "kubus": "#4ecdc4"}
ROLES = ("ink", "art", "kubus")

ICON_SHARE = 0.64        # larger side of the mark on a full icon tile
ADAPTIVE_RADIUS = 31.0   # furthest corner, in the 108 dp layer (safe circle: 33)
TAB_SHARE = 0.84         # the browser tab icon: larger, or nothing reads at 16 px
TAB_SIZES = (16, 32, 48)
LAUNCH_HEIGHT = 96.0     # height of the mark on every launch screen (dp, pt, px)
LAUNCH_CANVAS = 125      # square picture that carries it
ANDROID_SPLASH = 288     # Android 12 splash icon canvas (dp)

RES = "android/app/src/main/res"
XCASSETS = "ios/Runner/Assets.xcassets"
ANDROID_DENSITIES = {"mdpi": 1.0, "hdpi": 1.5, "xhdpi": 2.0, "xxhdpi": 3.0, "xxxhdpi": 4.0}


def corner(c, r):
    u = SOURCE["unit"]
    return (c * u["w"], c * u["shear"] + r * u["h"])


def _points():
    return [corner(c + dc, r + dr) for c, r, _ in SOURCE["cells"]
            for dc in (0, 1) for dr in (0, 1)]


MIN_X = min(x for x, _ in _points())
MIN_Y = min(y for _, y in _points())
WIDTH = max(x for x, _ in _points()) - MIN_X
HEIGHT = max(y for _, y in _points()) - MIN_Y
RADIUS = max(math.hypot(x - MIN_X - WIDTH / 2, y - MIN_Y - HEIGHT / 2)
             for x, y in _points())


def outlines(role):
    """The outline of all cells of one colour, as closed loops of (column, row).
    Shared edges cancel, so neighbouring squares leave no seam in a vector."""
    edges = set()
    for c, r, cell_role in SOURCE["cells"]:
        if cell_role != role:
            continue
        ring = [(c, r), (c + 1, r), (c + 1, r + 1), (c, r + 1)]
        for a, b in zip(ring, ring[1:] + ring[:1]):
            if (b, a) in edges:
                edges.remove((b, a))
            else:
                edges.add((a, b))
    loops = []
    while edges:
        start, point = min(edges)
        edges.remove((start, point))
        loop = [start]
        while point != start:
            loop.append(point)
            step = min(e for e in edges if e[0] == point)
            edges.remove(step)
            point = step[1]
        loops.append(loop)
    return loops


def placed(loop, scale, cx, cy):
    """A loop in output units, the mark's box centred on (cx, cy)."""
    out = []
    for c, r in loop:
        x, y = corner(c, r)
        out.append((cx + (x - MIN_X - WIDTH / 2) * scale,
                    cy + (y - MIN_Y - HEIGHT / 2) * scale))
    return out


def raster(size, scale, colours, ground=None):
    """A square picture of the mark, drawn large and reduced. Opaque with a
    ground, otherwise transparent."""
    ss = 8 if size <= 512 else 4
    big = size * ss
    canvas = Image.new("RGBA", (big, big), ground or (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)
    for c, r, role in SOURCE["cells"]:
        ring = [(c, r), (c + 1, r), (c + 1, r + 1), (c, r + 1)]
        draw.polygon(placed(ring, scale * ss, big / 2, big / 2), fill=colours[role])
    small = canvas.convert("RGBa").reduce(ss).convert("RGBA")
    return small.convert("RGB") if ground else small


def icon(size):
    return raster(size, size * ICON_SHARE / max(WIDTH, HEIGHT), LIGHT, LIGHT["ground"])


def launch(factor, colours):
    size = round(LAUNCH_CANVAS * factor)
    return raster(size, LAUNCH_HEIGHT * factor / HEIGHT, colours)


def num(value):
    text = f"{value:.3f}".rstrip("0").rstrip(".")
    return "0" if text in ("", "-0") else text


def path_data(role, scale, centre):
    parts = []
    for loop in outlines(role):
        points = placed(loop, scale, centre, centre)
        parts.append("M" + "L".join(f"{num(x)},{num(y)}" for x, y in points) + "Z")
    return "".join(parts)


XML_HEAD = ('<?xml version="1.0" encoding="utf-8"?>\n'
            '<!-- Drawn by scripts/brand/draw_start_art.py; change it there. -->\n')


def vector(viewport, scale, fills):
    paths = "".join(
        f'    <path\n        android:fillColor="{fills[role]}"\n'
        f'        android:pathData="{path_data(role, scale, viewport / 2)}" />\n'
        for role in ROLES)
    return (XML_HEAD +
            '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
            f'    android:width="{viewport}dp"\n    android:height="{viewport}dp"\n'
            f'    android:viewportWidth="{viewport}"\n    android:viewportHeight="{viewport}">\n'
            f'{paths}</vector>\n')


def colours_xml(colours, extra=""):
    return (XML_HEAD + "<resources>\n"
            f'    <color name="kubus_ground">{colours["ground"]}</color>\n'
            f'    <color name="kubus_mark_ink">{colours["ink"]}</color>\n'
            f'    <color name="kubus_mark_art">{colours["art"]}</color>\n'
            f'    <color name="kubus_mark_kubus">{colours["kubus"]}</color>\n'
            f"{extra}</resources>\n")


ADAPTIVE = (XML_HEAD +
            '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <background android:drawable="@color/ic_launcher_ground" />\n'
            '    <foreground android:drawable="@drawable/ic_launcher_foreground" />\n'
            '    <monochrome android:drawable="@drawable/ic_launcher_monochrome" />\n'
            '</adaptive-icon>\n')


# The app's own names of the three colours; the script stops if they part ways.
DART_TOKENS = {"ink": "foreground", "art": "artMember", "kubus": "kubusMember"}


def dart_token(role, theme, value):
    name = DART_TOKENS[role] + theme.title()
    tokens = (ROOT / "lib/utils/design_tokens.dart").read_text(encoding="utf-8")
    if f"static const Color {name} = Color(0xFF{value[1:].upper()});" not in tokens:
        raise SystemExit(f"KubusProductPalette.{name} is no longer {value}")
    return f"KubusProductPalette.{name}"


def dart_source():
    def offsets(loop):
        points = placed(loop, 1.0, WIDTH / 2, HEIGHT / 2)
        return "".join(f"    Offset({num(x)}, {num(y)}),\n" for x, y in points)

    body = ""
    for role in ROLES:
        loops = "".join(f"  <Offset>[\n{offsets(loop)}  ],\n" for loop in outlines(role))
        body += f"\n/// The {role} squares of the a.k mark.\nconst kubusMark{role.title()} = <List<Offset>>[\n{loops}];\n"
    return ("// Drawn by scripts/brand/draw_start_art.py; change it there.\n"
            "import 'dart:ui';\n\n"
            "import '../utils/design_tokens.dart';\n\n"
            + "".join(
                f"/// The member squares on a {name} ground.\n"
                f"const kubusMarkColours{name.title()} = <Color>[\n"
                + "".join(f"  {dart_token(role, name, colours[role])},\n" for role in ROLES)
                + "];\n\n"
                for name, colours in (("light", LIGHT), ("dark", DARK)))
            + "/// The box the outlines below stand in.\n"
            f"const kubusMarkSize = Size({num(WIDTH)}, {num(HEIGHT)});\n{body}")


def ios_image_contents(name):
    images = []
    for scale in (1, 2, 3):
        suffix = "" if scale == 1 else f"@{scale}x"
        images.append({"filename": f"{name}{suffix}.png", "idiom": "universal", "scale": f"{scale}x"})
        images.append({"appearances": [{"appearance": "luminosity", "value": "dark"}],
                       "filename": f"{name}Dark{suffix}.png", "idiom": "universal", "scale": f"{scale}x"})
    return json.dumps({"images": images, "info": {"author": "xcode", "version": 1}}, indent=2) + "\n"


def ios_colour_contents():
    def colour(value, appearance=None):
        entry = {"color": {"color-space": "srgb", "components": {
            "alpha": "1.000",
            "red": "0x" + value[1:3].upper(),
            "green": "0x" + value[3:5].upper(),
            "blue": "0x" + value[5:7].upper()}}, "idiom": "universal"}
        if appearance:
            entry = {"appearances": [{"appearance": "luminosity", "value": appearance}], **entry}
        return entry

    return json.dumps({"colors": [colour(LIGHT["ground"]), colour(DARK["ground"], "dark")],
                       "info": {"author": "xcode", "version": 1}}, indent=2) + "\n"


def files():
    """Every file this script owns: path from the repository root -> content."""
    out = {}

    # Android: launcher icon (flat tile before 8, adaptive from 8, themed from 13).
    for density, factor in ANDROID_DENSITIES.items():
        out[f"{RES}/mipmap-{density}/ic_launcher.png"] = icon(round(48 * factor))
        out[f"{RES}/drawable-{density}/splash.png"] = launch(factor, LIGHT)
        out[f"{RES}/drawable-night-{density}/splash.png"] = launch(factor, DARK)
    adaptive = ADAPTIVE_RADIUS / RADIUS
    out[f"{RES}/mipmap-anydpi-v26/ic_launcher.xml"] = ADAPTIVE
    out[f"{RES}/drawable/ic_launcher_foreground.xml"] = vector(108, adaptive, LIGHT)
    out[f"{RES}/drawable/ic_launcher_monochrome.xml"] = vector(108, adaptive, dict.fromkeys(ROLES, "#ffffff"))
    out[f"{RES}/drawable/ic_splash_mark.xml"] = vector(
        ANDROID_SPLASH, LAUNCH_HEIGHT / HEIGHT,
        {role: f"@color/kubus_mark_{role}" for role in ROLES})
    out[f"{RES}/values/colors.xml"] = colours_xml(
        LIGHT, "    <!-- The icon is the same in light and dark. -->\n"
               f'    <color name="ic_launcher_ground">{LIGHT["ground"]}</color>\n')
    out[f"{RES}/values-night/colors.xml"] = colours_xml(DARK)

    # iOS: opaque icon set, launch picture and launch ground.
    catalog = json.loads((ROOT / XCASSETS / "AppIcon.appiconset/Contents.json").read_text(encoding="utf-8"))
    for entry in catalog["images"]:
        side = round(float(entry["size"].split("x")[0]) * int(entry["scale"][0]))
        out[f"{XCASSETS}/AppIcon.appiconset/{entry['filename']}"] = icon(side)
    for scale in (1, 2, 3):
        suffix = "" if scale == 1 else f"@{scale}x"
        out[f"{XCASSETS}/LaunchImage.imageset/LaunchImage{suffix}.png"] = launch(scale, LIGHT)
        out[f"{XCASSETS}/LaunchImage.imageset/LaunchImageDark{suffix}.png"] = launch(scale, DARK)
    out[f"{XCASSETS}/LaunchImage.imageset/Contents.json"] = ios_image_contents("LaunchImage")
    out[f"{XCASSETS}/LaunchGround.colorset/Contents.json"] = ios_colour_contents()

    # Browser tab: on the paper tile, so dark ink also reads on a dark tab bar.
    out["web/favicon.ico"] = [
        raster(side, side * TAB_SHARE / max(WIDTH, HEIGHT), LIGHT, LIGHT["ground"])
        for side in TAB_SIZES]

    # Web first paint.
    for scale in (1, 2, 3, 4):
        out[f"web/splash/img/light-{scale}x.png"] = launch(scale, LIGHT)
        out[f"web/splash/img/dark-{scale}x.png"] = launch(scale, DARK)

    # Flutter boot loader.
    out["lib/widgets/kubus_mark_data.dart"] = dart_source()
    return out


def digest(path):
    data = path.read_bytes()
    if path.suffix not in (".png", ".ico"):
        data = data.replace(b"\r\n", b"\n")
    return hashlib.sha256(data).hexdigest()


def same(path, content):
    if not path.is_file():
        return False
    if isinstance(content, str):
        return path.read_text(encoding="utf-8").replace("\r\n", "\n") == content
    if isinstance(content, list):
        for frame in content:
            with Image.open(path) as committed:
                if frame.size not in committed.info.get("sizes", ()):
                    return False
                committed.size = frame.size
                committed.load()
                if ImageChops.difference(committed.convert("RGBA"), frame.convert("RGBA")).getbbox(alpha_only=False):
                    return False
        return True
    # Compared as pixels: another Pillow version may compress differently.
    with Image.open(path) as committed:
        return (committed.mode == content.mode and committed.size == content.size
                and ImageChops.difference(committed.convert("RGBA"), content.convert("RGBA"))
                .getbbox(alpha_only=False) is None)


def main():
    check = "--check" in sys.argv[1:]
    out = files()
    if check:
        wrong = [name for name, content in out.items() if not same(ROOT / name, content)]
        for name in wrong:
            print(f"differs from the drawing: {name}")
        print(f"{len(out) - len(wrong)} of {len(out)} files match")
        return 1 if wrong else 0
    for name, content in out.items():
        path = ROOT / name
        path.parent.mkdir(parents=True, exist_ok=True)
        if same(path, content):
            continue
        if isinstance(content, str):
            path.write_bytes(content.encode("utf-8"))
        elif isinstance(content, list):
            buffer = io.BytesIO()
            frames = [frame.convert("RGBA") for frame in content]
            frames[-1].save(buffer, "ICO", sizes=[f.size for f in frames], append_images=frames[:-1])
            path.write_bytes(buffer.getvalue())
        else:
            buffer = io.BytesIO()
            content.save(buffer, "PNG", optimize=True)
            path.write_bytes(buffer.getvalue())
    lock = {"sources": {name: digest(HERE / name) for name in ("ak_mark.json", "draw_start_art.py")},
            "files": {name: digest(ROOT / name) for name in sorted(out)}}
    LOCK.write_bytes((json.dumps(lock, indent=2) + "\n").encode("utf-8"))
    print(f"wrote {len(out)} files")
    return 0


if __name__ == "__main__":
    sys.exit(main())
