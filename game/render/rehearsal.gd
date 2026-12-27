class_name Rehearsal
extends Node3D
## Everything that would appear for the first time in the middle of the game
## (sparks, a ring in the sand, a ball of fire, a jinn, the number over a
## blow) plays once behind the curtain while the world is loaded: hidden,
## silent, far below the sand. The graphics card has to be given a program for
## every kind of thing it draws, and the picture that needs a new one waits
## until it is made; the first jinn alone cost nine of them, and twenty
## milliseconds of script. What the things are made of is kept: a material
## that nobody uses any more is forgotten, and the next spark would wait again.
##
## The engine makes the programs in time only for the edge smoothing it finds
## in the project's settings (Graphics.smooth).

const PICTURES := 10                             # before the curtain falls
const FAR_BELOW := Vector3(0, -600, 0)
const SIZES: Array[int] = [56, 64, 72, 84]       # of the numbers over a fight (Fx.popup)

var kept: Array[Resource] = []
var _seen := 0


static func run(stage: Node) -> Rehearsal:
	var r := Rehearsal.new()
	r.name = "Rehearsal"
	r.visible = false
	r.position = FAR_BELOW
	stage.add_child(r)
	return r


func _ready() -> void:
	var at := global_position
	var ahead := Vector3.FORWARD
	Fx.burst(self, at, Color(1, 1, 1, 0.9), 1.0)
	Fx.ring(self, at, Color(1, 1, 1, 0.9), 1.0)
	SlashFx.spawn(self, at, ahead, false)
	SlashFx.spawn(self, at, ahead, true)
	SlashFx.parry(self, at, ahead)
	FireSignFx.spawn(self, at, ahead)
	FireBurst.spawn(self, at)
	_still(Fireball.new())
	for j: Jinn in [Jinn.new(), WatcherJinn.new()]:
		j.ai_enabled = false
		_still(j)
		j.remove_from_group("jinn")
		JinnBrain.build_player(j).free()
	kept.append(load(ShadowLook.PATH))


func _still(n: Node) -> void:
	n.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(n)


func _process(_delta: float) -> void:
	_seen += 1
	if _seen == 2:                   # (by now each has made its meshes)
		_keep()
	# the numbers one size at a time: every figure sends its whole page of the
	# font to the graphics card, and all of them at once took 70 MB of its memory
	elif _seen - 3 in range(SIZES.size()):
		Fx.popup(self, global_position, "0123456789+", Color.WHITE, SIZES[_seen - 3])
	if _seen >= PICTURES:
		for c in get_children():
			c.queue_free()
		set_process(false)


func _keep() -> void:
	for n in find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		var parts: Array = [g.material_override, g.material_overlay]
		if g is MeshInstance3D:
			var m := g as MeshInstance3D
			parts.append(m.mesh)
			for i in m.get_surface_override_material_count():
				parts.append(m.get_surface_override_material(i))
		elif g is CPUParticles3D:
			parts.append((g as CPUParticles3D).mesh)
		elif g is GPUParticles3D:
			parts.append((g as GPUParticles3D).draw_pass_1)
			parts.append((g as GPUParticles3D).process_material)
		for r in parts:
			if r is Resource and not r in kept:
				kept.append(r)
