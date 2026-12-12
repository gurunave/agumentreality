"""Generates the 3D models (GLB) used by the 3D AR mode.

    python3 tool/make_models.py

Everything is built from simple shapes so the app ships no third-party
models. Static models fit a box about 1 unit across with their base on the
ground (y = 0); the app scales them to a size in metres. Animated models
are authored in a 1-unit "decoration size" space.
"""
import json
import math
import os
import struct

import numpy as np

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "models3d")


def rgb(hex_color):
    h = hex_color.lstrip("#")
    return [int(h[i : i + 2], 16) / 255 for i in (0, 2, 4)]


class Mesh:
    """Triangles with one colour."""

    def __init__(self, color, metallic=0.0, roughness=0.7, emissive=0.0, alpha=1.0, tex=None):
        self.v = []
        self.f = []
        self.color = rgb(color)
        self.metallic = metallic
        self.roughness = roughness
        self.emissive = emissive
        self.alpha = alpha
        self.tex = tex  # a name in TEXTURES, or None to choose by material

    def add(self, verts, faces):
        base = len(self.v)
        self.v.extend([list(map(float, p)) for p in verts])
        self.f.extend([[a + base, b + base, c + base] for a, b, c in faces])
        return self

    def arrays(self, smooth):
        """Positions, normals, triangle indices and texture coordinates.

        Every triangle gets its own three vertices so that the texture can be
        laid on it from the side it mostly faces (front, side or top), which
        needs no hand-made unwrapping.
        """
        v = np.array(self.v, dtype=np.float32)
        f = np.array(self.f, dtype=np.uint32)
        fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
        area = np.linalg.norm(fn, axis=1)
        keep = area > 1e-10  # drop zero-area triangles (cone tips and the like)
        f, fn = f[keep], fn[keep] / area[keep][:, None]
        if smooth:
            n = np.zeros_like(v)
            for i in range(3):
                np.add.at(n, f[:, i], fn)
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
            flat_n = n[f].reshape(-1, 3)
        else:
            flat_n = np.repeat(fn, 3, axis=0)
        flat_v = v[f].reshape(-1, 3)
        axis = np.repeat(np.argmax(np.abs(fn), axis=1), 3)
        uv = np.where(
            (axis == 0)[:, None], flat_v[:, [2, 1]],
            np.where((axis == 1)[:, None], flat_v[:, [0, 2]], flat_v[:, [0, 1]]))
        uv = uv * np.array([1.0, -1.0])
        return (flat_v.astype(np.float32), flat_n.astype(np.float32),
                np.arange(len(flat_v), dtype=np.uint32).reshape(-1, 3), uv.astype(np.float32))


# ---------------------------------------------------------------- textures
# Small repeating pictures, mostly shades of white, that are multiplied with
# a part's colour. One picture therefore works for parts of any colour.

TEX_SIZE = 128


def _grid():
    c = (np.arange(TEX_SIZE) + 0.5) / TEX_SIZE
    return np.meshgrid(c, c)


def _noise(seed, freqs, stretch=(1, 1)):
    """Smooth noise that repeats seamlessly, in the range 0..1."""
    rng = np.random.default_rng(seed)
    u, v = _grid()
    out = np.zeros_like(u)
    for fq in freqs:
        for _ in range(4):
            fx = int(rng.integers(-fq, fq + 1)) * stretch[0]
            fy = int(rng.integers(-fq, fq + 1)) * stretch[1]
            if fx == 0 and fy == 0:
                fx = fq
            out += np.cos(2 * np.pi * (fx * u + fy * v) + rng.uniform(0, 6.28)) / fq ** 0.5
    out -= out.min()
    return out / out.max()


def _speckle(seed, share):
    return np.random.default_rng(seed).random((TEX_SIZE, TEX_SIZE)) < share


def _make_textures():
    u, v = _grid()
    t = {}
    t["grain"] = 0.9 + 0.1 * _noise(1, [6, 14])
    glitter = 0.8 + 0.08 * _noise(2, [10])
    glitter[_speckle(3, 0.07)] = 1.0
    glitter[_speckle(4, 0.05)] = 0.66
    t["glitter"] = glitter
    t["fluff"] = 0.84 + 0.16 * _noise(5, [5, 11]) ** 0.8
    stitch = np.abs(((u * 8) % 1.0) - 0.5) * 2
    rows = (v * 8 + 0.5 * stitch) % 1.0
    t["knit"] = 0.72 + 0.2 * np.sin(np.pi * rows) ** 0.6 + 0.08 * (1 - stitch) ** 2
    t["pine"] = 0.62 + 0.38 * (0.6 * _noise(6, [3, 6], stretch=(6, 1)) + 0.4 * _noise(7, [4], stretch=(1, 7)))
    t["wood"] = 0.78 + 0.22 * (0.5 + 0.5 * np.sin(2 * np.pi * (u * 5 + 1.2 * _noise(8, [2], stretch=(1, 1)))))
    t["stripes"] = np.where(((u + v) * 4) % 1.0 < 0.5, 1.0, 0.7)
    du, dv = ((u * 4) % 1.0) - 0.5, ((v * 4) % 1.0) - 0.5
    t["dots"] = np.where(du * du + dv * dv < 0.07, 1.0, 0.74)
    dough = 0.9 + 0.1 * _noise(9, [8])
    dough[_speckle(10, 0.03)] = 0.68
    t["dough"] = dough
    t["cardboard"] = 0.86 + 0.08 * np.sin(2 * np.pi * v * 16) + 0.06 * _noise(11, [9])
    t["paper"] = 0.95 + 0.05 * _noise(12, [12])
    snow = 0.9 + 0.08 * _noise(13, [7])
    snow[_speckle(14, 0.04)] = 1.0
    t["snow"] = snow
    t["brushed"] = 0.82 + 0.18 * _noise(15, [3], stretch=(1, 12))
    t["strands"] = 0.72 + 0.28 * np.abs(np.sin(np.pi * ((u - v) * 10 + 2 * _noise(16, [2]))))
    t["crumple"] = 0.7 + 0.3 * np.abs(_noise(17, [3, 5]) * 2 - 1)
    return {k: np.clip(val, 0, 1) for k, val in t.items()}


TEXTURES = _make_textures()
# How many times each picture repeats across one unit of model size.
TEX_REPEAT = {"knit": 3.0, "stripes": 2.0, "dots": 2.5, "wood": 1.5, "pine": 2.5, "cardboard": 1.5,
              "strands": 2.0, "crumple": 1.5, "brushed": 2.0}


def texture_for(mesh):
    """The texture a part gets when it does not name one."""
    if mesh.tex is not None:
        return mesh.tex or None
    if mesh.alpha < 1.0 or mesh.emissive >= 0.5:
        return None
    r, g, b = mesh.color
    if mesh.metallic >= 0.85:
        return "brushed"
    if mesh.metallic >= 0.3:
        return "glitter"
    if min(r, g, b) > 0.85:
        return "snow" if mesh.roughness < 1.0 else "fluff"
    if g > r * 1.25 and g > b and mesh.roughness >= 0.6:
        return "pine"
    if r > g > b and g > 0.45 * r and g < 0.75 and r - b > 0.25 and r < 0.9:
        return "wood"
    if mesh.roughness >= 0.8:
        return "knit"
    return "grain"


def lathe(mesh, profile, segments=32, cap_bottom=True, cap_top=True):
    """Spins a list of (radius, y) points around the y axis."""
    verts, faces = [], []
    rings = len(profile)
    for r, y in profile:
        for s in range(segments):
            a = 2 * math.pi * s / segments
            verts.append((r * math.cos(a), y, r * math.sin(a)))
    for i in range(rings - 1):
        for s in range(segments):
            a = i * segments + s
            b = i * segments + (s + 1) % segments
            c = a + segments
            d = b + segments
            faces += [(a, c, b), (b, c, d)]
    if cap_bottom and profile[0][0] > 1e-6:
        centre = len(verts)
        verts.append((0, profile[0][1], 0))
        faces += [(centre, s, (s + 1) % segments) for s in range(segments)]
    if cap_top and profile[-1][0] > 1e-6:
        centre = len(verts)
        verts.append((0, profile[-1][1], 0))
        top = (rings - 1) * segments
        faces += [(centre, top + (s + 1) % segments, top + s) for s in range(segments)]
    return mesh.add(verts, faces)


def sphere(mesh, centre, radius, segments=28, rings=16):
    profile = []
    for i in range(rings + 1):
        t = math.pi * i / rings
        profile.append((max(radius * math.sin(t), 1e-5), centre[1] - radius * math.cos(t)))
    tmp = Mesh("#000000")
    lathe(tmp, profile, segments, cap_bottom=False, cap_top=False)
    verts = [(x + centre[0], y, z + centre[2]) for x, y, z in tmp.v]
    return mesh.add(verts, tmp.f)


