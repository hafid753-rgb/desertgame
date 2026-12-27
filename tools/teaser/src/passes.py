"""Render layers taken apart, so only what is smooth by nature gets denoised:
light inside the skin is cleaned, the sheen on its surface, the pores, the hair
and the sparks stay as they were traced. setup(scene) once, join(path) after."""
import bpy, numpy as np, OpenEXR

SOFT = ("diff", "gloss", "trans")


def setup(sc, d, name="p_"):
    """compositor: denoised light passes and the raw ones into one EXR d/name####.exr"""
    vl = bpy.context.view_layer if bpy.context.view_layer else sc.view_layers[0]
    for k in ("diffuse_direct", "diffuse_indirect", "diffuse_color", "glossy_direct", "glossy_indirect", "glossy_color", "transmission_direct", "transmission_indirect", "transmission_color", "emit", "environment", "z", "object_index"): setattr(vl, "use_pass_" + k, True)
    vl.cycles.denoising_store_passes = True; sc.cycles.use_denoising = False; g = bpy.data.node_groups.new("parts", "CompositorNodeTree"); sc.compositing_node_group = g; sc.render.use_compositing = True; N, L = g.nodes, g.links; g.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor"); go = N.new("NodeGroupOutput"); rl = N.new("CompositorNodeRLayers"); rl.scene = sc; o = {q.name: q for q in rl.outputs}
    def mix(a, b, op):
        m = N.new("ShaderNodeMix"); m.data_type = "RGBA"; m.blend_type = op; m.clamp_result = False; m.clamp_factor = False; m.inputs[0].default_value = 1.; L.new(a, m.inputs[6]); L.new(b, m.inputs[7]); return m.outputs[2]
    def dn(a, guide=True):
        x = N.new("CompositorNodeDenoise"); L.new(a, x.inputs["Image"]); x.inputs["HDR"].default_value = True
        if guide: L.new(o["Denoising Albedo"], x.inputs["Albedo"]); L.new(o["Denoising Normal"], x.inputs["Normal"])
        x.inputs["Prefilter"].default_value = "Accurate" if guide else "None"; x.inputs["Quality"].default_value = "High"; return x.outputs[0]
    dl = mix(o["Diffuse Direct"], o["Diffuse Indirect"], "ADD"); gl = mix(mix(o["Glossy Direct"], o["Glossy Indirect"], "ADD"), o["Glossy Color"], "MULTIPLY"); tr = mix(mix(o["Transmission Direct"], o["Transmission Indirect"], "ADD"), o["Transmission Color"], "MULTIPLY")
    f = N.new("CompositorNodeOutputFile"); f.directory = d; f.file_name = name; f.format.media_type = "MULTI_LAYER_IMAGE"; f.format.color_depth = "16"; f.format.exr_codec = "ZIP"; f.save_as_render = False
    for n, s, k in (("dlight", dn(dl), "RGBA"), ("dcol", o["Diffuse Color"], "RGBA"), ("draw", dl, "RGBA"), ("gloss", gl, "RGBA"), ("glossd", dn(gl), "RGBA"), ("trans", tr, "RGBA"), ("transd", dn(tr), "RGBA"), ("emit", o["Emission"], "RGBA"), ("env", o["Environment"], "RGBA"), ("z", o["Depth"], "FLOAT"), ("ix", o["Object Index"], "FLOAT")): f.file_output_items.new(k, n); L.new(s, f.inputs[n])
    L.new(o["Image"], go.inputs[0]); return f


def read(path):
    f = OpenEXR.File(path); d = {}
    for q in f.parts:
        for k, v in q.channels.items(): d[k] = np.nan_to_num(v.pixels.astype(np.float32), nan=0., posinf=2e3 if not k.startswith("z") else 1e10, neginf=0.)
    return d


def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


KEEP = {0: .95, 1: .30, 2: .62, 3: .82, 4: .95, 5: .97, 6: .55, 7: .85}                                   # how much of the denoised sheen each kind of surface takes: skin, hair, cloth, sand, metal, hands, wet eyes
TOP = {0: 2., 1: 2.6, 2: 2.2, 3: 2.2, 4: 1.5, 5: 12., 6: 3., 7: 2.4}                                      # and how far a spark may stand out of the sheen round it


