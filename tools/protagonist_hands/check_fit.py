"""Check Godot hand_fit_proof --mesh exports in millimetres. Requires NumPy."""
from pathlib import Path
import sys

import numpy as np


MODELS = ("rifle", "shotgun", "gatling", "laser", "obsidian_pistol")
MAX_GAP = 3.0


def read_meshes(path):
    points = {}
    with path.open(encoding="utf-8") as stream:
        for line in stream:
            name, *coords = line.split("\t")
            points.setdefault(name, []).append(coords)
    return {k: np.array(v, dtype=float).reshape(-1, 3, 3) for k, v in points.items()}


def dot(a, b):
    return (a * b).sum(axis=-1)


def crosses(edges, faces):
    """Intersect each of the three finite edges with its paired triangle."""
    ab = faces[:, 1] - faces[:, 0]
    ac = faces[:, 2] - faces[:, 0]
    for i in range(3):
        origin = edges[:, i]
        direction = edges[:, (i + 1) % 3] - origin
        normal = np.cross(direction, ac)
        det = dot(ab, normal)
        valid = abs(det) > 1e-6
        det = np.where(valid, det, 1)
        delta = origin - faces[:, 0]
        perp = np.cross(delta, ab)
        u = dot(delta, normal) / det
        v = dot(direction, perp) / det
        t = dot(ac, perp) / det
        if (valid & (u >= 0) & (v >= 0) & (u + v <= 1) & (t >= 0) & (t <= 1)).any():
            return True
    return False


def distances(points, faces):
    """Nearest point is either the projection onto the face or on an edge."""
    edges = np.roll(faces, -1, axis=1) - faces
    delta = points[:, None] - faces
    normal = np.cross(edges[:, 0], edges[:, 1])
    length = np.linalg.norm(normal, axis=1)
    normal /= np.maximum(length[:, None], 1e-12)
    inside = (dot(np.cross(edges, delta), normal[:, None]) >= 0).all(axis=1)
    t = np.clip(dot(delta, edges) / np.maximum(dot(edges, edges), 1e-12), 0, 1)
    to_edge = np.linalg.norm(delta - edges * t[:, :, None], axis=2).min(axis=1)
    return np.where(inside & (length > 1e-8), abs(dot(normal, delta[:, 0])), to_edge)


def check(hand, parts):
    nearest = np.inf
    hits = []
    vertices = np.unique(hand.reshape(-1, 3), axis=0)
    low, high = hand.min(axis=1), hand.max(axis=1)
    for name, tris in parts.items():
        lo, hi = tris.min(axis=1), tris.max(axis=1)
        if ((low.min(0) > hi.max(0) + MAX_GAP) | (high.max(0) < lo.min(0) - MAX_GAP)).any():
            continue
        i, j = np.where(((low[:, None] <= hi) & (high[:, None] >= lo)).all(2))
        if len(i) and (crosses(hand[i], tris[j]) or crosses(tris[j], hand[i])):
            hits.append(name)
        p = vertices[:, None]
        i, j = np.where(((p <= hi + MAX_GAP) & (p >= lo - MAX_GAP)).all(2))
        if len(i):
            nearest = min(nearest, distances(vertices[i], tris[j]).min())
    return nearest, hits


def main(folder, step):
    poses = ("", "_secondary", "_spring") + tuple(
        f"_pitch_{p}" for p in range(-80, 81, step) if p
    ) + tuple(f"_split_{p}" for p in (0.12, 0.24, 0.36, 0.5, 0.8, 0.9, 0.98))
    failures = 0
    for model in MODELS:
        gaps = []
        for pose in poses:
            path = folder / f"{model}{pose}.tsv"
            parts = read_meshes(path)
            hands = {s: parts.pop(s) for s in ("handL", "handR")}
            for side, hand in hands.items():
                gap, hits = check(hand, parts)
                gaps.append(gap)
                if hits or gap > MAX_GAP:
                    failures += 1
                    print(path.stem, side, "crossings", hits, "gap", gap)
        print(f"{model}: {len(poses)} poses, nearest vertex range {min(gaps):.2f}-{max(gaps):.2f} mm")
    print(f"{failures} failed hand samples")
    return int(failures != 0)


if __name__ == "__main__":
    sys.exit(main(Path(sys.argv[1]), 1 if "--fine" in sys.argv else 5))