def box(mesh, lo, hi):
    x0, y0, z0 = lo
    x1, y1, z1 = hi
    verts = [
        (x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
        (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1),
    ]
    faces = [
        (0, 2, 1), (0, 3, 2), (4, 5, 6), (4, 6, 7), (0, 1, 5), (0, 5, 4),
        (3, 6, 2), (3, 7, 6), (0, 4, 7), (0, 7, 3), (1, 2, 6), (1, 6, 5),
    ]
    return mesh.add(verts, faces)


def tube(mesh, p0, p1, radius, segments=14):
    """A cylinder between two points."""
    p0, p1 = np.array(p0, float), np.array(p1, float)
    axis = p1 - p0
    length = np.linalg.norm(axis)
    axis /= length
    helper = np.array([1.0, 0, 0]) if abs(axis[0]) < 0.9 else np.array([0, 1.0, 0])
    u = np.cross(axis, helper)
    u /= np.linalg.norm(u)
    w = np.cross(axis, u)
    verts, faces = [], []
    for end in (p0, p1):
        for s in range(segments):
            a = 2 * math.pi * s / segments
            verts.append(end + radius * (math.cos(a) * u + math.sin(a) * w))
    for s in range(segments):
        a, b = s, (s + 1) % segments
        faces += [(a, b, a + segments), (b, b + segments, a + segments)]
    verts += [p0, p1]
    c0, c1 = 2 * segments, 2 * segments + 1
    for s in range(segments):
        a, b = s, (s + 1) % segments
        faces += [(c0, b, a), (c1, a + segments, b + segments)]
    return mesh.add(verts, faces)


def star_prism(mesh, outer, inner, depth, centre_y):
    pts = []
    for i in range(10):
        r = outer if i % 2 == 0 else inner
        a = math.pi / 2 + i * math.pi / 5
        pts.append((r * math.cos(a), centre_y + r * math.sin(a)))
    verts = [(x, y, depth / 2) for x, y in pts] + [(x, y, -depth / 2) for x, y in pts]
    verts += [(0, centre_y, depth * 0.9), (0, centre_y, -depth * 0.9)]
    front, back = 20, 21
    faces = []
    for i in range(10):
        j = (i + 1) % 10
        faces += [(front, i, j), (back, j + 10, i + 10), (i, i + 10, j), (j, i + 10, j + 10)]
    return mesh.add(verts, faces)


def ellipsoid(mesh, centre, radii, segments=24, rings=14):
    tmp = Mesh("#000000")
    sphere(tmp, (0, 0, 0), 1.0, segments, rings)
    verts = [(x * radii[0] + centre[0], y * radii[1] + centre[1], z * radii[2] + centre[2])
             for x, y, z in tmp.v]
    return mesh.add(verts, tmp.f)


def torus(mesh, centre, major, minor, axis="z", segments=36, sides=12, arc=2 * math.pi):
    """A ring. `axis` is the direction the hole faces."""
    verts, faces = [], []
    closed = abs(arc - 2 * math.pi) < 1e-6
    steps = segments if closed else segments + 1
    for i in range(steps):
        a = arc * i / segments
        for j in range(sides):
            b = 2 * math.pi * j / sides
            r = major + minor * math.cos(b)
            u, v, w = r * math.cos(a), r * math.sin(a), minor * math.sin(b)
            if axis == "z":
                pt = (u, v, w)
            elif axis == "y":
                pt = (u, w, v)
            else:
                pt = (w, v, u)
            verts.append((pt[0] + centre[0], pt[1] + centre[1], pt[2] + centre[2]))
    flip = axis == "y"
    for i in range(segments):
        i2 = (i + 1) % steps
        for j in range(sides):
            j2 = (j + 1) % sides
            a, b, c, d = i * sides + j, i2 * sides + j, i * sides + j2, i2 * sides + j2
            faces += [(a, c, b), (b, c, d)] if flip else [(a, b, c), (b, d, c)]
    return mesh.add(verts, faces)


def prism(mesh, points, depth, z=0.0):
    """Extrudes a convex or star-shaped outline (x, y points, counter-clockwise)
    around its centroid."""
    n = len(points)
    cx = sum(p[0] for p in points) / n
    cy = sum(p[1] for p in points) / n
    verts = [(x, y, z + depth / 2) for x, y in points] + [(x, y, z - depth / 2) for x, y in points]
    verts += [(cx, cy, z + depth / 2), (cx, cy, z - depth / 2)]
    front, back = 2 * n, 2 * n + 1
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces += [(front, i, j), (back, j + n, i + n), (i, i + n, j), (j, i + n, j + n)]
    return mesh.add(verts, faces)


def cone(mesh, y0, y1, r0, r1=0.0, segments=20):
    return lathe(mesh, [(r0, y0), (max(r1, 1e-5), y1)], segments)


def disc_points(cx, cy, r, n=20):
    return [(cx + r * math.cos(2 * math.pi * i / n), cy + r * math.sin(2 * math.pi * i / n))
            for i in range(n)]


# ---------------------------------------------------------------- models

def m_star():
    return [(star_prism(Mesh("#E9B92F", metallic=0.6, roughness=0.35), 0.5, 0.21, 0.16, 0.5), False)]


def m_bauble():
    ball = sphere(Mesh("#C73A2E", metallic=0.5, roughness=0.25), (0, 0.42, 0), 0.42)
    band = lathe(Mesh("#F3D36B", metallic=0.7, roughness=0.3),
                 [(0.425, 0.38), (0.43, 0.42), (0.425, 0.46)], cap_bottom=False, cap_top=False)
    cap = lathe(Mesh("#C9A227", metallic=0.8, roughness=0.3), [(0.1, 0.82), (0.1, 0.94), (0.05, 0.98)])
    return [(ball, True), (band, True), (cap, True)]


def m_gift():
    body = box(Mesh("#1E7A46", tex="dots"), (-0.4, 0, -0.4), (0.4, 0.62, 0.4))
    lid = box(Mesh("#27965A", tex="stripes"), (-0.44, 0.62, -0.44), (0.44, 0.76, 0.44))
    ribbon = Mesh("#E9B92F", metallic=0.4, roughness=0.4)
    box(ribbon, (-0.07, -0.002, -0.445), (0.07, 0.765, 0.445))
    box(ribbon, (-0.445, -0.002, -0.07), (0.445, 0.765, 0.07))
    sphere(ribbon, (-0.1, 0.84, 0), 0.1, 12, 8)
    sphere(ribbon, (0.1, 0.84, 0), 0.1, 12, 8)
    return [(body, False), (lid, False), (ribbon, False)]


def m_bell():
    body = lathe(Mesh("#E2B93B", metallic=0.8, roughness=0.3),
                 [(0.44, 0.12), (0.4, 0.16), (0.3, 0.3), (0.26, 0.5), (0.22, 0.68), (0.12, 0.8), (0.03, 0.84)],
                 24)
    clapper = sphere(Mesh("#B98E1F", metallic=0.8, roughness=0.3), (0, 0.1, 0), 0.1, 12, 8)
    loop = sphere(Mesh("#B98E1F", metallic=0.8, roughness=0.3), (0, 0.9, 0), 0.08, 12, 8)
    return [(body, True), (clapper, True), (loop, True)]


def m_snowman():
    white = Mesh("#FFFFFF", roughness=0.9)
    sphere(white, (0, 0.24, 0), 0.24)
    sphere(white, (0, 0.56, 0), 0.18)
    sphere(white, (0, 0.8, 0), 0.13)
    black = Mesh("#2A2A2A")
    lathe(black, [(0.17, 0.89), (0.17, 0.915), (0.1, 0.915), (0.1, 1.06), (0.09, 1.07)], 24)
    for x in (-0.05, 0.05):
        sphere(black, (x, 0.83, 0.115), 0.02, 10, 8)
    for k in range(5):
        a = math.radians(-50 + k * 25)
        sphere(black, (0.07 * math.sin(a), 0.775 - 0.03 * math.cos(a), 0.12), 0.011, 8, 6)
    for y, z in ((0.63, 0.165), (0.56, 0.18), (0.49, 0.165), (0.3, 0.235), (0.2, 0.238)):
        sphere(black, (0, y, z), 0.022, 10, 8)
    band = lathe(Mesh(RED, roughness=0.9), [(0.102, 0.92), (0.104, 0.94), (0.102, 0.96)], 24,
                 cap_bottom=False, cap_top=False)
    nose = Mesh("#E8892B")
    cone_tmp = Mesh("#000000")
    lathe(cone_tmp, [(0.03, 0.0), (0.001, 0.16)], 12)
    nose.add([(x, 0.8 - z * 0.0, 0.12 + y) for x, y, z in cone_tmp.v], cone_tmp.f)
    scarf = Mesh(RED, roughness=0.9)
    torus(scarf, (0, 0.69, 0), 0.115, 0.035, axis="y", segments=24, sides=10)
    box(scarf, (0.05, 0.5, 0.12), (0.11, 0.69, 0.15))
    twig = Mesh("#6B4423", roughness=0.9)
    for sx in (-1, 1):
        tube(twig, (sx * 0.16, 0.6, 0), (sx * 0.42, 0.76, 0.02), 0.012, 8)
        tube(twig, (sx * 0.34, 0.71, 0.015), (sx * 0.4, 0.84, 0.0), 0.008, 6)
        tube(twig, (sx * 0.36, 0.725, 0.015), (sx * 0.46, 0.68, 0.05), 0.008, 6)
    return [(white, True), (black, True), (band, True), (nose, True), (scarf, True), (twig, True)]


def m_candy():
    red, white = Mesh("#C73A2E", roughness=0.4), Mesh("#FFFFFF", roughness=0.4)
    path = [(0.0, y, 0) for y in np.linspace(0, 0.68, 8)]
    for i in range(1, 9):
        a = math.pi * i / 8
        path.append((0.16 - 0.16 * math.cos(a), 0.68 + 0.16 * math.sin(a), 0))
    path.append((0.32, 0.55, 0))
    for i in range(len(path) - 1):
        tube(red if i % 2 == 0 else white, path[i], path[i + 1], 0.06, 10)
        sphere(red if i % 2 == 0 else white, path[i + 1], 0.06, 8, 6)
    return [(red, True), (white, True)]


GOLD = dict(metallic=0.7, roughness=0.3)
RED, GREEN, WHITE, BROWN, SKIN = "#C73A2E", "#1E7A46", "#FFFFFF", "#7A4A24", "#F2C29B"


def m_tree():
    green = Mesh(GREEN, roughness=0.8)
    cone(green, 0.18, 0.55, 0.36, 0.12)
    cone(green, 0.4, 0.74, 0.29, 0.08)
    cone(green, 0.6, 0.92, 0.2)
    trunk = lathe(Mesh(BROWN), [(0.07, 0), (0.07, 0.2)], 10)
    star = star_prism(Mesh("#E9B92F", emissive=0.3, **GOLD), 0.09, 0.04, 0.04, 0.95)
    red, gold = Mesh(RED, metallic=0.5, roughness=0.3), Mesh("#F3D36B", **GOLD)
    spots = [(0.3, 0.26, 0.3), (0.26, 0.3, 2.2), (0.3, 0.24, 4.1), (0.22, 0.48, 1.1),
             (0.21, 0.5, 3.3), (0.22, 0.46, 5.2), (0.13, 0.7, 0.2), (0.13, 0.68, 2.6), (0.12, 0.7, 4.6)]
    for i, (r, y, a) in enumerate(spots):
        sphere(red if i % 2 else gold, (r * math.cos(a), y, r * math.sin(a)), 0.035, 8, 6)
    return [(green, False), (trunk, True), (star, False), (red, True), (gold, True)]


def m_santa_hat():
    red = lathe(Mesh(RED, roughness=0.8),
                [(0.36, 0.12), (0.3, 0.3), (0.2, 0.52), (0.1, 0.72), (0.03, 0.86)], 20)
    white = Mesh(WHITE, roughness=1.0)
    torus(white, (0, 0.1, 0), 0.36, 0.1, axis="y")
    sphere(white, (0, 0.9, 0), 0.09, 12, 8)
    return [(red, True), (white, True)]


def m_santa():
    red = Mesh(RED, roughness=0.8)
    lathe(red, [(0.2, 0.06), (0.27, 0.14), (0.28, 0.3), (0.22, 0.46), (0.12, 0.54)], 20)
    lathe(red, [(0.15, 0.72), (0.12, 0.8), (0.07, 0.9), (0.02, 0.97)], 16)
    tube(red, (-0.22, 0.44, 0), (-0.34, 0.24, 0.06), 0.06)
    tube(red, (0.22, 0.44, 0), (0.34, 0.24, 0.06), 0.06)
    skin = sphere(Mesh(SKIN), (0, 0.62, 0), 0.14, 16, 10)
    white = Mesh(WHITE, roughness=1.0)
    ellipsoid(white, (0, 0.53, 0.09), (0.13, 0.12, 0.08))
    torus(white, (0, 0.72, 0), 0.14, 0.035, axis="y", segments=16, sides=8)
    sphere(white, (0, 0.98, 0), 0.045, 8, 6)
    torus(white, (0, 0.1, 0), 0.24, 0.04, axis="y", segments=16, sides=8)
    black = Mesh("#2A2A2A")
    lathe(black, [(0.285, 0.27), (0.29, 0.3), (0.285, 0.33)], 20, cap_bottom=False, cap_top=False)
    ellipsoid(black, (-0.1, 0.04, 0.05), (0.08, 0.04, 0.12))
    ellipsoid(black, (0.1, 0.04, 0.05), (0.08, 0.04, 0.12))
    sphere(black, (-0.05, 0.65, 0.13), 0.018, 6, 4)
    sphere(black, (0.05, 0.65, 0.13), 0.018, 6, 4)
    sphere(black, (-0.35, 0.22, 0.07), 0.05, 8, 6)
    sphere(black, (0.35, 0.22, 0.07), 0.05, 8, 6)
    gold = box(Mesh("#F3D36B", **GOLD), (-0.045, 0.26, 0.26), (0.045, 0.34, 0.3))
    nose = Mesh("#E59A86")
    sphere(nose, (0, 0.61, 0.14), 0.025, 10, 8)
    sphere(nose, (-0.085, 0.612, 0.108), 0.024, 10, 8)
    sphere(nose, (0.085, 0.612, 0.108), 0.024, 10, 8)
    ellipsoid(white, (-0.05, 0.582, 0.135), (0.06, 0.022, 0.03))
    ellipsoid(white, (0.05, 0.582, 0.135), (0.06, 0.022, 0.03))
    ellipsoid(white, (-0.05, 0.672, 0.125), (0.03, 0.01, 0.012))
    ellipsoid(white, (0.05, 0.672, 0.125), (0.03, 0.01, 0.012))
    torus(white, (-0.3, 0.3, 0.04), 0.06, 0.022, axis="x", segments=14, sides=8)
    torus(white, (0.3, 0.3, 0.04), 0.06, 0.022, axis="x", segments=14, sides=8)
    lathe(white, [(0.04, 0.3), (0.05, 0.42), (0.04, 0.54)], 8)
    sack = Mesh("#8A5A2B", roughness=0.95, tex="knit")
    ellipsoid(sack, (0, 0.4, -0.27), (0.17, 0.22, 0.15))
    ellipsoid(sack, (0, 0.63, -0.25), (0.07, 0.05, 0.06))
    return [(red, True), (skin, True), (white, True), (black, True), (gold, False), (nose, True),
            (sack, True)]


def m_reindeer():
    brown = Mesh("#9A6234", roughness=0.8, tex="fluff")
    ellipsoid(brown, (0, 0.45, -0.05), (0.15, 0.15, 0.27))
    for x in (-0.09, 0.09):
        for z in (-0.24, 0.12):
            tube(brown, (x, 0.4, z), (x, 0.04, z), 0.035, 8)
    tube(brown, (0, 0.5, 0.15), (0, 0.72, 0.26), 0.07, 10)
    ellipsoid(brown, (0, 0.76, 0.32), (0.09, 0.09, 0.13))
    ellipsoid(brown, (-0.1, 0.83, 0.25), (0.05, 0.025, 0.03))
    ellipsoid(brown, (0.1, 0.83, 0.25), (0.05, 0.025, 0.03))
    dark = Mesh("#4A2E14")
    for x in (-0.09, 0.09):
        for z in (-0.24, 0.12):
            tube(dark, (x, 0.05, z), (x, 0.0, z), 0.04, 8)
    for sx in (-1, 1):
        tube(dark, (sx * 0.04, 0.83, 0.27), (sx * 0.12, 1.0, 0.22), 0.015, 6)
        tube(dark, (sx * 0.09, 0.93, 0.235), (sx * 0.19, 0.97, 0.25), 0.012, 6)
        tube(dark, (sx * 0.12, 1.0, 0.22), (sx * 0.1, 1.08, 0.18), 0.012, 6)
        sphere(dark, (sx * 0.04, 0.79, 0.41), 0.017, 6, 4)
    cream = ellipsoid(Mesh("#F1E3C8"), (0, 0.5, -0.33), (0.05, 0.05, 0.04))
    nose = sphere(Mesh("#E0261C", roughness=0.3, emissive=0.4), (0, 0.75, 0.45), 0.04, 10, 8)
    cream_m = cream
    ellipsoid(cream_m, (0, 0.42, 0.17), (0.09, 0.1, 0.07))
    for x, z in ((-0.07, -0.12), (0.06, -0.2), (0.09, -0.02), (-0.08, 0.02), (0.0, -0.26)):
        ellipsoid(cream_m, (x, 0.585 - abs(x) * 0.35, z), (0.022, 0.012, 0.022), 10, 6)
    for sx in (-1, 1):
        tube(dark, (sx * 0.12, 1.0, 0.22), (sx * 0.2, 1.06, 0.26), 0.011, 6)
        tube(dark, (sx * 0.07, 0.9, 0.25), (sx * 0.05, 0.96, 0.3), 0.01, 6)
    collar = Mesh(RED, roughness=0.9)
    torus(collar, (0, 0.6, 0.2), 0.075, 0.02, axis="y", segments=16, sides=8)
    ellipsoid(collar, (0, 0.6, -0.05), (0.14, 0.03, 0.15))
    bells = Mesh("#F3D36B", **GOLD)
    for a in (-0.7, 0.0, 0.7):
        sphere(bells, (0.08 * math.sin(a), 0.575, 0.2 + 0.08 * math.cos(a)), 0.022, 10, 8)
    return [(brown, True), (dark, True), (cream, True), (nose, True), (collar, True), (bells, True)]


def m_wreath():
    green = Mesh(GREEN, roughness=0.9)
    torus(green, (0, 0.5, 0), 0.36, 0.11, axis="z", segments=28, sides=10)
    red = Mesh(RED, roughness=0.4)
    for i in range(9):
        a = 2 * math.pi * i / 9 + 0.3
        sphere(red, (0.36 * math.cos(a), 0.5 + 0.36 * math.sin(a), 0.1), 0.035, 8, 6)
    bow = Mesh("#E9B92F", metallic=0.4, roughness=0.4)
    ellipsoid(bow, (-0.1, 0.16, 0.11), (0.1, 0.065, 0.04))
    ellipsoid(bow, (0.1, 0.16, 0.11), (0.1, 0.065, 0.04))
    sphere(bow, (0, 0.16, 0.12), 0.04, 8, 6)
    return [(green, True), (red, True), (bow, True)]


def m_candle():
    wax = lathe(Mesh(RED, roughness=0.5), [(0.13, 0.08), (0.13, 0.68), (0.1, 0.7)], 20)
    holder = lathe(Mesh("#E2B93B", **GOLD), [(0.3, 0.0), (0.32, 0.04), (0.2, 0.08), (0.14, 0.1)], 20)
    wick = tube(Mesh("#2A2A2A"), (0, 0.7, 0), (0, 0.76, 0), 0.01, 6)
    flame = lathe(Mesh("#FFC530", roughness=0.4, emissive=1.0),
                  [(0.005, 0.74), (0.05, 0.8), (0.04, 0.88), (0.005, 0.98)], 12)
    return [(wax, True), (holder, True), (wick, False), (flame, True)]


def m_snowflake():
    ice = Mesh("#CFEAFB", metallic=0.3, roughness=0.3, emissive=0.2)
    c = (0, 0.5, 0)
    for i in range(6):
        a = math.pi / 2 + i * math.pi / 3
        d = (math.cos(a), math.sin(a))
        tip = (0.48 * d[0], 0.5 + 0.48 * d[1], 0)
        tube(ice, c, tip, 0.03, 6)
        for t, l in ((0.26, 0.14), (0.38, 0.09)):
            base = (t * d[0], 0.5 + t * d[1], 0)
            for side in (-1, 1):
                b = a + side * math.pi / 3.2
                tube(ice, base, (base[0] + l * math.cos(b), base[1] + l * math.sin(b), 0), 0.022, 6)
    sphere(ice, c, 0.06, 8, 6)
    return [(ice, False)]


def m_stocking():
    red = Mesh(RED, roughness=0.9)
    tube(red, (0, 0.78, 0), (0, 0.2, 0), 0.15, 14)
    sphere(red, (0, 0.2, 0), 0.15, 12, 8)
    ellipsoid(red, (0.16, 0.13, 0), (0.25, 0.13, 0.15))
    white = Mesh(WHITE, roughness=1.0)
    lathe(white, [(0.19, 0.76), (0.2, 0.82), (0.2, 0.92), (0.19, 0.98)], 16)
    ellipsoid(white, (0.34, 0.11, 0), (0.09, 0.1, 0.13))
    sphere(white, (-0.12, 0.26, 0), 0.07, 8, 6)
    return [(red, True), (white, True)]


def m_lantern():
    frame = Mesh("#2F3B45", metallic=0.6, roughness=0.4)
    box(frame, (-0.2, 0.0, -0.2), (0.2, 0.06, 0.2))
    box(frame, (-0.2, 0.62, -0.2), (0.2, 0.67, 0.2))
    for x in (-0.18, 0.18):
        for z in (-0.18, 0.18):
            tube(frame, (x, 0.06, z), (x, 0.62, z), 0.02, 6)
    lathe(frame, [(0.26, 0.67), (0.08, 0.8), (0.04, 0.82)], 4)
    torus(frame, (0, 0.89, 0), 0.07, 0.015, axis="z", segments=14, sides=6)
    glow = box(Mesh("#FFE39A", roughness=0.3, emissive=0.6), (-0.15, 0.06, -0.15), (0.15, 0.62, 0.15))
    return [(frame, False), (glow, False)]


def m_gingerbread():
    dough = Mesh("#B87333", roughness=0.9, tex="dough")
    d = 0.09
    prism(dough, disc_points(0, 0.8, 0.17), d)
    prism(dough, [(-0.16, 0.25), (0.16, 0.25), (0.17, 0.66), (-0.17, 0.66)], d)
    prism(dough, [(-0.16, 0.5), (-0.14, 0.64), (-0.4, 0.6), (-0.42, 0.46)], d)
    prism(dough, [(0.16, 0.5), (0.42, 0.46), (0.4, 0.6), (0.14, 0.64)], d)
    prism(dough, [(-0.17, 0.3), (-0.02, 0.3), (-0.06, 0.02), (-0.24, 0.02)][::-1], d)
    prism(dough, [(0.02, 0.3), (0.17, 0.3), (0.24, 0.02), (0.06, 0.02)][::-1], d)
    icing = Mesh(WHITE, roughness=0.5)
    for x in (-0.06, 0.06):
        sphere(icing, (x, 0.84, 0.045), 0.025, 6, 4)
    torus(icing, (0, 0.79, 0.045), 0.07, 0.012, axis="z", segments=8, sides=5, arc=math.pi)
    icing.v[-9 * 5:] = [[x, 1.58 - y, z] for x, y, z in icing.v[-9 * 5:]]
    for x, y in ((-0.36, 0.53), (0.36, 0.53), (-0.15, 0.08), (0.15, 0.08)):
        ellipsoid(icing, (x, y, 0.04), (0.05, 0.02, 0.015), 8, 4)
    buttons = Mesh(RED, roughness=0.4)
    for y in (0.56, 0.45, 0.34):
        sphere(buttons, (0, y, 0.05), 0.03, 8, 6)
    return [(dough, False), (icing, True), (buttons, True)]


def m_penguin():
    black = Mesh("#23272E", roughness=0.6)
    ellipsoid(black, (0, 0.34, 0), (0.25, 0.32, 0.22))
    sphere(black, (0, 0.72, 0), 0.17, 16, 10)
    ellipsoid(black, (-0.26, 0.36, 0), (0.05, 0.2, 0.1))
    ellipsoid(black, (0.26, 0.36, 0), (0.05, 0.2, 0.1))
    white = Mesh(WHITE, roughness=0.8)
    ellipsoid(white, (0, 0.32, 0.07), (0.19, 0.26, 0.17))
    ellipsoid(white, (0, 0.71, 0.07), (0.12, 0.11, 0.11))
    orange = Mesh("#F09A28")
    tube(orange, (0, 0.69, 0.16), (0, 0.67, 0.25), 0.03, 8)
    ellipsoid(orange, (-0.1, 0.02, 0.1), (0.09, 0.025, 0.12))
    ellipsoid(orange, (0.1, 0.02, 0.1), (0.09, 0.025, 0.12))
    eyes = Mesh("#101010")
    sphere(eyes, (-0.055, 0.76, 0.15), 0.02, 6, 4)
    sphere(eyes, (0.055, 0.76, 0.15), 0.02, 6, 4)
    hat = Mesh(RED, roughness=0.8)
    lathe(hat, [(0.14, 0.84), (0.09, 0.95), (0.02, 1.02)], 14)
    pom = Mesh(WHITE, roughness=1.0)
    sphere(pom, (0, 1.03, 0), 0.04, 8, 6)
    torus(pom, (0, 0.84, 0), 0.14, 0.03, axis="y", segments=14, sides=6)
    return [(black, True), (white, True), (orange, True), (eyes, True), (hat, True), (pom, True)]


def m_holly():
    leaf = Mesh("#17683A", roughness=0.6)
    for sign in (-1, 1):
        pts = []
        for i in range(12):
            a = 2 * math.pi * i / 12
            r = 1.0 if i % 2 == 0 else 0.72
            x, y = 0.3 * r * math.cos(a), 0.15 * r * math.sin(a)
            ang = sign * 0.5
            pts.append((sign * 0.27 + x * math.cos(ang) - y * math.sin(ang),
                        0.42 + x * math.sin(ang) + y * math.cos(ang)))
        prism(leaf, pts, 0.04)
    leaf2 = Mesh("#1E7A46", roughness=0.6)
    pts = []
    for i in range(12):
        a = 2 * math.pi * i / 12
        r = 1.0 if i % 2 == 0 else 0.72
        pts.append((0.15 * r * math.cos(a), 0.72 + 0.28 * r * math.sin(a)))
    prism(leaf2, pts, 0.04, z=-0.02)
    red = Mesh("#D0271D", roughness=0.25)
    sphere(red, (-0.08, 0.36, 0.07), 0.085, 12, 8)
    sphere(red, (0.08, 0.36, 0.07), 0.085, 12, 8)
    sphere(red, (0, 0.48, 0.09), 0.085, 12, 8)
    return [(leaf, False), (leaf2, False), (red, True)]


def m_snowglobe():
    base = lathe(Mesh("#8A2B22", roughness=0.5), [(0.34, 0.0), (0.34, 0.06), (0.26, 0.2), (0.24, 0.22)], 24)
    band = lathe(Mesh("#F3D36B", **GOLD), [(0.345, 0.06), (0.35, 0.09), (0.33, 0.11)], 24,
                 cap_bottom=False, cap_top=False)
    snow = Mesh(WHITE, roughness=1.0)
    ellipsoid(snow, (0, 0.24, 0), (0.24, 0.06, 0.24))
    sphere(snow, (0.1, 0.33, 0.05), 0.07, 10, 6)
    sphere(snow, (0.1, 0.43, 0.05), 0.05, 10, 6)
    for k in range(14):
        a, r = hash01(k, 1) * 6.28, 0.05 + 0.2 * hash01(k, 2)
        sphere(snow, (r * math.cos(a), 0.45 + 0.3 * hash01(k, 3), r * math.sin(a)), 0.012, 5, 3)
    green = Mesh(GREEN)
    cone(green, 0.28, 0.5, 0.1, 0.03, 10)
    cone(green, 0.42, 0.66, 0.075, 0.0, 10)
    glass = sphere(Mesh("#BFE6FF", roughness=0.05, alpha=0.28), (0, 0.55, 0), 0.36, 24, 14)
    return [(base, True), (band, True), (snow, True), (green, False), (glass, True)]


def m_drum():
    body = lathe(Mesh(RED, roughness=0.5), [(0.36, 0.06), (0.36, 0.5)], 24)
    rims = Mesh("#E9B92F", **GOLD)
    lathe(rims, [(0.38, 0.0), (0.38, 0.07)], 24)
    lathe(rims, [(0.38, 0.49), (0.38, 0.56)], 24, cap_top=False)
    skin = lathe(Mesh("#F6EEDC"), [(0.36, 0.565), (0.01, 0.57)], 24, cap_bottom=False)
    cords = Mesh(WHITE)
    for i in range(12):
        a0, a1 = 2 * math.pi * i / 12, 2 * math.pi * (i + 0.5) / 12
        a2 = 2 * math.pi * (i + 1) / 12
        r = 0.365
        tube(cords, (r * math.cos(a0), 0.07, r * math.sin(a0)), (r * math.cos(a1), 0.49, r * math.sin(a1)), 0.008, 4)
        tube(cords, (r * math.cos(a1), 0.49, r * math.sin(a1)), (r * math.cos(a2), 0.07, r * math.sin(a2)), 0.008, 4)
    sticks = Mesh("#C9954F")
    tube(sticks, (-0.3, 0.6, 0.1), (0.2, 0.68, -0.1), 0.02, 6)
    tube(sticks, (0.3, 0.6, 0.1), (-0.2, 0.7, -0.05), 0.02, 6)
    sphere(sticks, (0.2, 0.68, -0.1), 0.04, 6, 4)
    sphere(sticks, (-0.2, 0.7, -0.05), 0.04, 6, 4)
    return [(body, True), (rims, True), (skin, True), (cords, False), (sticks, True)]


def m_gifts():
    out = []
    specs = [((-0.42, 0, -0.3), (0.12, 0.4, 0.24), "#C73A2E", "#F3D36B"),
             ((0.02, 0, -0.2), (0.46, 0.3, 0.26), "#2D6FA8", WHITE),
             ((-0.2, 0.4, -0.2), (0.16, 0.66, 0.16), "#1E7A46", "#E9B92F")]
    for lo, hi, c, rc in specs:
        if lo[1] > 0:
            lo, hi = (lo[0] + 0.02, 0.4, lo[2] + 0.02), (hi[0] - 0.14, hi[1], hi[2] - 0.1)
        body = box(Mesh(c, tex="stripes" if lo[1] > 0 else ("dots" if c == RED else "stripes")), lo, hi)
        mx, mz = (lo[0] + hi[0]) / 2, (lo[2] + hi[2]) / 2
        e = 0.004
        ribbon = Mesh(rc, metallic=0.3, roughness=0.4)
        box(ribbon, (mx - 0.035, lo[1] - e, lo[2] - e), (mx + 0.035, hi[1] + e, hi[2] + e))
        box(ribbon, (lo[0] - e, lo[1] - e, mz - 0.035), (hi[0] + e, hi[1] + e, mz + 0.035))
        sphere(ribbon, (mx - 0.05, hi[1] + 0.04, mz), 0.05, 8, 6)
        sphere(ribbon, (mx + 0.05, hi[1] + 0.04, mz), 0.05, 8, 6)
        out += [(body, False), (ribbon, False)]
    return out


def m_angel():
    dress = lathe(Mesh(WHITE, roughness=0.7), [(0.3, 0.0), (0.22, 0.2), (0.12, 0.45), (0.08, 0.6)], 20)
    head = sphere(Mesh(SKIN), (0, 0.7, 0), 0.12, 14, 10)
    hair = Mesh("#D9A441")
    ellipsoid(hair, (0, 0.73, -0.03), (0.13, 0.12, 0.12))
    gold = Mesh("#F3D36B", emissive=0.3, **GOLD)
    torus(gold, (0, 0.88, 0), 0.09, 0.015, axis="y", segments=16, sides=6)
    lathe(gold, [(0.305, 0.0), (0.31, 0.03), (0.3, 0.05)], 20, cap_bottom=False, cap_top=False)
    wings = Mesh("#F6F1DF", metallic=0.2, roughness=0.5)
    for sx in (-1, 1):
        pts = [(sx * 0.05, 0.5), (sx * 0.2, 0.3), (sx * 0.42, 0.42), (sx * 0.46, 0.66), (sx * 0.3, 0.74)]
        prism(wings, pts if sx > 0 else pts[::-1], 0.03, z=-0.1)
    arms = Mesh(WHITE, roughness=0.7)
    tube(arms, (-0.1, 0.55, 0.02), (-0.03, 0.42, 0.14), 0.035, 8)
    tube(arms, (0.1, 0.55, 0.02), (0.03, 0.42, 0.14), 0.035, 8)
    return [(dress, True), (head, True), (hair, True), (gold, True), (wings, False), (arms, True)]


def m_sleigh():
    red = Mesh(RED, roughness=0.5, tex="wood")
    box(red, (-0.22, 0.16, -0.38), (0.22, 0.22, 0.36))
    box(red, (-0.22, 0.22, -0.38), (-0.19, 0.42, 0.3))
    box(red, (0.19, 0.22, -0.38), (0.22, 0.42, 0.3))
    box(red, (-0.22, 0.22, -0.38), (0.22, 0.56, -0.34))
    box(red, (-0.22, 0.22, 0.28), (0.22, 0.4, 0.32))
    gold = Mesh("#E9B92F", **GOLD)
    for x in (-0.2, 0.2):
        tube(gold, (x, 0.02, -0.4), (x, 0.02, 0.36), 0.02, 6)
        torus(gold, (x, 0.12, 0.36), 0.1, 0.02, axis="x", segments=10, sides=6, arc=math.pi)
        for z in (-0.25, 0.15):
            tube(gold, (x, 0.02, z), (x, 0.16, z), 0.015, 6)
    seat = box(Mesh("#27965A", tex="knit"), (-0.19, 0.22, -0.34), (0.19, 0.32, -0.1))
    sack = Mesh("#8A5A2B", roughness=0.9, tex="knit")
    ellipsoid(sack, (0, 0.4, 0.1), (0.16, 0.2, 0.16))
    gift = box(Mesh("#2D6FA8"), (-0.08, 0.52, 0.02), (0.06, 0.66, 0.16))
    return [(red, False), (gold, True), (seat, False), (sack, True), (gift, False)]


def m_mitten():
    wool = Mesh("#2D6FA8", roughness=1.0)
    ellipsoid(wool, (0, 0.52, 0), (0.24, 0.32, 0.12))
    ellipsoid(wool, (0.26, 0.44, 0), (0.1, 0.16, 0.09))
    cuff = lathe(Mesh(WHITE, roughness=1.0), [(0.2, 0.02), (0.21, 0.06), (0.21, 0.24), (0.2, 0.28)], 16)
    cuff.v[:] = [[x, y, z * 0.6] for x, y, z in cuff.v]
    flake = Mesh(WHITE)
    for i in range(3):
        a = i * math.pi / 3
        tube(flake, (-0.1 * math.cos(a), 0.56 - 0.1 * math.sin(a), 0.115),
             (0.1 * math.cos(a), 0.56 + 0.1 * math.sin(a), 0.115), 0.012, 4)
    return [(wool, True), (cuff, True), (flake, False)]


def m_ice_skate():
    boot = Mesh(WHITE, roughness=0.6)
    ellipsoid(boot, (0.06, 0.2, 0), (0.28, 0.1, 0.1))
    tube(boot, (-0.1, 0.22, 0), (-0.12, 0.62, 0), 0.1, 12)
    fur = torus(Mesh(RED, roughness=1.0), (-0.12, 0.64, 0), 0.1, 0.04, axis="y", segments=12, sides=6)
    blade = Mesh("#C9D3DB", metallic=0.9, roughness=0.2)
    box(blade, (-0.26, 0.0, -0.012), (0.36, 0.035, 0.012))
    tube(blade, (-0.12, 0.03, 0), (-0.12, 0.12, 0), 0.02, 6)
    tube(blade, (0.2, 0.03, 0), (0.2, 0.12, 0), 0.02, 6)
    return [(boot, True), (fur, True), (blade, False)]


# more raw materials for the build story

def m_cap():
    return [(lathe(Mesh("#2D6FA8", roughness=0.4), [(0.5, 0.0), (0.5, 0.28), (0.46, 0.34)], 18), True)]


def m_tube():
    m = Mesh("#B98B5A", roughness=1.0, tex="cardboard")
    lathe(m, [(0.24, 0.0), (0.24, 1.0)], 14, cap_bottom=False, cap_top=False)
    lathe(m, [(0.2, 1.0), (0.2, 0.0)], 14, cap_bottom=False, cap_top=False)
    lathe(m, [(0.2, 1.0), (0.24, 1.0)], 14, cap_bottom=False, cap_top=False)
    return [(m, True)]


def m_stick():
    m = Mesh("#D9B77E", roughness=0.9)
    box(m, (-0.08, 0.0, -0.012), (0.08, 1.0, 0.012))
    return [(m, False)]


def m_cd():
    m = Mesh("#D6DDE6", metallic=0.9, roughness=0.15)
    lathe(m, [(0.08, 0.0), (0.5, 0.0), (0.5, 0.015), (0.08, 0.015), (0.08, 0.0)], 24,
          cap_bottom=False, cap_top=False)
    return [(m, False)]


def m_jar():
    glass = lathe(Mesh("#BFE6D8", roughness=0.1, alpha=0.5),
                  [(0.3, 0.0), (0.32, 0.05), (0.32, 0.7), (0.24, 0.8), (0.24, 0.88)], 18)
    lid = lathe(Mesh("#C9A227", **GOLD), [(0.26, 0.86), (0.26, 1.0)], 18)
    return [(glass, True), (lid, True)]


def m_cotton():
    m = Mesh(WHITE, roughness=1.0)
    for c, r in (((0, 0.3, 0), 0.3), ((0.28, 0.26, 0.05), 0.22), ((-0.26, 0.28, -0.05), 0.24),
                 ((0.05, 0.5, 0.1), 0.22), ((-0.05, 0.25, 0.25), 0.2)):
        sphere(m, c, r, 10, 6)
    return [(m, True)]


def m_straw():
    red, white = Mesh(RED, roughness=0.5), Mesh(WHITE, roughness=0.5)
    for i in range(8):
        tube(red if i % 2 else white, (0, i * 0.125, 0), (0, (i + 1) * 0.125, 0), 0.04, 8)
    return [(red, True), (white, True)]


def m_yarn():
    ball = sphere(Mesh("#B4456B", roughness=1.0, tex="strands"), (0, 0.4, 0), 0.4, 16, 10)
    strands = Mesh("#D3688C", roughness=1.0)
    torus(strands, (0, 0.4, 0), 0.4, 0.025, axis="y", segments=20, sides=5)
    torus(strands, (0, 0.4, 0), 0.4, 0.025, axis="z", segments=20, sides=5)
    torus(strands, (0, 0.4, 0), 0.4, 0.025, axis="x", segments=20, sides=5)
    return [(ball, True), (strands, True)]


def m_carton():
    m = Mesh("#B9AD9A", roughness=1.0, tex="paper")
    box(m, (-0.5, 0.0, -0.34), (0.5, 0.08, 0.34))
    for ix in range(3):
        for iz in range(2):
            lathe_tmp = Mesh("#000000")
            lathe(lathe_tmp, [(0.15, 0.08), (0.09, 0.3)], 10)
            m.add([(x - 0.32 + ix * 0.32, y, z - 0.17 + iz * 0.34) for x, y, z in lathe_tmp.v], lathe_tmp.f)
    return [(m, False)]


def m_button():
    m = Mesh("#3E8E7E", roughness=0.4)
    lathe(m, [(0.5, 0.0), (0.5, 0.08), (0.4, 0.12), (0.01, 0.1)], 18)
    holes = Mesh("#1F4A41")
    for x, z in ((-0.12, -0.12), (0.12, -0.12), (-0.12, 0.12), (0.12, 0.12)):
        lathe_tmp = Mesh("#000000")
        lathe(lathe_tmp, [(0.06, 0.105), (0.06, 0.125)], 8)
        holes.add([(px + x, py, pz + z) for px, py, pz in lathe_tmp.v], lathe_tmp.f)
    return [(m, True), (holes, False)]


def m_bottle():
    body = lathe(Mesh("#2F8F4E", roughness=0.3),
                 [(0.16, 0), (0.18, 0.03), (0.18, 0.58), (0.12, 0.72), (0.07, 0.78), (0.07, 0.92)], 16)
    label = lathe(Mesh("#BFE3C9"), [(0.183, 0.22), (0.183, 0.46)], 16, cap_bottom=False, cap_top=False)
    cap = lathe(Mesh("#E9E3D2"), [(0.085, 0.9), (0.085, 1.0)], 12)
    return [(body, True), (label, True), (cap, True)]


def m_cup():
    body = lathe(Mesh("#F6F4EE", tex="paper"), [(0.26, 0), (0.38, 0.9)], 20)
    sleeve = lathe(Mesh("#C98B5A"), [(0.305, 0.3), (0.345, 0.6)], 20, cap_bottom=False, cap_top=False)
    rim = lathe(Mesh("#D9D4CA"), [(0.4, 0.9), (0.42, 0.95), (0.4, 1.0)], 20)
    return [(body, True), (sleeve, True), (rim, True)]


def m_paper():
    sheets = Mesh("#F3EFE4", tex="paper")
    ink = Mesh("#4A4A4A")
    for i in range(5):
        y = i * 0.06
        dx = (i % 2) * 0.04
        box(sheets, (-0.45 + dx, y, -0.32), (0.45 + dx, y + 0.05, 0.32))
    box(ink, (-0.33, 0.291, -0.22), (0.37, 0.296, -0.08))
    for z in (0.0, 0.1, 0.2):
        box(ink, (-0.33, 0.291, z), (0.37, 0.294, z + 0.03))
    return [(sheets, False), (ink, False)]


def m_box():
    body = box(Mesh("#C49A6C", tex="cardboard"), (-0.45, 0, -0.35), (0.45, 0.6, 0.35))
    tape = box(Mesh("#E8D8B8"), (-0.06, -0.002, -0.355), (0.06, 0.604, 0.355))
    flap = Mesh("#A97F52", tex="cardboard")
    flap.add([(-0.45, 0.6, -0.35), (0.45, 0.6, -0.35), (0.45, 0.78, -0.6), (-0.45, 0.78, -0.6)],
             [(0, 1, 2), (0, 2, 3), (0, 2, 1), (0, 3, 2)])
    return [(body, False), (tape, False), (flap, False)]


def m_can():
    body = lathe(Mesh("#B8BEC4", metallic=0.9, roughness=0.3),
                 [(0.26, 0), (0.28, 0.04), (0.28, 0.96), (0.26, 1.0)], 18)
    label = lathe(Mesh("#D9534A"), [(0.284, 0.25), (0.284, 0.75)], 18, cap_bottom=False, cap_top=False)
    return [(body, True), (label, True)]


def m_cloth():
    red = Mesh("#C73A2E", roughness=0.95)
    lathe(red, [(0.36, 0.0), (0.4, 0.08), (0.36, 0.16)], 18, cap_bottom=False, cap_top=False)
    box(red, (0.2, 0.0, 0.3), (0.34, 0.14, 0.9))
    fringe = box(Mesh("#F3EFE4"), (0.2, 0.0, 0.9), (0.34, 0.14, 0.96))
    return [(red, True), (fringe, False)]


def m_scrap():
    ball = sphere(Mesh("#3E8E5A", roughness=0.6, tex="crumple"), (0, 0.4, 0), 0.4, 10, 6)
    return [(ball, False)]


def m_flake():
    return [(sphere(Mesh("#FFFFFF", roughness=1.0, emissive=0.6), (0, 0, 0), 0.5, 6, 4), False)]


# ---------------------------------------------------------------- writer

class Glb:
    def __init__(self):
        self.bin = bytearray()
        self.j = {
            "asset": {"version": "2.0", "generator": "decor-lens make_models.py"},
            "scene": 0,
            "scenes": [{"nodes": [0]}],
            "nodes": [{"name": "root", "children": []}],
            "meshes": [], "materials": [], "accessors": [], "bufferViews": [],
            "buffers": [{}],
        }

    def _view(self, data, target=None):
        while len(self.bin) % 4:
            self.bin.append(0)
        view = {"buffer": 0, "byteOffset": len(self.bin), "byteLength": len(data)}
        if target:
            view["target"] = target
        self.bin.extend(data)
        self.j["bufferViews"].append(view)
        return len(self.j["bufferViews"]) - 1

    def accessor(self, array, kind, target=None, minmax=False):
        array = np.ascontiguousarray(array)
        component = {np.dtype("float32"): 5126, np.dtype("uint32"): 5125}[array.dtype]
        acc = {
            "bufferView": self._view(array.tobytes(), target),
            "componentType": component,
            "count": int(array.shape[0]) if kind != "SCALAR" else int(array.size),
            "type": kind,
        }
        if minmax:
            flat = array.reshape(-1, array.shape[-1]) if kind != "SCALAR" else array.reshape(-1, 1)
            acc["min"] = [float(x) for x in flat.min(axis=0)]
            acc["max"] = [float(x) for x in flat.max(axis=0)]
        self.j["accessors"].append(acc)
        return len(self.j["accessors"]) - 1

    def texture(self, name):
        """Index of a texture in this file, embedding its PNG on first use."""
        cache = self.__dict__.setdefault("_textures", {})
        if name not in cache:
            import io
            from PIL import Image
            grey = (TEXTURES[name] * 255).astype(np.uint8)
            data = io.BytesIO()
            Image.fromarray(np.stack([grey] * 3, axis=2), "RGB").save(data, "PNG", optimize=True)
            view = self._view(data.getvalue())
            self.j.setdefault("samplers", [{"magFilter": 9729, "minFilter": 9987,
                                            "wrapS": 10497, "wrapT": 10497}])
            self.j.setdefault("images", []).append({"bufferView": view, "mimeType": "image/png"})
            self.j.setdefault("textures", []).append({"sampler": 0, "source": len(self.j["images"]) - 1})
            cache[name] = len(self.j["textures"]) - 1
        return cache[name]

    def mesh(self, parts):
        primitives = []
        for mesh, smooth in parts:
            v, n, f, uv = mesh.arrays(smooth)
            material = {
                "pbrMetallicRoughness": {
                    "baseColorFactor": mesh.color + [mesh.alpha],
                    "metallicFactor": mesh.metallic,
                    "roughnessFactor": mesh.roughness,
                },
                "doubleSided": True,
            }
            attributes = {
                "POSITION": self.accessor(v, "VEC3", 34962, minmax=True),
                "NORMAL": self.accessor(n, "VEC3", 34962),
            }
            tex = texture_for(mesh)
            if tex:
                material["pbrMetallicRoughness"]["baseColorTexture"] = {"index": self.texture(tex)}
                attributes["TEXCOORD_0"] = self.accessor(uv * TEX_REPEAT.get(tex, 3.0), "VEC2", 34962)
            if mesh.alpha < 1.0:
                material["alphaMode"] = "BLEND"
            if mesh.emissive:
                material["emissiveFactor"] = [c * mesh.emissive for c in mesh.color]
            self.j["materials"].append(material)
            primitives.append({
                "attributes": attributes,
                "indices": self.accessor(f.reshape(-1), "SCALAR", 34963),
                "material": len(self.j["materials"]) - 1,
            })
        self.j["meshes"].append({"primitives": primitives})
        return len(self.j["meshes"]) - 1

    def node(self, mesh=None, translation=None, scale=None, name=None, parent=0):
        node = {}
        if mesh is not None:
            node["mesh"] = mesh
        if translation is not None:
            node["translation"] = [float(x) for x in translation]
        if scale is not None:
            node["scale"] = [float(scale)] * 3
        if name:
            node["name"] = name
        self.j["nodes"].append(node)
        index = len(self.j["nodes"]) - 1
        self.j["nodes"][parent].setdefault("children", []).append(index)
        return index

    def animate(self, name, tracks):
        """tracks: list of (node, path, times, values)."""
        samplers, channels = [], []
        for node, path, times, values in tracks:
            times = np.array(times, dtype=np.float32)
            values = np.array(values, dtype=np.float32)
            samplers.append({
                "input": self.accessor(times, "SCALAR", minmax=True),
                "output": self.accessor(values, "VEC4" if path == "rotation" else "VEC3"),
                "interpolation": "LINEAR",
            })
            channels.append({"sampler": len(samplers) - 1, "target": {"node": node, "path": path}})
        self.j.setdefault("animations", []).append(
            {"name": name, "samplers": samplers, "channels": channels})

    def save(self, name):
        while len(self.bin) % 4:
            self.bin.append(0)
        self.j["buffers"][0]["byteLength"] = len(self.bin)
        text = json.dumps(self.j, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        total = 12 + 8 + len(text) + 8 + len(self.bin)
        path = os.path.join(OUT, name)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, total))
            f.write(struct.pack("<I4s", len(text), b"JSON"))
            f.write(text)
            f.write(struct.pack("<I4s", len(self.bin), b"BIN\0"))
            f.write(self.bin)
        print(f"{name}: {total / 1024:.0f} KB")