def melt(d, r):
    """steel near the lens, r pixels out of focus: its blur is too wide for the rays to fill, so the edge is smoothed over a part of that same blur"""
    import cv2
    if "ix.V" not in d or r < 1.6: return d
    m = (np.rint(d["ix.V"]) == 5).astype(np.float32)
    if not m.any(): return d
    s = min(.34 * r, 4.5); m = np.clip(cv2.GaussianBlur(cv2.dilate(m, np.ones((3, 3), np.uint8)), (0, 0), s) * 2.2, 0, 1)[..., None]
    for k in list(d):
        if k.startswith(("dcol", "env", "gloss", "draw", "dlight", "trans", "emit")) and d[k].ndim == 3: d[k] = d[k] * (1 - m) + cv2.GaussianBlur(d[k], (0, 0), s) * m
    return d


def join(d, trans=.80, light=1., dry=None):
    """the parts put together again: the light inside things denoised, the sheen on them kept as traced where it has something to say"""
    import cv2
    c = lambda k: d[k][..., :3]; h, w_ = d["dcol"].shape[:2]; k_ = w_ / 1440.; q = np.clip(c("dcol"), 0, 1); w = np.float32
    if "ix.V" in d:
        ix = np.rint(d["ix.V"]).astype(int); K = np.zeros((h, w_), w); T = np.zeros((h, w_), w); tot = np.full((h, w_), 1e-6, w)
        for n in KEEP:
            m = (ix == n).astype(w)
            if m.any(): m = cv2.GaussianBlur(m, (0, 0), .8 * k_ + .2); K += m * KEEP[n]; T += m * TOP[n]; tot += m
        K, T = (K / tot)[..., None], (T / tot)[..., None]
    else: hairy = 1 - ss(.018, .060, cv2.GaussianBlur(q.astype(w), (0, 0), .8 * k_ + .3).max(-1))[..., None]; K, T = .22 + .40 * hairy, 7. - 4.2 * hairy
    def calm(raw, dn, top, floor): lim = cv2.GaussianBlur(c(dn).astype(w), (0, 0), 2.2 * k_).max(-1, keepdims=True) * top + floor; r = c(raw); m = r.max(-1, keepdims=True); return r * np.minimum(1, lim / np.maximum(m, 1e-6))
    mix = lambda raw, dn, k: raw * (1 - k) + c(dn) * k; g = mix(calm("gloss", "glossd", T, .0011 * T), "glossd", K); tr = mix(calm("trans", "transd", 3., .010), "transd", trans); L = np.minimum(mix(c("draw"), "dlight", light) if light < 1 else c("dlight"), 60.)
    if dry and "ix.V" in d:                                                                                     # from behind and far away his skin is dry: the sheen of the close-up would burn his cheek white
        m = cv2.GaussianBlur((ix == 1).astype(w), (0, 0), .5 * k_ + .2)[..., None]; l = g.max(-1, keepdims=True); g = g * (1 - m) + m * g * dry[0] / (1 + l / dry[1])
    em = c("emit"); em = em * (ix != 1)[..., None] if "ix.V" in d else em                                      # the lights under his skin are set over the picture later (comp.face_stars)
    return np.clip(q * L + g + tr + em + c("env"), 0, None), d.get("z.V", d.get("z"))


if __name__ == "__main__":
    g = bpy.data.node_groups.new("c", "CompositorNodeTree"); x = g.nodes.new("CompositorNodeDenoise")
    for i in x.inputs: print(i.name, i.type, getattr(i, "default_value", None), [e.identifier for e in i.bl_rna.properties["default_value"].enum_items] if i.type == "MENU" and "default_value" in i.bl_rna.properties else "")
    f = g.nodes.new("CompositorNodeOutputFile"); print([a for a in dir(f) if "file" in a or "dir" in a or "form" in a or "save" in a]); print([p.identifier for p in f.bl_rna.properties][-14:]); f.format.media_type = "MULTI_LAYER_IMAGE"; it = f.file_output_items.new("RGBA", "a"); print(it, [i.name for i in f.inputs]); sc = bpy.context.scene; sc.render.engine = "CYCLES"; vl = sc.view_layers[0]; vl.use_pass_diffuse_direct = True; vl.cycles.denoising_store_passes = True; sc.compositing_node_group = g; rl = g.nodes.new("CompositorNodeRLayers"); print([o.name for o in rl.outputs])
