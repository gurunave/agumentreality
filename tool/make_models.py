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

    def __init__(self, color, metallic=0.0, roughness=0.7, emissive=0.0):
        self.v = []
        self.f = []
        self.color = rgb(color)
        self.metallic = metallic
        self.roughness = roughness
        self.emissive = emissive

    def add(self, verts, faces):
        base = len(self.v)
        self.v.extend([list(map(float, p)) for p in verts])
        self.f.extend([[a + base, b + base, c + base] for a, b, c in faces])
        return self

    def arrays(self, smooth):
        v = np.array(self.v, dtype=np.float32)
        f = np.array(self.f, dtype=np.uint32)
        if smooth:
            n = np.zeros_like(v)
            fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
            for i in range(3):
                np.add.at(n, f[:, i], fn)
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
            return v, n.astype(np.float32), f
        flat_v = v[f].reshape(-1, 3)
        fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
        fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-9)
        flat_n = np.repeat(fn, 3, axis=0).astype(np.float32)
        return flat_v, flat_n, np.arange(len(flat_v), dtype=np.uint32).reshape(-1, 3)


def lathe(mesh, profile, segments=20, cap_bottom=True, cap_top=True):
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


def sphere(mesh, centre, radius, segments=20, rings=12):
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


def tube(mesh, p0, p1, radius, segments=10):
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
    body = box(Mesh("#1E7A46"), (-0.4, 0, -0.4), (0.4, 0.62, 0.4))
    lid = box(Mesh("#27965A"), (-0.44, 0.62, -0.44), (0.44, 0.76, 0.44))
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
    sphere(white, (0, 0.27, 0), 0.27)
    sphere(white, (0, 0.62, 0), 0.19)
    black = Mesh("#2A2A2A")
    lathe(black, [(0.24, 0.76), (0.24, 0.79), (0.14, 0.79), (0.14, 1.0)], 16)
    sphere(black, (-0.07, 0.66, 0.165), 0.025, 8, 6)
    sphere(black, (0.07, 0.66, 0.165), 0.025, 8, 6)
    nose = Mesh("#E8892B")
    tube(nose, (0, 0.61, 0.17), (0, 0.6, 0.32), 0.03, 8)
    scarf = lathe(Mesh("#C73A2E"), [(0.2, 0.44), (0.21, 0.47), (0.2, 0.5)], 16,
                  cap_bottom=False, cap_top=False)
    return [(white, True), (black, False), (nose, False), (scarf, True)]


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


def m_bottle():
    body = lathe(Mesh("#2F8F4E", roughness=0.3),
                 [(0.16, 0), (0.18, 0.03), (0.18, 0.58), (0.12, 0.72), (0.07, 0.78), (0.07, 0.92)], 16)
    label = lathe(Mesh("#BFE3C9"), [(0.183, 0.22), (0.183, 0.46)], 16, cap_bottom=False, cap_top=False)
    cap = lathe(Mesh("#E9E3D2"), [(0.085, 0.9), (0.085, 1.0)], 12)
    return [(body, True), (label, True), (cap, True)]


def m_cup():
    body = lathe(Mesh("#F6F4EE"), [(0.26, 0), (0.38, 0.9)], 20)
    sleeve = lathe(Mesh("#C98B5A"), [(0.305, 0.3), (0.345, 0.6)], 20, cap_bottom=False, cap_top=False)
    rim = lathe(Mesh("#D9D4CA"), [(0.4, 0.9), (0.42, 0.95), (0.4, 1.0)], 20)
    return [(body, True), (sleeve, True), (rim, True)]


def m_paper():
    sheets = Mesh("#F3EFE4")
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
    body = box(Mesh("#C49A6C"), (-0.45, 0, -0.35), (0.45, 0.6, 0.35))
    tape = box(Mesh("#E8D8B8"), (-0.06, -0.002, -0.355), (0.06, 0.604, 0.355))
    flap = Mesh("#A97F52")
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
    ball = sphere(Mesh("#3E8E5A", roughness=0.6), (0, 0.4, 0), 0.4, 10, 6)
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

    def mesh(self, parts):
        primitives = []
        for mesh, smooth in parts:
            v, n, f = mesh.arrays(smooth)
            material = {
                "pbrMetallicRoughness": {
                    "baseColorFactor": mesh.color + [1.0],
                    "metallicFactor": mesh.metallic,
                    "roughnessFactor": mesh.roughness,
                },
                "doubleSided": True,
            }
            if mesh.emissive:
                material["emissiveFactor"] = [c * mesh.emissive for c in mesh.color]
            self.j["materials"].append(material)
            primitives.append({
                "attributes": {
                    "POSITION": self.accessor(v, "VEC3", 34962, minmax=True),
                    "NORMAL": self.accessor(n, "VEC3", 34962),
                },
                "indices": self.accessor(f.reshape(-1), "SCALAR", 34963),
                "material": len(self.j["materials"]) - 1,
            })
        self.j["meshes"].append({"primitives": primitives})
        return len(self.j["meshes"]) - 1

    def node(self, mesh=None, translation=None, scale=None, name=None):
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
        self.j["nodes"][0]["children"].append(index)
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


def static_model(name, parts):
    g = Glb()
    g.node(g.mesh(parts), name=name)
    g.save(f"{name}.glb")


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
                 "snowman": m_snowman, "candy": m_candy}
    materials = {"bottle": m_bottle, "cup": m_cup, "paper": m_paper, "box": m_box,
                 "can": m_can, "cloth": m_cloth, "scrap": m_scrap}
    for name, build in ornaments.items():
        static_model(name, build())
    for name, build in materials.items():
        story_model(name, build())
    snow_model()