def hash01(n, salt):
    x = math.sin(n * 127.1 + salt * 311.7) * 43758.5453
    return x - math.floor(x)


def _quat(axis, angle):
    h = angle / 2
    sn = math.sin(h)
    return np.array([axis[0] * sn, axis[1] * sn, axis[2] * sn, math.cos(h)])


def _qmul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return np.array([
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    ])


def _qrot(q, v):
    qv = np.array([v[0], v[1], v[2], 0.0])
    conj = np.array([-q[0], -q[1], -q[2], q[3]])
    return _qmul(_qmul(q, qv), conj)[:3]


LOOP = 6.0  # seconds; every motion below repeats a whole number of times in it
SAMPLES = 72


def motion_tracks(node, spec):
    """Turns a small description of a motion into looping keyframes.

    spec keys (all optional):
      spin: seconds per turn around the upright axis
      swing: (pivot height, degrees, seconds, axis "z" or "x")
      hop: (height, seconds)   bob: (height, seconds)
      pulse: (amount, seconds[, height of the centre])
    """
    times, trans, rots, scales = [], [], [], []
    for i in range(SAMPLES + 1):
        t = LOOP * i / SAMPLES
        q = np.array([0.0, 0.0, 0.0, 1.0])
        offset = np.zeros(3)
        scale = np.ones(3)
        if "swing" in spec:
            pivot_y, degrees, period, axis = spec["swing"]
            angle = math.radians(degrees) * math.sin(2 * math.pi * t / period)
            q = _quat((0, 0, 1) if axis == "z" else (1, 0, 0), angle)
            pivot = np.array([0.0, pivot_y, 0.0])
            offset += pivot - _qrot(q, pivot)
        if "spin" in spec:
            spin = _quat((0, 1, 0), 2 * math.pi * t / spec["spin"])
            q = _qmul(spin, q)
            offset = _qrot(spin, offset)
        if "hop" in spec:
            height, period = spec["hop"]
            phase = (t / period) % 1.0
            air = max(0.0, math.sin(math.pi * min(phase / 0.6, 1.0)))
            offset[1] += height * air
            squash = 0.08 * max(0.0, math.sin(math.pi * (phase - 0.6) / 0.4)) if phase > 0.6 else 0.0
            scale = np.array([1 + squash, 1 - squash, 1 + squash])
        if "bob" in spec:
            height, period = spec["bob"]
            offset[1] += height * (0.5 + 0.5 * math.sin(2 * math.pi * t / period))
        if "pulse" in spec:
            amount, period, centre_y = (tuple(spec["pulse"]) + (0.0,))[:3]
            factor = 1 + amount * math.sin(2 * math.pi * t / period)
            scale = scale * factor
            offset[1] += centre_y * (1 - factor)
        times.append(t)
        trans.append(offset.copy())
        rots.append(q / np.linalg.norm(q))
        scales.append(scale)
    return [(node, "translation", times, trans), (node, "rotation", times, rots),
            (node, "scale", times, scales)]


