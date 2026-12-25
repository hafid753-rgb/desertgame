#!/usr/bin/env python3
"""bake.py STORE OUT   makes the engine's store of programs ready for Apple's graphics cards.

The first time the game runs on a Mac, Apple's compiler has to translate every program it draws with, for half a minute and more. The engine keeps the texts of them in
its store (user://shader_cache); this puts the first and longer half of that translation, done here with Xcode, in place of the texts. What is left for the Mac that
plays is the last step, to its own chip's code. (The engine's own way there, its export option `shader_baker`, knows only the materials that lie in the project as files;
here most are made while the game starts.) The engine takes such a file from res://.godot/shader_cache, and makes it anew itself where it does not suit.

The layout is Godot 4.7's: servers/rendering/rendering_shader_container.h and drivers/metal/rendering_shader_container_metal.h.
Needs a Mac with Xcode and python's `zstandard`."""
import concurrent.futures as cf, hashlib, os, struct, subprocess, sys, tempfile, time

MIN = os.environ.get("BAKE_MIN", "15.0")                # the oldest macOS it is for; the texts must be in a Metal language that one knows
# of the scene's own programs (28 kinds of each material) only those this game draws with: the picture's depth, also from a lamp; its colours, plain and with every point's movement. By how many kinds the file has
SCENE = {8: (0, 3, 6, 7), 20: (12, 13)}
REFLECTION, SET, METAL_SET, SPEC, HEADER, STAGE = 64, 20, 60, 16, 16, 52


def parts(b):
    """a container's bytes -> (all before the programs, [(header, code, stage data)], where in it os_min_version stands)"""
    magic, version, form, form_version, n = struct.unpack_from("<5I", b, 0)
    assert magic == 0x43535247 and version == 2 and form == 0x42424242 and form_version == 2, "not a container of this engine: %x %d %x %d" % (magic, version, form, form_version)
    p = 20
    specs, = struct.unpack_from("<I", b, p + 12)
    sets, _, _, stages, name = struct.unpack_from("<5I", b, p + 40)
    p += REFLECTION
    metal = p
    p += 36
    flags, = struct.unpack_from("<I", b, metal + 28)
    if flags == 0xFFFFFFFF:
        return None
    p += name + 3 & ~3
    for _ in range(sets):
        k, = struct.unpack_from("<I", b, p)
        p += 4 + k * (SET + METAL_SET)
    p += specs * SPEC + stages * 4
    head, out = b[:p], []
    for _ in range(n):
        h = struct.unpack_from("<4I", b, p)
        p += HEADER
        code = b[p:p + h[1]]
        p = p + h[1] + 3 & ~3
        out.append((h, code, b[p:p + STAGE]))
        p += STAGE
    assert p == len(b), "%d bytes read of %d" % (p, len(b))
    return head, out, metal


def text(h, code):
    import zstandard
    return zstandard.ZstdDecompressor().decompress(code, max_output_size=h[3]) if h[2] & 1 else code


def compiled(source, still):
    with tempfile.TemporaryDirectory() as d:
        a, o = d + "/a.metal", d + "/a.metallib"
        open(a, "wb").write(source)
        c = ["xcrun", "-sdk", "macosx", "metal", "-O3", "-w", "-mtargetos=macos" + MIN, "-fmetal-math-mode=fast"] + (["-fpreserve-invariance"] if still else []) + [a, "-o", o]
        r = subprocess.run(c, capture_output=True, text=True)
        if r.returncode or not os.path.exists(o):
            return None, r.stderr[-600:]
        return open(o, "rb").read(), ""


def main(store, out):
    import zstandard
    work, files = {}, []
    for d, _, fs in sorted(os.walk(store)):
        for f in sorted(fs):
            path = os.path.join(d, f)
            b = open(path, "rb").read()
            if b[:4] == b"GDSC":
                version, n = struct.unpack_from("<II", b, 4)
                assert version == 4, version
                p, each = 12, []
                for _ in range(n):
                    s, = struct.unpack_from("<I", b, p)
                    each.append(b[p + 4:p + 4 + s])
                    p += 4 + s
                wanted = SCENE.get(n, range(n)) if "SceneForwardClustered" in path else range(n)
            elif b[:4] == b"GRSC":                       # (one of the film's own, as game/film/tests/bake.gd writes them)
                each, wanted = [b], (0,)
            else:
                continue
            files.append((os.path.relpath(path, store), b[:4], each, wanted))
            for i in wanted:
                q = parts(each[i]) if each[i] else None
                for h, code, stage in q[1] if q else []:
                    if struct.unpack_from("<I", stage, 48)[0] == 0:
                        work[stage[12:44] + stage[4:8]] = (h, code)
    print("BAKE %d files, %d programs to translate" % (len(files), len(work)), flush=True)
    t0, done, bad, size = time.time(), {}, 0, 0
    with cf.ThreadPoolExecutor(os.cpu_count()) as pool:
        jobs = {pool.submit(compiled, text(*w), struct.unpack("<I", k[32:])[0]): k for k, w in work.items()}
        for j in cf.as_completed(jobs):
            lib, why = j.result()
            if lib is None:
                bad += 1
                if bad < 4:
                    print("BAKE did not compile:", why, flush=True)
                continue
            done[jobs[j]] = lib
            size += len(lib)
            if len(done) % 200 == 0:
                print("BAKE %d of %d, %.0f s" % (len(done), len(work), time.time() - t0), flush=True)
    print("BAKE %d translated, %d not, %.1f MB, %.0f s" % (len(done), bad, size / 1e6, time.time() - t0), flush=True)
    major, minor = (MIN + ".0").split(".")[:2]
    oldest, z, total = struct.pack("<I", int(major) * 10000 + int(minor) * 100), zstandard.ZstdCompressor(level=19), 0
    for name, kind, each, wanted in files:
        new = []
        for i, b in enumerate(each):
            q = parts(b) if b and i in wanted else None
            if q is None or not all(s[2][12:44] + s[2][4:8] in done for s in q[1]):
                new.append(b)                            # (stays a text: the Mac translates it if it is ever drawn)
                continue
            head, stages, metal = q
            r = bytearray(head)
            r[metal + 24:metal + 28] = oldest
            for h, code, stage in stages:
                lib = done[stage[12:44] + stage[4:8]]
                c = z.compress(lib)
                r += struct.pack("<4I", h[0], len(c), 1, len(lib)) + c + b"\0" * (-len(c) % 4)
                r += stage[:44] + struct.pack("<2I", 0, len(lib))
            new.append(bytes(r))
        o = new[0] if kind == b"GRSC" else kind + struct.pack("<II", 4, len(new)) + b"".join(struct.pack("<I", len(b)) + b for b in new)
        os.makedirs(os.path.dirname(os.path.join(out, name)), exist_ok=True)
        open(os.path.join(out, name), "wb").write(o)
        total += len(o)
    print("BAKE %d files written, %.1f MB" % (len(files), total / 1e6))


if __name__ == "__main__":
    main(*sys.argv[1:3])
