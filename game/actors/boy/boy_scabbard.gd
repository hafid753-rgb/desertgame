class_name BoyScabbard
extends SkeletonModifier3D
## The scabbard hangs on its strap; it is not glued to his chest. The strap
## holds it behind the right shoulder and it lies on his back down to the left
## hip, so its line is the one from the shoulder that just touches the back
## (a stick laid on it), and not the tangent at the shoulder blades: a deep
## blow bends the chest far over the hips, and the scabbard used to stand out
## behind him like a tail.
##
## About that line it swings: a rod on a pivot,
##   d'' = K (t - d) - C (d' - t') - a_perp / L
## with t that line, a the pivot's acceleration (it lags when he starts,
## swings on when he stops, slaps back after a blow) and C the rub on the
## cloth, which moves with him. It cannot swing into his back, nor its tip
## into the sand.
## Last of the layers that shape him: it reads the pose the picture shows.

const HOLD := 0.10                       # m along it: where the strap holds it
const LIES: Array[float] = [0.24, 0.40, 0.56]      # ... and where it lies on the back; the last on the hip
const K := 105.0                         # 1/s2 (1.6 swings a second)
const C := 6.5                           # 1/s
const ROD := 0.70                        # m, the pivot to its centre of swing
const SWING := deg_to_rad(17.0)          # no farther from its line
const INTO := deg_to_rad(2.0)            # ... and hardly towards his back
const ACC_MAX := 45.0                    # m/s2
const HALF_WIDE := 0.034                 # m, the scabbard itself
const HALF_THICK := 0.011

var mount: Node3D                        # the scabbard, on the bone UpperChest
var robe: MeshInstance3D                 # his clothes: they give way under it (lies_on_cloth.gdshaderinc)
var blade: Node3D                        # the sword, while it is in it
var rest := Transform3D.IDENTITY         # its place on that bone when he stands
var tip := 1.16                          # m along it
## where it is on the bone now (the sword goes in and comes out here)
var place := Transform3D.IDENTITY
var angle := 0.0                         # tests: how far off its line (rad)

var _chest := -1
var _hips := -1
var _on: Array[int] = []                 # the bone under each point of LIES
var _at := PackedVector3Array()          # ... and where that is on it
var _back_c := Vector3.BACK              # backwards, on the bones UpperChest and Hips
var _back_h := Vector3.BACK
var _d := Vector3.ZERO                   # the way it points (world)
var _v := Vector3.ZERO
var _t := Vector3.ZERO
var _p := Vector3.INF
var _pv := Vector3.ZERO
var _a := Vector3.ZERO


func setup(scabbard: Node3D, at: Transform3D) -> void:
	mount = scabbard
	rest = at
	place = at
	mount.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF      # (placed picture by picture)
	var sk := get_skeleton()
	_chest = sk.find_bone("UpperChest")
	_hips = sk.find_bone("Hips")
	# (backwards is the way from the chest's joint to the scabbard, level)
	var behind := sk.get_bone_global_rest(_chest) * (rest * Vector3(0, LIES[1], 0)) - sk.get_bone_global_rest(_hips).origin
	behind = Vector3(0, 0, signf(behind.z))
	_back_c = sk.get_bone_global_rest(_chest).basis.inverse() * behind
	_back_h = sk.get_bone_global_rest(_hips).basis.inverse() * behind
	for y in LIES:
		var q := sk.get_bone_global_rest(_chest) * (rest * Vector3(0, y, 0))
		var under := _hips
		for n in ["Spine", "Chest", "UpperChest"]:
			var b := sk.find_bone(n)
			if y < LIES[-1] and b >= 0 and sk.get_bone_global_rest(b).origin.y < q.y:
				under = b
		_on.append(under)
		_at.append(sk.get_bone_global_rest(under).affine_inverse() * q)


## he was put somewhere else: no swing from that
func forget() -> void:
	_p = Vector3.INF