MOTIONS = {
    "star": {"spin": 6.0, "bob": (0.06, 2.0)},
    "bauble": {"swing": (0.98, 12, 2.0, "z")},
    "gift": {"hop": (0.08, 1.5)},
    "bell": {"swing": (0.9, 20, 1.0, "z")},
    "snowman": {"swing": (0.0, 6, 2.0, "z"), "hop": (0.04, 2.0)},
    "candy": {"swing": (0.0, 9, 1.5, "z")},
    "tree": {"swing": (0.0, 3, 3.0, "z")},
    "santa": {"hop": (0.12, 1.0), "swing": (0.0, 5, 2.0, "z")},
    "santa_hat": {"swing": (0.0, 8, 1.5, "z"), "bob": (0.04, 1.5)},
    "reindeer": {"hop": (0.14, 0.75), "swing": (0.3, 6, 0.75, "x")},
    "wreath": {"swing": (0.95, 7, 3.0, "z")},
    "candle": {},
    "snowflake": {"spin": 6.0, "bob": (0.08, 3.0)},
    "stocking": {"swing": (0.98, 10, 2.0, "z")},
    "lantern": {"swing": (0.95, 8, 3.0, "z")},
    "gingerbread": {"hop": (0.1, 0.75), "swing": (0.0, 10, 1.5, "z")},
    "penguin": {"swing": (0.0, 9, 1.0, "z")},
    "holly": {"swing": (0.0, 7, 2.0, "z")},
    "snowglobe": {"spin": 6.0},
    "drum": {"pulse": (0.04, 0.5)},
    "gifts": {"pulse": (0.03, 1.5)},
    "angel": {"bob": (0.12, 3.0), "swing": (0.4, 5, 3.0, "z")},
    "sleigh": {"swing": (0.0, 5, 2.0, "x"), "bob": (0.05, 2.0)},
    "mitten": {"swing": (0.0, 10, 1.5, "z")},
    "ice_skate": {"swing": (0.0, 8, 2.0, "x")},
}

