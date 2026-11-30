class_name Hurtbox
extends Area3D
## Where a body can be hit (GDQuest's hitbox/hurtbox separation, MIT): an
## Area3D on its own layer, attached to a bone, carrying who takes the damage
## (`target`), which part this is (`region`) and the location multiplier.
## Movement colliders stay separate.

var target: Node            # the damageable (has take_damage)
var region := "torso"
var mult := 1.0
## the bone attachment it rides; followed without its scale (Jolt does not
## take non-uniform scale on shapes; the size is baked into the shape)
var follow: Node3D


func _physics_process(_delta: float) -> void:
	if follow and is_instance_valid(follow):
		global_transform = Transform3D(follow.global_basis.orthonormalized(), follow.global_position)


## Capsules along bone segments of `sk`: each spec is
## [bone, child_bone (or "" for a sphere), radius, region, multiplier].
static func add_to_skeleton(target_node: Node, sk: Skeleton3D, specs: Array, scale_k: float = 1.0) -> Array[Hurtbox]:
	var out: Array[Hurtbox] = []
	for sp in specs:
		var b := sk.find_bone(String(sp[0]))
		if b < 0:
			continue
		var att := BoneAttachment3D.new()
		att.bone_name = String(sp[0])
		sk.add_child(att)
		var hb := Hurtbox.new()
		hb.target = target_node
		hb.region = String(sp[3])
		hb.mult = float(sp[4])
		hb.collision_layer = Combat.LAYER_HURTBOX
		hb.collision_mask = 0
		hb.monitoring = false
		hb.monitorable = true
		var cs := CollisionShape3D.new()
		# the model's own scale at this bone, baked into the shape size
		var bs := (sk.global_basis * sk.get_bone_global_rest(b).basis).get_scale()
		var k_avg := (absf(bs.x) + absf(bs.y) + absf(bs.z)) / 3.0
		var r: float = float(sp[2]) * scale_k
		var c := sk.find_bone(String(sp[1])) if String(sp[1]) != "" else -1
		if c >= 0:
			# along the bone, from its head to its child (rest pose, bone space)
			var rb := sk.get_bone_global_rest(b)
			var rc := sk.get_bone_global_rest(c)
			var local_dir := rb.basis.inverse() * (rc.origin - rb.origin)
			var length := local_dir.length() * k_avg
			var cap := CapsuleShape3D.new()
			cap.radius = r
			cap.height = maxf(length + 2.0 * r, 2.0 * r + 0.01)
			cs.shape = cap
			var y := local_dir.normalized()
			var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
			cs.transform = Transform3D(Basis(x, y, x.cross(y)), y * length * 0.5)
		else:
			var sph := SphereShape3D.new()
			sph.radius = r
			cs.shape = sph
		hb.add_child(cs)
		hb.top_level = true
		hb.follow = att
		att.add_child(hb)
		out.append(hb)
	return out
