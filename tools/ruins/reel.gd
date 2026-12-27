extends RefCounted
## The shots of the film of the ruined city (film.gd, shot=<name>; joined by
## cut.py in this order). "say": what is written over each piece of a shot;
## "hear": a piece's sound is taken from so many seconds later (the wind
## begins from nothing at the start of a run); "alone": not one of that film's
## shots but a film by itself (cut.py <folder> <out> play): the game from the
## player's own camera, turned as a hand turns it.
const SHOTS := {
	"front": {
		"fly": "600,47,-600,40,2,-40,52,0/490,38,-490,20,2,-20,54,3.1/370,30,-370,-40,1,40,57,6.5",
		"seed": "7", "clean": "1", "rec": "0.2:6.7", "beat": "0.9",
		"say": "What is left of Nouakchott",
	},
	"marsh": {
		"fly": "-119,1.9,221,-88,3.2,268,58,0/-104,2.4,243,-84,3.6,270,60,3.6/-104,2.4,243,-84,3.6,270,60,3.7/-238,3.2,292,-298,7,352,62,9.9/-238,3.2,292,-298,7,352,62,10/-256,4.2,305,-304,7.5,372,60,13.4/-256,4.2,305,-304,7.5,372,60,13.5",
		"seed": "7", "clean": "1", "rec": "0.2:3.3+10.2:13.3", "beat": "0.5", "hear": "3.0",
		"say": "The marsh has taken the west|and the stadium",
	},
	"wade": {
		"at": "-93,111", "yaw": "137", "seed": "7", "clean": "1",
		"do": "wait:1.2,run:-103:121,run:-118:136", "rec": "2.8:6.6",
	},
	"street": {
		"at": "152,273.5", "yaw": "92", "seed": "7", "clean": "1",
		"do": "wait:1.5,run:143:275,run:128:270.5,run:112:269", "rec": "3.2:7.6",
	},
	"house": {
		"at": "41.6,64.9", "yaw": "-114", "seed": "26",
		"do": "wait:1.6,go:43.9:66.05,use,way:51.6:0.7:66.2,turn:50.14:66.0:-20,wait:0.1,use,turn:50.5:64.8:-12,wait:0.1,use,wait:0.1,use,wait:1.0",
		"rec": "2.2:7.6+11.0:13.2+15.1:18.5",
		"say": "57 houses can be entered|What lies in them …|",
	},
	"again": {
		"at": "41.6,64.9", "yaw": "-114", "seed": "45",
		"do": "wait:1.6,go:43.9:66.05,use,way:51.6:0.7:66.2,turn:50.14:66.0:-20,wait:2.5",
		"rec": "10.7:12.4", "say": "… changes every game",
	},
	"third": {
		"at": "41.6,64.9", "yaw": "-114", "seed": "50",
		"do": "wait:1.6,go:43.9:66.05,use,way:51.6:0.7:66.2,turn:50.14:66.0:-20,wait:2.5",
		"rec": "10.7:12.4", "say": "… changes every game",
	},
	"dead": {
		"at": "41.0,64.6", "yaw": "-114", "seed": "7", "dead": "62.6:72.1:worker:253:0.75,60.6:71.2:elder:250:0.75",
		"do": "wait:1.0,way:48.6:0.7:67.7,call,turn:60:71.45:-4,aim:2.3:dead,shoot:3.2:dead,wait:1.4",
		"rec": "5.0:9.53", "say": "Some of them are not empty", "beat": "0.8",
	},
	"up": {
		"at": "41.0,64.6", "yaw": "-114", "seed": "7", "clean": "1",
		"do": "wait:1.0,way:55.0:3.9:68.3,way:49.2:3.9:70.4,way:46.4:3.9:71.4,turn:20:20:3,wait:3",
		"rec": "12.2:14.0+23.8:27.1",
	},
	"dune": {
		"at": "452,-37", "yaw": "78", "seed": "7", "clean": "1",
		"do": "wait:1.0,run:421.6:-30.4:-7,look:86:-9:4.0", "rec": "6.2:11.8", "beat": "0.7",
		"say": "Beyond the last houses there are only dunes",
	},
	"play": {
		"alone": "1", "at": "37.2,47.5", "yaw": "178", "seed": "26", "hand": "1",
		"dead": "39.8:72:worker:0,34.6:77:guard:0",
		"do": "wait:0.5,run:37.3:50.5,call,run:37.4:56.5,shoot:5:dead,raise:27.0:59.5:herder:90,shoot:4:dead:0.3:-0.7,sprint:43.3:64.2,go:43.9:66.05,use,way:48.6:0.7:67.7,raise:63.5:72.7:elder:250:0.75,turn:60:71.45:-3,aim:1.9:dead,shoot:4:dead,wait:0.4,reload,go:52.6:69.0,wait:0.8",
		"rec": "0.2:20.0", "beat": "0.8",
	},
}
