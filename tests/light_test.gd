extends Node
## Light, fire and speed maths (sword light, fireballs, speed blur):
##   godot --headless --path . res://tests/light_test.tscn
var passed := 0
var failed := 0


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
		print("PASS ", label, "  (", detail, ")")
	else:
		failed += 1
		print("FAIL ", label, "  (", detail, ")")


func _ready() -> void:
	# Blackbody colours (Planck x CIE 1931 -> linear sRGB, max channel 1)
	var c15 := Blackbody.color(1500.0)
	var c65 := Blackbody.color(6500.0)
	var c16 := Blackbody.color(16000.0)
	_check("1500 K is ember red (no blue)", c15.r == 1.0 and c15.g < 0.3 and c15.b < 0.05, str(c15))
	_check("6500 K is close to white (D65)", c65.g > 0.9 and c65.b > 0.9, str(c65))
	_check("16000 K is blue-white", c16.b == 1.0 and c16.r < 0.6, str(c16))
	# Wien: the spectrum peaks at b/T; at 5800 K that is ~500 nm
	var best := 0.0
	var best_nm := 0.0
	for nm in range(300, 1200, 2):
		var b := Blackbody.planck(float(nm), 5800.0)
		if b > best:
			best = b
			best_nm = float(nm)
	_check("Planck peak follows Wien's law (5800 K -> ~500 nm)", absf(best_nm - 2.8978e6 / 5800.0) < 4.0, "%d nm" % best_nm)
	_check("luminance rises steeply with temperature", Blackbody.luminance(2000.0) > 20.0 * Blackbody.luminance(1000.0), "")
	_check("Newton cooling: one time constant leaves 1/e of the excess", absf(Blackbody.cooled(1300.0, 300.0, 0.5, 0.5) - (300.0 + 1000.0 / exp(1.0))) < 0.01, "")
	# Blade temperature: a boost starts from an ember and passes white
	# (~6500 K) within ~0.3 s, reaches blue-white by ~0.6 s
	var t := BoyModel.T_EMBER
	var hit_white := -1.0
	var tt := 0.0
	while tt < 1.0:
		t = BoyModel.blade_temp_step(t, BoyModel.T_BOOST, 1.0 / 60.0)
		tt += 1.0 / 60.0
		if hit_white < 0.0 and t >= 6500.0:
			hit_white = tt
	_check("boost: ember -> white in ~0.1 s (red flash, then the burst)", hit_white > 0.05 and hit_white < 0.2, "%.2f s" % hit_white)
	_check("boost: blue-white (>15000 K) by 0.6 s", BoyModel.blade_temp_step(BoyModel.T_EMBER, BoyModel.T_BOOST, 0.6) > 15000.0, "")
	var cool := BoyModel.blade_temp_step(BoyModel.T_BOOST, BoyModel.T_CRUISE, 0.6)
	_check("after the boost it cools with tau 0.6 s", absf(cool - (BoyModel.T_CRUISE + (BoyModel.T_BOOST - BoyModel.T_CRUISE) / exp(1.0))) < 1.0, "%.0f K" % cool)
	# Fireball: buoyant rise (Froude) and tail direction
	var u := Fireball.buoyant_rise(0.6)
	_check("hot gas rises at sqrt(g L dT/T) ~ 5.5 m/s", absf(u - sqrt(9.8 * 0.6 * (Fireball.T_GAS - Fireball.T_AIR) / Fireball.T_AIR)) < 1e-4 and u > 4.0 and u < 7.0, "%.2f m/s" % u)
	var td := Fireball.tail_dir(Vector3(0, 0, -Fireball.SPEED), 0.6)
	var ang := rad_to_deg(asin(td.y))
	_check("the flame streams back and up at atan(u/v)", td.z > 0.0 and absf(ang - rad_to_deg(atan(u / Fireball.SPEED))) < 0.01, "%.1f deg" % ang)
	var er := Fireball.ember_ramp(Fireball.T_GAS, 0.7, 0.3)
	_check("embers vanish below the Draper point (no smoke, no ash)", er.colors[er.colors.size() - 1].a < 0.05 and er.colors[0].a > 0.95, "")
	# Burst: Sedov-Taylor R ~ t^(2/5)
	var r1 := FireBurst.front_radius(FireBurst.LIFE * 0.1)
	var r2 := FireBurst.front_radius(FireBurst.LIFE * 0.2)
	_check("burst front grows as t^(2/5) (doubling t -> x1.32)", absf(r2 / r1 - pow(2.0, 0.4)) < 1e-4, "%.3f" % (r2 / r1))
	_check("burst reaches its full radius at LIFE", is_equal_approx(FireBurst.front_radius(FireBurst.LIFE), FireBurst.R_MAX), "")
	# Speed blur: exposure, fps-independent blur length
	var sb := SpeedBlur.new()
	sb.set_speed(1.0, 60.0)
	var len60 := 0.01 * sb.exposure * sb.fps     # a motion of 0.01 uv per frame at 60 fps
	sb.set_speed(1.0, 30.0)
	var len30 := 0.02 * sb.exposure * sb.fps     # the same motion is 0.02 uv per frame at 30 fps
	_check("blur length is the same at 30 and 60 fps (a shutter, not a frame smear)", is_equal_approx(len60, len30), "%.4f uv" % len60)
	sb.set_speed(0.0, 60.0)
	_check("no blur when walking or fighting", sb.exposure == 0.0 and sb.aberration == 0.0, "")
	print("\n%d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)
