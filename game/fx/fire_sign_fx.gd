class_name FireSignFx
extends Node3D
## The Fire sign's burst: a cone of fire thrown from the off hand. Embers
## leave on the cone at ~9 m/s, slowed by drag, and cool by Newton's law
## through the blackbody colours until the Draper point (no smoke; same
## physics as the 'Ifrit's fire, Fireball.ember_ramp); a light flash at the
## hand at the gas temperature.

static func spawn(parent: Node, origin: Vector3, dir: Vector3) -> FireSignFx:
	if Fx.unseen(parent):
		return null
	var f := FireSignFx.new()
	parent.add_child(f)
	f.global_position = origin
	if absf(dir.dot(Vector3.UP)) < 0.98:
		f.look_at(origin + dir, Vector3.UP)
	f._build()
	return f


func _build() -> void:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = JinnLook.glow_texture()
	q.material = m
	p.mesh = q
	p.one_shot = true
	p.explosiveness = 0.85
	p.amount = 140
	p.lifetime = 0.55
	p.direction = Vector3(0, 0, -1)          # local -Z = the cone axis
	p.spread = 25.0                           # half-angle of the 50 deg cone
	p.initial_velocity_min = 6.5
	p.initial_velocity_max = 10.0
	p.damping_min = 6.0
	p.damping_max = 9.0
	p.gravity = Vector3(0, 1.5, 0)            # buoyant gas
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.8
	p.color_ramp = Fireball.ember_ramp(2200.0, 0.55, 0.22)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = true
	add_child(p)
	var l := OmniLight3D.new()
	l.light_color = Blackbody.color(1900.0)
	l.light_energy = 3.0
	l.omni_range = 6.0
	l.omni_attenuation = 2.0
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.5)
	tw.tween_interval(0.3)
	tw.tween_callback(queue_free)
