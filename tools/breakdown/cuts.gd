extends RefCounted
## The cameras of the films (film.gd). The scene runs by itself; these are only
## where it is seen from. [beat, seconds after it, seconds long, camera]

const ALL := {
	# the whole of it as the player sees it
	"played": [["", 0.2, 62.0, {"cam": "game"}]],
	# seed=9 repair=34 (another run has its moments elsewhere)
	"trailer": [
		# four people, a broken pickup, the avenue
		["", 0.3, 3.6, {"cam": "at", "from": Vector3(10.4, 1.10, -27.7), "to": Vector3(8.9, 1.30, -26.5), "aim": [Vector3(1.8, 2.5, -20.5), Vector3(2.0, 2.0, -20.8)], "fov": [44.0, 41.0], "even": true}],
		["", 4.2, 2.8, {"cam": "at", "from": Vector3(5.95, 1.55, -23.55), "to": Vector3(5.70, 1.50, -23.35), "aim": [Vector3(4.00, 1.16, -21.3), Vector3(4.05, 1.24, -21.3)], "fov": 37.0}],
		["", 7.3, 1.8, {"cam": "at", "from": Vector3(-3.7, 1.35, -24.1), "to": Vector3(-3.5, 1.35, -23.9), "aim": Vector3(-2.6, 1.30, -20.6), "fov": 36.0}],
		["", 9.4, 2.0, {"cam": "at", "from": Vector3(-1.9, 1.35, -24.4), "to": Vector3(-1.6, 1.45, -24.6), "aim": Vector3(0.9, 2.20, -21.6), "fov": 32.0}],
		# they come
		["", 14.9, 2.8, {"cam": "at", "from": Vector3(13.6, 1.05, -21.7), "to": Vector3(13.9, 1.0, -21.7), "aim": Vector3(22.6, 1.02, -22.75), "fov": [23.0, 20.0]}],
		["", 19.5, 2.1, {"cam": "game"}],
		["", 24.8, 2.8, {"cam": "game"}],
		# upon them
		["", 26.7, 1.7, {"cam": "at", "from": Vector3(7.5, 1.45, -23.5), "to": Vector3(7.3, 1.45, -23.4), "aim": Vector3(4.6, 1.15, -20.8), "fov": 42.0}],
		["", 28.2, 3.4, {"cam": "game"}],
		["", 33.3, 1.7, {"cam": "at", "from": Vector3(-0.2, 1.5, -23.9), "to": Vector3(-0.4, 1.45, -23.7), "aim": Vector3(-3.7, 0.85, -20.8), "fov": 48.0}],
		# it runs
		["", 34.5, 2.6, {"cam": "at", "from": Vector3(6.6, 1.55, -24.2), "to": Vector3(6.3, 1.5, -24.4), "aim": Vector3(3.2, 1.10, -21.4), "fov": 45.0}],
		["", 37.5, 1.6, {"cam": "at", "from": Vector3(9.4, 1.3, -26.9), "to": Vector3(9.1, 1.3, -26.6), "aim": Vector3(2.6, 1.7, -20.6), "fov": 40.0}],
		# four others
		["", 40.7, 1.95, {"cam": "at", "from": Vector3(-8.6, 0.85, -34.4), "to": Vector3(-8.2, 0.9, -34.0), "aim": [Vector3(-14.2, 1.15, -41.0), Vector3(-12.6, 1.15, -39.2)], "fov": 42.0}],
		["", 42.9, 2.9, {"cam": "at", "on": "runner", "stiff": 7.0, "from": Vector3(-1.7, 1.95, -2.9), "to": Vector3(-1.4, 1.85, -2.6), "aim": Vector3(1.3, 1.1, 3.0), "fov": 52.0}],
		["", 44.4, 2.3, {"cam": "game"}],
		["", 46.7, 2.3, {"cam": "at", "from": Vector3(7.4, 1.4, -22.6), "to": Vector3(7.2, 1.35, -22.5), "aim": [Vector3(3.8, 1.15, -19.7), Vector3(4.0, 0.80, -19.6)], "fov": 43.0}],
		["", 46.9, 3.0, {"cam": "at", "from": Vector3(-1.4, 1.7, -26.4), "to": Vector3(-0.6, 1.65, -26.6), "aim": Vector3(1.5, 1.1, -21.7), "fov": 47.0}],
		["", 50.6, 2.0, {"cam": "game"}],
		# gone
		["", 52.9, 2.9, {"cam": "at", "from": Vector3(19.5, 0.62, -20.2), "to": Vector3(19.6, 0.65, -20.2), "aim": Vector3(0.2, 1.0, 0.0), "on": "truck", "fixed": true, "stiff": 30.0, "fov": [32.0, 58.0]}],
		["", 55.7, 2.4, {"cam": "at", "on": "truck", "turn": true, "stiff": 40.0, "from": Vector3(-6.8, 1.95, -1.0), "to": Vector3(-7.6, 1.85, -0.6), "aim": Vector3(-0.8, 1.35, 0.0), "fov": 44.0}],
		["", 56.3, 5.8, {"cam": "game"}],
	],
}