# Parts that move on their own: model -> {part index: motion}.
PART_MOTIONS = {
    "candle": {3: {"pulse": (0.12, 0.5, 0.76), "swing": (0.74, 7, 0.75, "z")}},
    "tree": {2: {"pulse": (0.15, 1.0, 0.95)}},
}


def static_model(name, parts):
    g = Glb()
    own = PART_MOTIONS.get(name, {})
    body = [p for i, p in enumerate(parts) if i not in own]
    main = g.node(g.mesh(body), name=name)
    tracks = []
    if MOTIONS.get(name):
        tracks += motion_tracks(main, MOTIONS[name])
    for index, spec in own.items():
        child = g.node(g.mesh([parts[index]]), name=f"{name}_part{index}", parent=main)
        tracks += motion_tracks(child, spec)
    if tracks:
        g.animate("idle", tracks)
    g.save(f"{name}.glb")
    thumbnail(name, parts)


def thumbnail(name, parts, size=160, ss=3):
    """A small shaded picture of the model for the picker, drawn with a tiny
    software renderer so no 3D tools are needed."""
    from PIL import Image

    n = size * ss
    yaw, pitch = math.radians(-28), math.radians(16)
    ry = np.array([[math.cos(yaw), 0, math.sin(yaw)], [0, 1, 0], [-math.sin(yaw), 0, math.cos(yaw)]])
    rx = np.array([[1, 0, 0], [0, math.cos(pitch), -math.sin(pitch)], [0, math.sin(pitch), math.cos(pitch)]])
    rot = rx @ ry
    tris = []
    for mesh, smooth in parts:
        v, _, f, uv = mesh.arrays(smooth)
        tex = texture_for(mesh)
        tris.append((v.reshape(-1, 3, 3) @ rot.T, np.array(mesh.color), mesh.emissive, mesh.alpha,
                     uv.reshape(-1, 3, 2) * TEX_REPEAT.get(tex, 3.0), TEXTURES.get(tex)))
    allv = np.concatenate([t[0].reshape(-1, 3) for t in tris])
    lo, hi = allv.min(axis=0), allv.max(axis=0)
    scale = n * 0.88 / max(hi[0] - lo[0], hi[1] - lo[1])
    mid = (lo + hi) / 2
    img = np.zeros((n, n, 4))
    depth = np.full((n, n), -1e9)
    light = np.array([0.35, 0.6, 0.72])
    light /= np.linalg.norm(light)
    for tv, color, emissive, alpha, tuv, tex in sorted(tris, key=lambda t: -t[3]):
        for tri, uv3 in zip(tv, tuv):
            p = (tri - mid) * scale
            x, y, z = p[:, 0] + n / 2, n / 2 - p[:, 1], p[:, 2]
            nrm = np.cross(tri[1] - tri[0], tri[2] - tri[0])
            ln = np.linalg.norm(nrm)
            if ln < 1e-12:
                continue
            shade = 0.38 + 0.62 * abs(float(nrm @ light) / ln)
            c = np.clip(color * shade + color * emissive * 0.5, 0, 1)
            x0, x1 = max(int(x.min()), 0), min(int(x.max()) + 1, n - 1)
            y0, y1 = max(int(y.min()), 0), min(int(y.max()) + 1, n - 1)
            if x1 < x0 or y1 < y0:
                continue
            gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            d = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
            if abs(d) < 1e-9:
                continue
            w0 = ((y[1] - y[2]) * (gx - x[2]) + (x[2] - x[1]) * (gy - y[2])) / d
            w1 = ((y[2] - y[0]) * (gx - x[2]) + (x[0] - x[2]) * (gy - y[2])) / d
            w2 = 1 - w0 - w1
            zz = w0 * z[0] + w1 * z[1] + w2 * z[2]
            sub_d = depth[y0:y1 + 1, x0:x1 + 1]
            inside = (w0 >= 0) & (w1 >= 0) & (w2 >= 0) & (zz > sub_d)
            sub = img[y0:y1 + 1, x0:x1 + 1]
            if tex is not None:
                tu = w0 * uv3[0, 0] + w1 * uv3[1, 0] + w2 * uv3[2, 0]
                tw = w0 * uv3[0, 1] + w1 * uv3[1, 1] + w2 * uv3[2, 1]
                tone = tex[(np.floor(tw * TEX_SIZE).astype(int) % TEX_SIZE),
                           (np.floor(tu * TEX_SIZE).astype(int) % TEX_SIZE)]
                c = c[None, None, :] * tone[..., None]
                c = c[inside]
            if alpha >= 1.0:
                sub[inside, :3] = c
                sub[inside, 3] = 1.0
                sub_d[inside] = zz[inside]
            else:
                sub[inside, :3] = sub[inside, :3] * (1 - alpha) + np.minimum(c + 0.25, 1) * alpha
                sub[inside, 3] = np.maximum(sub[inside, 3], 0.45)
    small = img.reshape(size, ss, size, ss, 4).mean(axis=(1, 3))
    rgb_ = np.where(small[..., 3:] > 1e-6, small[..., :3], 0)
    out = np.concatenate([rgb_, small[..., 3:]], axis=2)
    os.makedirs(os.path.join(OUT, "thumbs"), exist_ok=True)
    Image.fromarray((out * 255).astype(np.uint8), "RGBA").save(
        os.path.join(OUT, "thumbs", f"{name}.png"), optimize=True)


