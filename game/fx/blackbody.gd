class_name Blackbody
extends RefCounted
## Colour of light from a body at temperature T (kelvin), from physics, not
## picked by eye: Planck's law B(lambda, T) integrated against the CIE 1931
## colour-matching functions (the multi-lobe Gaussian fit of Wyman, Sloan and
## Shirley 2013, JCGT 2(2)), XYZ -> linear sRGB (IEC 61966-2-1), normalised
## so the brightest channel is 1. 1500 K is ember red, 6500 K white, 15000 K
## blue-white: the owner's reference clip goes red -> white -> blue as the
## light builds, which is this curve.

const C2 := 1.4388e7          # hc/k in nm*K (second radiation constant)


static func planck(nm: float, t: float) -> float:
	return 1.0 / (pow(nm, 5.0) * (exp(C2 / (nm * t)) - 1.0))


static func _g(x: float, mu: float, s1: float, s2: float) -> float:
	var s := s1 if x < mu else s2
	var d := (x - mu) / s
	return exp(-0.5 * d * d)


## CIE 1931 2-degree observer (Wyman et al. multi-lobe fit), returns XYZ.
static func cie(nm: float) -> Vector3:
	var x := 1.056 * _g(nm, 599.8, 37.9, 31.0) + 0.362 * _g(nm, 442.0, 16.0, 26.7) - 0.065 * _g(nm, 501.1, 20.4, 26.2)
	var y := 0.821 * _g(nm, 568.8, 46.9, 40.5) + 0.286 * _g(nm, 530.9, 16.3, 31.1)
	var z := 1.217 * _g(nm, 437.0, 11.8, 36.0) + 0.681 * _g(nm, 459.0, 26.0, 13.8)
	return Vector3(x, y, z)


static func xyz_to_linear_srgb(c: Vector3) -> Vector3:
	return Vector3(
		3.2406 * c.x - 1.5372 * c.y - 0.4986 * c.z,
		-0.9689 * c.x + 1.8758 * c.y + 0.0415 * c.z,
		0.0557 * c.x - 0.2040 * c.y + 1.0570 * c.z)


## Linear-sRGB colour (max channel 1) of a blackbody at `t` kelvin. Asked for
## every picture (the blade's light), so the spectrum is added up only once for
## every step of 1.5 % in temperature and the colour read between two of them
## (off by less than 0.0005).
static func color(t: float) -> Color:
	t = clampf(t, 800.0, 40000.0)
	if _known.is_empty():
		_known.resize(STEPS + 2)
	var x := log(t / 800.0) / log(50.0) * STEPS
	var i := mini(int(x), STEPS)
	for k in [i, i + 1]:
		if _known[k] == null:
			_known[k] = _color(800.0 * pow(50.0, float(k) / STEPS))
	return (_known[i] as Color).lerp(_known[i + 1], x - i)


const STEPS := 256
static var _known := []


static func _color(t: float) -> Color:
	var acc := Vector3.ZERO
	var nm := 380.0
	while nm <= 780.0:
		acc += cie(nm) * planck(nm, t)
		nm += 5.0
	var rgb := xyz_to_linear_srgb(acc)
	rgb = Vector3(maxf(rgb.x, 0.0), maxf(rgb.y, 0.0), maxf(rgb.z, 0.0))
	var m := maxf(rgb.x, maxf(rgb.y, rgb.z))
	if m <= 0.0:
		return Color(1, 0, 0)
	rgb /= m
	return Color(rgb.x, rgb.y, rgb.z)


## Photopic luminance Y of a blackbody at `t` (relative units).
static func luminance(t: float) -> float:
	var y := 0.0
	var nm := 380.0
	while nm <= 780.0:
		y += cie(nm).y * planck(nm, t)
		nm += 5.0
	return y


static var _ramps := {}


## A float ramp texture over [t0, t1] K: rgb = blackbody colour x relative
## brightness, a = visibility. Brightness is luminance relative to `t_ref`
## raised to 0.35 (real luminance spans 10^4 over this range; the exponent
## is the display compression). Alpha follows the Draper point: below ~798 K
## a hot body gives no visible light, so smokeless fire simply ends there.
static func ramp_texture(t0: float, t1: float, t_ref: float, n: int = 128) -> ImageTexture:
	var key := "%d_%d_%d" % [t0, t1, t_ref]
	if _ramps.has(key):
		return _ramps[key]
	var img := Image.create(n, 1, false, Image.FORMAT_RGBAF)
	var yref := luminance(t_ref)
	for i in n:
		var t := lerpf(t0, t1, float(i) / float(n - 1))
		var c := color(t)
		var b := pow(luminance(t) / yref, 0.35)
		var a := smoothstep(798.0, 950.0, t)
		img.set_pixel(i, 0, Color(c.r * b, c.g * b, c.b * b, a))
	var tex := ImageTexture.create_from_image(img)
	_ramps[key] = tex
	return tex


## Newton cooling: temperature after `time` s from `t_start` toward `t_env`.
static func cooled(t_start: float, t_env: float, time: float, tau: float) -> float:
	return t_env + (t_start - t_env) * exp(-time / tau)
