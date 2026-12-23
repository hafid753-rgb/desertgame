class_name FilmWind
## The film's wind (tz/src/garment_sim.py): from the north-east, towards his left and back. t: seconds of the film.

const WAY := Vector3(0.82626201, 0.55420013, 0.10076366)
const BLOWS := [[-5.0, 0.0], [-1.6, 0.0], [-0.5, 0.7], [0.0, 0.8], [9.5, 0.9], [10.3, 1.5], [12.0, 1.0], [13.5, 0.9], [17.0, 1.2], [18.6, 1.5], [19.6, 2.1], [21.0, 2.0], [22.0, 3.4], [22.9, 2.7], [23.8, 3.5], [25.5, 3.0]]
const LIFTS := [[-0.9, 0.0], [-0.3, 4.2], [3.0, 3.6], [9.5, 3.6], [11.5, 4.4], [13.5, 3.8], [15.5, 4.0], [18.0, 2.8], [20.0, 2.0], [25.5, 1.5]]


static func keys(t: float, k: Array) -> float:
	if t <= k[0][0]:
		return k[0][1]
	for i in k.size() - 1:
		if t < k[i + 1][0]:
			var x: float = (t - k[i][0]) / (k[i + 1][0] - k[i][0])
			return lerpf(k[i][1], k[i + 1][1], x)
	return k[-1][1]


static func sway(t: float) -> float:
	return 1.0 + 0.16 * sin(t * 1.3) + 0.10 * sin(t * 3.1 + 1.0)


static func sway_gauze(t: float) -> float:
	return 1.0 + 0.22 * sin(t * 2.1 + 0.4) + 0.14 * sin(t * 4.7)


static func at(t: float) -> Vector3:
	return WAY * (keys(t, BLOWS) * sway(t))


## the breeze that carries the scarf's loose end
static func gauze(t: float) -> float:
	return keys(t, LIFTS) * sway_gauze(t)
