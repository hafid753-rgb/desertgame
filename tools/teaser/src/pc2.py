"""Vertex caches: PC2 files that Blender's Mesh Cache modifier plays (with motion blur)."""
import struct, numpy as np


def write(path, V, start=0., rate=1.):
    V = np.asarray(V, np.float32)
    with open(path, "wb") as f: f.write(struct.pack("<12siiffi", b"POINTCACHE2\0", 1, V.shape[1], float(start), float(rate), V.shape[0])); V.tofile(f)


def read(path):
    with open(path, "rb") as f: _, _, n, st, r, m = struct.unpack("<12siiffi", f.read(32)); return np.fromfile(f, np.float32).reshape(m, n, 3), st


def play(ob, path, start, first=True):
    """put a Mesh Cache modifier on ob; frame `start` shows the first sample"""
    m = ob.modifiers.new("cache", "MESH_CACHE"); m.cache_format = "PC2"; m.filepath = path; m.frame_start = start; m.interpolation = "LINEAR"; m.forward_axis = "POS_Y"; m.up_axis = "POS_Z"
    if first and len(ob.modifiers) > 1: ob.modifiers.move(len(ob.modifiers) - 1, 0)
    return m
