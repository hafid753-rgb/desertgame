class_name ZombieStandIn
extends RefCounted
## A body for the dead where their own models (local, tools/zombie/) are
## missing: the CC0 man (third_party/vitruvian), grey-skinned, in dirty clothes.
## He moves as they do; his limbs do not come off.

const DIR := "res://game/art/third_party/vitruvian/"
const BODY := DIR + "man_body.glb"
## who -> [shirt, trousers, skin]
const WEAR := {
	"worker": [Color(0.22, 0.20, 0.17), Color(0.10, 0.10, 0.11), Color(0.62, 0.68, 0.55)],
	"guard": [Color(0.13, 0.15, 0.10), Color(0.11, 0.12, 0.09), Color(0.55, 0.58, 0.52)],
	"elder": [Color(0.42, 0.40, 0.34), Color(0.30, 0.27, 0.22), Color(0.72, 0.74, 0.66)],
	"merchant": [Color(0.12, 0.17, 0.25), Color(0.16, 0.14, 0.12), Color(0.60, 0.62, 0.50)],
	"herder": [Color(0.27, 0.16, 0.10), Color(0.18, 0.15, 0.11), Color(0.52, 0.56, 0.47)],
}
static var _made := {}


static func dress(rig: Node3D, skel: Skeleton3D, who: String) -> void:
	PhoneLite.slim(rig, "man_body")
	var w: Array = WEAR.get(who, WEAR["worker"])
	_put(rig, who, {"VitShirt": _cloth(who + "s", w[0]), "VitPants": _cloth(who + "p", w[1]), "VitShoes": _plain("shoes", Color(0.07, 0.06, 0.05), 0.8)}, _skin(who, "body", w[2]))
	# the head is a mesh of its own in the body's bind space (AglsMan._build_head)
	var skin := (rig.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).skin
	var bind := Transform3D.IDENTITY
	var hi := skel.find_bone("Head")
	for b in skin.get_bind_count():
		if skin.get_bind_name(b) == &"Head" or (skin.get_bind_bone(b) == hi and skin.get_bind_name(b) == &""):
			bind = skin.get_bind_pose(b)
	var at := BoneAttachment3D.new()
	at.bone_name = "Head"
	skel.add_child(at)
	var head := (load(DIR + "man_head.glb") as PackedScene).instantiate() as Node3D
	at.add_child(head)
	PhoneLite.slim(head, "man_head")
	head.transform = bind * head.transform
	var clear := _plain("clear", Color(1, 1, 1, 0), 0.05)
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_put(head, who, {"VitMouth": _plain("mouth", Color(0.12, 0.02, 0.02), 0.4), "VitSclera": _plain("sclera", Color(0.62, 0.55, 0.42), 0.2),
		"VitIris": _plain("iris", Color(0.55, 0.58, 0.55), 0.3), "VitEyeBack": _plain("back", Color(0.01, 0.01, 0.01), 1.0),
		"VitCaruncle": _plain("lid", Color(0.35, 0.08, 0.06), 0.4), "VitSkin": _skin(who, "face", w[2])}, clear)


static func _put(root: Node, _who: String, by_name: Dictionary, other: Material) -> void:
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s)
			m.set_surface_override_material(s, by_name.get(src.resource_name.get_slice(".", 0) if src else "", other))


static func _plain(key: String, c: Color, rough: float) -> StandardMaterial3D:
	if not _made.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		_made[key] = m
	return _made[key]


static func _cloth(key: String, c: Color) -> StandardMaterial3D:
	if not _made.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.95
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_made[key] = m
		# old blood and dirt, in patches
		var n := FastNoiseLite.new()
		n.seed = hash(key)
		n.frequency = 0.012
		n.fractal_octaves = 4
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.36, 0.46, 1.0])
		g.colors = PackedColorArray([Color(0.35, 0.05, 0.04), Color(0.45, 0.10, 0.07), Color(0.8, 0.76, 0.7), Color(1, 1, 1)])
		var img := n.get_seamless_image(128, 128)
		img.convert(Image.FORMAT_RGB8)
		for y in 128:
			for x in 128:
				img.set_pixel(x, y, g.sample(img.get_pixel(x, y).r))
		img.generate_mipmaps()
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 1.4
	return _made[key]


static func _skin(who: String, part: String, c: Color) -> StandardMaterial3D:
	var key := who + part
	if not _made.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(DIR + "man_%s_bc.png" % part)
		m.albedo_color = c
		m.normal_enabled = true
		m.normal_texture = load(DIR + "man_%s_n.png" % part)
		m.roughness = 0.75
		m.metallic_specular = 0.3
		_made[key] = m
	return _made[key]