def marker_model():
    """The ring that shows where something will be placed in 3D AR."""
    gold = Mesh("#FFD75A", roughness=0.4, emissive=0.9, tex="")
    torus(gold, (0, 0.012, 0), 0.5, 0.022, axis="y", segments=48, sides=8)
    lathe(gold, [(0.06, 0.004), (0.06, 0.016)], 20)
    for k in range(4):
        a = k * math.pi / 2
        tube(gold, (0.5 * math.cos(a), 0.012, 0.5 * math.sin(a)),
             (0.36 * math.cos(a), 0.012, 0.36 * math.sin(a)), 0.014, 8)
    g = Glb()
    node = g.node(g.mesh([(gold, True)]), name="marker")
    g.animate("pulse", motion_tracks(node, {"pulse": (0.06, 1.5), "spin": 6.0}))
    g.save("marker.glb")


def snow_model():
    """Flakes falling through a 1.6 x 1.8 x 1.6 box, looping every 8 s."""
    g = Glb()
    mesh = g.mesh(m_flake())
    period, top = 8.0, 1.8
    tracks = []
    for i in range(48):
        x = (hash01(i, 1) - 0.5) * 1.6
        z = (hash01(i, 2) - 0.5) * 1.6
        drift = (hash01(i, 3) - 0.5) * 0.3
        size = 0.012 + hash01(i, 4) * 0.014
        phase = hash01(i, 5)  # fraction of the fall already done at t = 0
        node = g.node(mesh, (x, top * (1 - phase), z), size, f"flake{i}")
        land = period * (1 - phase)
        times, values = [0.0], [(x + drift * phase, top * (1 - phase), z)]
        if 0.02 < land < period - 0.02:
            times += [land, land + 0.01]
            values += [(x + drift, 0.0, z), (x, top, z)]
        times.append(period)
        values.append((x + drift * phase, top * (1 - phase), z))
        tracks.append((node, "translation", times, values))
    g.animate("fall", tracks)
    g.save("snow.glb")