func _process_modification_with_delta(dt: float) -> void:
	if mount == null or dt <= 1e-5:
		return
	var sk := get_skeleton()
	var c := sk.get_bone_global_pose(_chest)
	var hold := rest * Vector3(0, HOLD, 0)
	var u := c * hold
	var xf := sk.get_global_transform_interpolated()
	var glued := (xf.basis * (c.basis * rest.basis.y)).normalized()
	var p := xf * u
	# a stick laid on his back: the line to the hip, out as far as what lies between
	var out := xf.basis * (c.basis * _back_c + sk.get_bone_global_pose(_hips).basis * _back_h)
	var t := (xf * (sk.get_bone_global_pose(_on[-1]) * _at[-1]) - p).normalized()
	out = (out - t * out.dot(t)).normalized()
	var up := 0.0
	for i in _on.size() - 1:
		var r := xf * (sk.get_bone_global_pose(_on[i]) * _at[i]) - p
		up = maxf(up, atan2(r.dot(out), maxf(r.dot(t), 0.02)))
	up = minf(up, 1.0)
	var chord := t
	t = chord * cos(up) + out * sin(up)
	out = out * cos(up) - chord * sin(up)
	if _p == Vector3.INF or _p.distance_to(p) > 1.5:
		_d = t
		_v = Vector3.ZERO
		_pv = Vector3.ZERO
		_a = Vector3.ZERO
	else:
		var pv := (p - _p) / dt
		_a = _a.lerp(((pv - _pv) / dt).limit_length(ACC_MAX), 1.0 - exp(-30.0 * dt))
		var tv := (t - _t) / dt
		_pv = pv
		var n := maxi(1, ceili(dt * 120.0))
		var h := dt / n
		for i in n:
			_v += ((t - _d) * K - (_v - tv) * C - (_a - _d * _a.dot(_d)) / ROD) * h
			_v -= _d * _v.dot(_d)
			_d = (_d + _v * h).normalized()
	_p = p
	_t = t
	# the back is in the way, and the strap ends the swing
	var off := (_d - t * _d.dot(t))
	var deep := off.dot(out)
	if deep < -sin(INTO):
		off -= out * (deep + sin(INTO))
		_v -= out * minf(_v.dot(out), 0.0)
	var far := off.length()
	if far > sin(SWING):
		var side := off / far
		off = side * sin(SWING)
		_v -= side * maxf(_v.dot(side), 0.0)
	_d = (t * sqrt(maxf(0.0, 1.0 - off.length_squared())) + off).normalized()
	angle = _d.angle_to(t)
	var turn := Quaternion(glued, _above(sk, p, _d))
	var b := xf.basis * c.basis
	place.basis = b.inverse() * Basis(turn) * b * rest.basis
	place.origin = hold - place.basis * Vector3(0, HOLD, 0)
	mount.transform = place
	if blade:
		blade.transform = place
	if robe:
		var on := robe.transform.affine_inverse() * c * place
		var from := on * Vector3(0, 0.04, 0)
		var along := on.basis.y.normalized()
		var away := on.basis.z.normalized()
		if away.dot(xf.basis.inverse() * out) < 0.0:
			away = -away
		robe.set_instance_shader_parameter(&"lies_from", Vector4(from.x, from.y, from.z, tip + 0.13))
		robe.set_instance_shader_parameter(&"lies_along", Vector4(along.x, along.y, along.z, HALF_WIDE + 0.004))
		robe.set_instance_shader_parameter(&"lies_out", Vector4(away.x, away.y, away.z, HALF_THICK))


## its tip rests on the sand, not in it
func _above(sk: Skeleton3D, p: Vector3, d: Vector3) -> Vector3:
	var end := p + d * (tip - HOLD)
	if end.y > sk.global_position.y + 0.35:
		return d
	var q := PhysicsRayQueryParameters3D.create(end + Vector3.UP * 1.0, end + Vector3.DOWN * 0.4, Combat.LAYER_WORLD)
	var hit := sk.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or end.y >= (hit["position"] as Vector3).y + 0.02:
		return d
	var rise := clampf(((hit["position"] as Vector3).y + 0.02 - p.y) / (tip - HOLD), -1.0, 1.0)
	var flat := Vector3(d.x, 0, d.z)
	return d if flat.length() < 1e-3 else flat.normalized() * sqrt(1.0 - rise * rise) + Vector3.UP * rise