def story_model(name, parts, count=10, item_size=0.16):
    """Items drop into a pile, then fly into the decoration and vanish.

    The pile sits around the origin. The decoration is assumed to stand
    0.6 units behind it (negative z), about 1 unit tall.
    """
    g = Glb()
    mesh = g.mesh(parts)
    period = 9.0
    target = np.array([0.0, 0.55, -0.6])
    tracks = []
    for k in range(count):
        ring = 0.1 + 0.16 * hash01(k, 11)
        angle = 2 * math.pi * k / count + hash01(k, 12)
        pile = np.array([ring * math.cos(angle), 0.0, ring * math.sin(angle)])
        start = pile + np.array([0.0, 1.3, 0.0])
        t_drop = 0.1 + k * 0.12
        t_land = t_drop + 0.6
        t_fly = 3.6 + k * 0.22
        t_arrive = t_fly + 1.3
        node = g.node(mesh, start, 1e-4, f"{name}{k}")
        times = [0.0, t_drop, t_land, t_fly]
        pos = [start, start, pile, pile]
        steps = 8
        for s in range(1, steps + 1):
            u = s / steps
            e = u * u * (3 - 2 * u)
            arc = np.array([0.0, 0.9 * math.sin(math.pi * e), 0.0])
            times.append(t_fly + (t_arrive - t_fly) * u)
            pos.append(pile + (target - pile) * e + arc * (1 - e * 0.4))
        times.append(period)
        pos.append(target)
        tracks.append((node, "translation", times, pos))
        s_times = [0.0, t_drop, t_drop + 0.05, t_fly + 0.9, t_arrive, period]
        s_vals = [[1e-4] * 3, [1e-4] * 3, [item_size] * 3, [item_size] * 3, [1e-4] * 3, [1e-4] * 3]
        tracks.append((node, "scale", s_times, s_vals))
        r_times, r_vals = [], []
        yaw0 = hash01(k, 13) * 6.28
        for t in np.linspace(0, period, 19):
            spin = yaw0 + (0 if t < t_fly else (t - t_fly) * 3.0)
            r_times.append(float(t))
            r_vals.append((0.0, math.sin(spin / 2), 0.0, math.cos(spin / 2)))
        tracks.append((node, "rotation", r_times, r_vals))
    g.animate("story", tracks)
    g.save(f"story_{name}.glb")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    ornaments = {"star": m_star, "bauble": m_bauble, "gift": m_gift, "bell": m_bell,
                 "snowman": m_snowman, "candy": m_candy, "tree": m_tree, "santa": m_santa,
                 "santa_hat": m_santa_hat, "reindeer": m_reindeer, "wreath": m_wreath,
                 "candle": m_candle, "snowflake": m_snowflake, "stocking": m_stocking,
                 "lantern": m_lantern, "gingerbread": m_gingerbread, "penguin": m_penguin,
                 "holly": m_holly, "snowglobe": m_snowglobe, "drum": m_drum, "gifts": m_gifts,
                 "angel": m_angel, "sleigh": m_sleigh, "mitten": m_mitten,
                 "ice_skate": m_ice_skate}
    materials = {"bottle": m_bottle, "cup": m_cup, "paper": m_paper, "box": m_box,
                 "can": m_can, "cloth": m_cloth, "scrap": m_scrap, "cap": m_cap,
                 "tube": m_tube, "stick": m_stick, "cd": m_cd, "jar": m_jar,
                 "cotton": m_cotton, "straw": m_straw, "yarn": m_yarn, "carton": m_carton,
                 "button": m_button}
    for name, build in ornaments.items():
        static_model(name, build())
    for name, build in materials.items():
        story_model(name, build())
        thumbnail(f"raw_{name}", build())
    snow_model()
    marker_model()
