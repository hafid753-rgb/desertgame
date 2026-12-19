extends Node3D
## Local metres. +Z runs from Avenue Moktar Ould Daddah into the hotel.
## Build visual batches once. Only structural surfaces enter the ledge queries.
const STONE := Color("dccbb0")
const SOOT := Color("393534")
const COPPER := Color("985839")
const BRASS := Color("ca9851")
const GLASS := Color("275367")
const IRON := Color("453e38")
const DUST := Color("c9955f")
const CHAR := Color("201f20")
const LEVEL := 3.8
const PORCH := 4.4
const ROOF := 27.2
var rng := RandomNumberGenerator.new()
var batches := {}
var shell := PackedVector3Array()
var cover := StaticBody3D.new()
var structure := StaticBody3D.new()
var route: Array[Vector3] = []

func build() -> void:
	rng.seed = 180810
	cover.name = "StreetCover"
	structure.name = "HotelAndDistrict"
	add_child(cover)
	add_child(structure)
	_hotel()
	_service_access()
	_street()
	_district()
	_ruin()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(shell)
	_collision(structure, shape, Vector3.ZERO)
	shell.clear()
	var grit := NoiseTexture2D.new()
	var noise := FastNoiseLite.new()
	noise.frequency = 0.046
	noise.fractal_octaves = 5
	grit.noise = noise
	grit.seamless = true
	for key in batches:
		var mi := MeshInstance3D.new()
		mi.name = key
		mi.mesh = batches[key].commit()
		if key in ["Plaster","Asphalt","Steel"]:
			var weather := ShaderMaterial.new()
			weather.shader = preload("res://game/shooter/zeina_weather.gdshader")
			weather.set_shader_parameter("grit",grit)
			weather.set_shader_parameter("aggregate",preload("res://game/art/third_party/pbr/clay_plaster_diff_2k.jpg"))
			weather.set_shader_parameter("metal",key=="Steel")
			weather.set_shader_parameter("asphalt",key=="Asphalt")
			mi.material_override = weather
			add_child(mi)
			continue
		var mat := StandardMaterial3D.new()
		if key == "Sand":
			mat = PbrMaterials.sand()
		elif key == "Glazing":
			mat.metallic = 0.58
			mat.roughness = 0.24
		elif key == "Rail":
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(0.68,0.86,0.87,0.55)
			mat.roughness = 0.36
		elif key == "Light":
			mat.emission_enabled = true
			mat.emission = Color("ffb751")
			mat.emission_energy_multiplier = 1.4
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
		add_child(mi)
	batches.clear()

func _collision(parent: StaticBody3D, shape: Shape3D, p: Vector3, yaw := 0.0) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = p
	cs.rotation.y = yaw
	parent.add_child(cs)

func _tri(a: Vector3, b: Vector3, c: Vector3, tint: Color, key := "Plaster", solid := false) -> void:
	var n := (c-a).cross(b-a)
	if n.length_squared() < 0.000000001:
		return
	if not batches.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		batches[key] = st
	var s: SurfaceTool = batches[key]
	s.set_normal(n.normalized())
	s.set_color(tint)
	for v in [a,b,c]:
		s.add_vertex(v)
		if solid:
			shell.append(v)

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,col: Color,key := "Plaster",solid := false) -> void:
	_tri(a,b,c,col,key,solid)
	_tri(a,c,d,col,key,solid)

func _panel(a: Vector3,b: Vector3,h: float,col: Color,key := "Plaster",solid := false) -> void:
	var u := Vector3.UP*h
	_quad(a,b,b+u,a+u,col,key,solid)

func _box(p: Vector3,size: Vector3,col: Color,physical := false,yaw := 0.0,key := "Plaster",street := false) -> void:
	var dx := Vector3.RIGHT.rotated(Vector3.UP,yaw)*size.x*0.5
	var dz := Vector3.BACK.rotated(Vector3.UP,yaw)*size.z*0.5
	var u := Vector3.UP*size.y
	var a := p-u*0.5
	var v := [a-dx-dz,a+dx-dz,a+dx+dz,a-dx+dz]
	for i in 4:
		_panel(v[i],v[(i+1)%4],size.y,col,key)
	_quad(v[0]+u,v[1]+u,v[2]+u,v[3]+u,col,key)
	_quad(v[3],v[2],v[1],v[0],col,key)
	if physical:
		var sh := BoxShape3D.new()
		sh.size = size
		_collision(cover if street else structure,sh,p,yaw)

func _rod(a: Vector3,b: Vector3,r: float,col: Color,sides := 7,tip := -1.0) -> void:
	var axis := (b-a).normalized()
	var v := axis.cross(Vector3.UP if absf(axis.y)<0.98 else Vector3.RIGHT).normalized()
	for i in sides:
		var l := v.rotated(axis,TAU*i/sides)
		var k := v.rotated(axis,TAU*(i+1)/sides)
		var t := r if tip < 0 else tip
		_quad(a+l*r,a+k*r,b+k*t,b+l*t,col,"Steel")

func _label(p: Vector3, words: String, scale_m: float, col: Color, yaw := PI) -> void:
	var l := Label3D.new()
	l.text = words
	l.pixel_size = scale_m/100.0
	l.font_size = 100
	l.outline_size = 0
	l.modulate = col
	l.position = p
	l.rotation.y = yaw
	add_child(l)

# Recessed centre, projecting east/west lobes and rounded returns.
func _outline(inset: float, podium := false) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var w := 30.0 if podium else 27.0
	var r := 7.6-inset
	for i in range(-16,17):
		var x := i*(w-7.6)/16.0
		var dip := 0.0 if podium else 4.3*exp(-x*x/33.0)
		pts.append(Vector2(x,inset+dip))
	for corner in 4:
		var cx := (w-7.6)*(1 if corner<2 else -1)
		var cz := 7.6 if corner==0 or corner==3 else 14.4
		for j in range(0 if corner!=0 else 1,12 if corner==3 else 13):
			var t := (corner-1)*PI/2.0+j*PI/24.0
			pts.append(Vector2(cx,cz)+Vector2(cos(t),sin(t))*r)
	return pts

func _pt(p: Vector2,y: float) -> Vector3:
	return Vector3(p.x,y,p.y)

func _deck(y: float, podium := false) -> void:
	var pts := _outline(0,podium)
	var idx := Geometry2D.triangulate_polygon(pts)
	for i in range(0,idx.size(),3):
		var a := _pt(pts[idx[i]],y)
		var b := _pt(pts[idx[i+1]],y)
		var c := _pt(pts[idx[i+2]],y)
		_tri(a,b,c,STONE,"Plaster",true)
		var down := Vector3.DOWN*0.43
		_tri(c+down,b+down,a+down,STONE.darkened(0.28),"Plaster",true)
	for i in pts.size():
		var a := _pt(pts[i-1],y)
		var b := _pt(pts[i],y)
		var out := Vector3.UP.cross(b-a).normalized()
		var burn := _burn((a+b)*0.5)
		_panel(a-Vector3.UP*0.43,b-Vector3.UP*0.43,0.43,STONE.lerp(SOOT,burn),"Plaster",true)
		var lip := out*0.02-Vector3.UP*0.32
		_panel(a+lip,b+lip,0.055,BRASS,"Light" if burn<0.1 and rng.randf()<0.24 else "Steel")
		# Service landings at rear and collapsed front rail sections.
		if (a.z>21.9 and b.z>21.9) or (podium and absf(a.x)<12) or burn>0.55:
			continue
		var high := 0.99 if y<ROOF-0.01 else 0.56
		var color := GLASS.lerp(STONE,0.24) if y<ROOF-0.01 else STONE
		var broken := rng.randf()<0.22
		if broken and y<ROOF-0.01:
			_tri(a,b,a+Vector3.UP*high*rng.randf_range(0.1,0.85),color,"Glazing")
			continue
		_panel(a,b,high,color,"Rail" if y<ROOF-0.01 else "Plaster",true)
		_rod(a,a+Vector3.UP*high,0.018,IRON,4)
		_rod(a+Vector3.UP*high,b+Vector3.UP*high,0.027,IRON,5)

func _burn(p: Vector3) -> float:
	var d := Vector2((p.x+14.0)*0.72,p.y-15.5).length()
	return clampf(1.25-d/5.6,0,1) if p.z<7 else 0.0

func _rooms(y: float) -> void:
	var pts := _outline(2.35)
	for i in pts.size():
		var a := _pt(pts[i-1],y)
		var b := _pt(pts[i],y)
		var out := Vector3.UP.cross(b-a).normalized()
		var count := maxi(1,roundi(a.distance_to(b)/1.15))
		for j in count:
			var l := a.lerp(b,float(j)/count)
			var r := a.lerp(b,float(j+1)/count)
			var burn := _burn(l)
			var bay := (i+j)%4
			if bay==1 or bay==2:
				_panel(l,r,3.39,CHAR,"Steel",true)
				if rng.randf()>0.12+burn:
					_panel(l+out*0.035,r+out*0.035,2.74,GLASS.lerp(CHAR,rng.randf()*0.7),"Glazing")
				else:
					_tri(l+out*0.04,r+out*0.04,l+out*0.04+Vector3.UP*rng.randf_range(0.1,1.5),GLASS,"Glazing")
				_rod(l+out*0.06,l+out*0.06+Vector3.UP*2.8,0.043,IRON)
				_panel(l+Vector3.UP*2.8,r+Vector3.UP*2.8,0.59,SOOT)
			else:
				_panel(l,r,3.39,Color("625654").lerp(CHAR,burn),"Plaster",true)
				if bay==0:
					for k in 7:
						var p := l.lerp(r,k/7.0)+out*0.1
						_rod(p,p+Vector3.UP*(3.36-burn*rng.randf()*2),0.064,COPPER.lerp(CHAR,burn),5)

func _hotel() -> void:
	_deck(PORCH,true)
	for i in 6:
		var y := PORCH+LEVEL*(i+1)
		_deck(y)
		if i<5:
			_rooms(y)
	# Recessed restaurant, terrace columns, open ground-floor arcade and lobby.
	_box(Vector3(0,6.09,12),Vector3(44,3.37,13),SOOT,true)
	for x in range(-24,25,4):
		for z in [3.9,17.8]:
			_box(Vector3(x,3.89,z),Vector3(0.45,7.78,0.45),IRON,true)
			for i in 4:
				_rod(Vector3(x-0.18+i*0.12,0,z-0.24),Vector3(x-0.18+i*0.12,7.76,z-0.24),0.035,COPPER)
		if abs(x)>4:
			_box(Vector3(x,1.98,4),Vector3(3.96,3.96,0.19),GLASS.darkened(0.4),true,0,"Glazing")
		if abs(x)<23:
			_box(Vector3(x,6.0,5.4),Vector3(3.89,2.95,0.09),GLASS,true,0,"Glazing")
	for x in [-26,26]:
		_box(Vector3(x,1.98,11),Vector3(0.32,3.96,14.3),SOOT,true)
		_box(Vector3(x,1.98,19),Vector3(5,3.96,0.32),SOOT,true)
	for x in [-14,14]:
		_box(Vector3(x,1.98,19),Vector3(22,3.96,0.35),SOOT,true)
		_box(Vector3(x,1.98,12),Vector3(1,3.96,11),STONE,true)
	_box(Vector3(0,1.94,15),Vector3(9,3.88,0.48),IRON,true)
	_label(Vector3(0,2.36,14.72),"F A S Q",0.75,BRASS)
	_box(Vector3(0,0.55,12),Vector3(7,1.1,1.15),SOOT,true,0,"Plaster",true)
	for i in 60:
		_box(Vector3(-3.45+0.117*i,0.52,11.39),Vector3(0.055,1.03,0.06),BRASS,false,0,"Steel")
	for i in 31:
		var t := i*2.4
		var p := Vector3(sin(t),0,cos(t))*sqrt(i*0.18)+Vector3(0,3.9,8)
		var q := p-Vector3.UP*rng.randf_range(0.25,1.12)
		_rod(p,q,0.012,BRASS)
		_box(q,Vector3(0.15,0.22,0.15),BRASS,false,t,"Light" if i%5==0 else "Steel")
	for i in 32:
		_box(Vector3((i-16)*0.19,3.87,9),Vector3(0.095,0.12,17),COPPER,false,0,"Steel")
	# Porte cochere, illuminated reveal and freestanding hotel totem.
	_box(Vector3(0,4.24,0),Vector3(14,0.32,8),SOOT,true)
	for x in [-6.6,6.6]:
		_box(Vector3(x,2.04,-3.6),Vector3(0.33,4.08,0.33),BRASS,true,0,"Steel")
	_box(Vector3(0,4.18,-4.03),Vector3(14,0.07,0.07),STONE,false,0,"Light")
	_box(Vector3(-5.6,1.92,-3.9),Vector3(1.75,3.84,0.54),CHAR,true)
	_label(Vector3(-5.6,2.66,-4.19),"✦\nF A S Q\n· · · · ·",0.29,BRASS)
	_label(Vector3(-5.6,1.51,-4.19),"H O T E L\n&\nR E S O R T S",0.16,STONE)
	for x in [-11,11]:
		for i in 3:
			var p := Vector3(x+signi(x)*i*1.4,0,-3.4)
			_rod(p,p+Vector3.UP*5.6,0.045,BRASS)
			for j in 6:
				var a := p+Vector3(0.09*sin(j),5.48-j*0.39,0.13*cos(j))
				var b := p+Vector3(0.09*sin(j+1),5.09-j*0.39,0.13*cos(j+1))
				_quad(a,b,b+Vector3(0.8,-0.22,0.18),a+Vector3(0.87,-0.17,0.22),Color("85342c") if j in [0,5] else Color("215447"),"Fabric")
	# Rooftop mechanical plant, ducts and louvres.
	for x in [-15,-8,9,15]:
		_box(Vector3(x,ROOF+0.75,10),Vector3(4,1.5,3),SOOT,true)
		for j in 11:
			_box(Vector3(x,ROOF+0.12+j*0.12,8.45),Vector3(3.8,0.052,0.17),STONE,false,0,"Steel")
		_rod(Vector3(x,ROOF+0.4,10),Vector3(x,ROOF+0.4,16),0.35,IRON,14)

func _service_access() -> void:
	# Two-stage entrance climb. A clear run up the rear maintenance scaffold
	# offers another route, with a crossover onto every gallery.
	# Abandoned valet kiosk. Keep the grab strip across its fascia clear.
	_box(Vector3(4,0.49,-5.25),Vector3(3.4,0.98,2.5),SOOT,true,0,"Plaster",true)
	_box(Vector3(4,1.05,-5.25),Vector3(3.52,0.14,2.55),STONE,true)
	_box(Vector3(4,2.09,-5.25),Vector3(3.4,0.22,2.5),IRON,true)
	for x in [2.47,5.53]:
		for z in [-6.3,-4.2]:
			_box(Vector3(x,1.55,z),Vector3(0.13,0.86,0.13),COPPER,true)
		_box(Vector3(x,1.55,-5.25),Vector3(0.07,0.86,2.02),GLASS,true,0,"Glazing")
	_label(Vector3(4,2.09,-6.52),"F A S Q    /    V A L E T",0.14,BRASS)
	for i in 14:
		_box(Vector3(2.45+i*0.235,0.49,-6.52),Vector3(0.078,0.98,0.08),COPPER,false,0,"Steel")
	for i in 14:
		var x := -25.25+3.5*i
		var y := 2.2*(i+1) if i<2 else PORCH+(i-1)*1.9
		route.append(Vector3(x-1.75,y,24))
		_box(Vector3(x,y-0.19,24),Vector3(3.5,0.38,4),IRON,true,0,"Steel")
		for k in 9:
			_box(Vector3(x,y-0.023,22.22+k*0.44),Vector3(3.49,0.05,0.416),COPPER.lightened(rng.randf()*0.18),false,0,"Steel")
		for z in [22.16,25.85]:
			for side in [-1,1]:
				var p := Vector3(x+side*1.57,0,z)
				_rod(p,p+Vector3.UP*(y-0.33),0.081,IRON)
			for h in range(0,int(y)-2,3):
				var p := Vector3(x-1.57,h,z)
				_rod(p,p+Vector3(3.14,2.7,0),0.053,COPPER)
				_rod(p+Vector3.UP*2.7,p+Vector3(3.14,0,0),0.048,IRON)
	# Close off the braced undercroft without introducing false handholds.
	for z in [22.16,25.85]:
		for p in route:
			_panel(Vector3(p.x,0,z),Vector3(p.x+3.5,0,z),minf(2.7,p.y-0.38),Color("645445"),"Fabric",true)


func _palm(p: Vector3,h: float) -> void:
	var lean := Vector3(rng.randf_range(-1.1,1.1),0,0.48)
	var top := p+Vector3.UP*h+lean
	for i in 18:
		var a := p.lerp(top,i/18.0)
		var b := p.lerp(top,(i+1)/18.0)
		_rod(a,b,0.19+0.08*i/18.0,Color("70503a").lightened(rng.randf()*0.15),9,0.16)
	var sh := CylinderShape3D.new()
	sh.height = h
	sh.radius = 0.21
	_collision(structure,sh,p.lerp(top,0.5))
	for i in 28:
		var dir := Vector3.RIGHT.rotated(Vector3.UP,i*2.4)
		var side := dir.cross(Vector3.UP)
		var dead := i<10
		var col := Color("875834") if dead else Color("696038").darkened(rng.randf()*0.55)
		var rise := rng.randf_range(-1.8,-0.4) if dead else rng.randf_range(1.9,5.7)
		var reach := rng.randf_range(0.4,1.15) if dead else rng.randf_range(2.3,3.9)
		var prev := top
		for j in range(1,15):
			var t := j/14.0
			var next := top+dir*reach*t+Vector3.UP*(rise*t-3.6*t*t)
			_rod(prev,next,0.035*(1.1-t),col,3)
			for s in [-1,1]:
				var tip: Vector3 = next+(side*s+dir*0.55-Vector3.UP*rng.randf_range(0.6,1.3))*sin(t*PI)*0.68
				_tri(prev,next,tip,col.lightened(rng.randf()*0.14),"Fabric")
			prev = next

func _drift(p: Vector3,rx: float,rz: float,h: float) -> void:
	var prev := PackedVector3Array()
	for j in 7:
		var ring := PackedVector3Array()
		for i in 25:
			var a := i*TAU/24
			var t := j/6.0
			var r := t*(1.0+0.18*sin(3*a+p.x)+0.1*cos(7*a+p.z))
			ring.append(p+Vector3(rx*(cos(a)*r+0.33*(1-t)),h*(1-smoothstep(0.0,1.0,t))-0.025,rz*r*sin(a)))
			if j>0 and i>0:
				_quad(prev[i-1],prev[i],ring[i],ring[i-1],Color("d5d7ce").darkened(0.18*t*t),"Sand",h>0.18)
		prev = ring

func _wreck(p: Vector3,yaw: float) -> void:
	var f := Vector3.RIGHT.rotated(Vector3.UP,yaw)
	var side := Vector3.BACK.rotated(Vector3.UP,yaw)
	_box(p+Vector3.UP*0.58,Vector3(4.5,0.65,1.88),Color("633d2a"),true,yaw,"Steel",true)
	_box(p+Vector3.UP*1.52,Vector3(2.16,0.12,1.74),SOOT,false,yaw,"Steel")
	for s in [-1,1]:
		for e in [-1,1]:
			var a: Vector3 = p+f*1.42*e+side*s*0.9
			_rod(a+Vector3.UP*0.34,a+Vector3.UP*0.34+side*s*0.16,0.34,CHAR,14)
			var hub: Vector3 = a+Vector3.UP*0.34+side*s*0.163
			for k in 16:
				var u := f*cos(TAU*k/16)+Vector3.UP*sin(TAU*k/16)
				var v := f*cos(TAU*(k+1)/16)+Vector3.UP*sin(TAU*(k+1)/16)
				_tri(hub,hub+u*0.34,hub+v*0.34,CHAR,"Steel")
				_tri(hub+side*s*0.004,hub+u*0.2,hub+v*0.2,IRON,"Steel")
			_rod(a+Vector3.UP*0.91,p+f*1.06*e+side*s*0.84+Vector3.UP*1.5,0.054,IRON)
			_box(p+f*2.26*e+side*s*0.59+Vector3.UP*0.68,Vector3(0.05,0.19,0.4),CHAR,false,yaw,"Steel")
		_box(p+f*2.27*s+Vector3.UP*0.37,Vector3(0.13,0.18,1.89),IRON,false,yaw,"Steel")
		_rod(p+side*s*0.9+Vector3.UP*0.85,p+side*s*0.84+Vector3.UP*1.5,0.066,CHAR)
	_drift(p+side,3.7,1.7,0.43)

func _street() -> void:
	_box(Vector3(0,-0.105,-21),Vector3(314,0.22,16),Color("554e49"),false,0,"Asphalt")
	_box(Vector3(0,-0.09,-6),Vector3(90,0.2,13.9),Color("a99177"))
	_box(Vector3(0,-0.097,11),Vector3(51,0.22,22),Color("907f70"))
	for i in range(-42,43):
		for z in [-13,-29]:
			_box(Vector3(i*2,0.067,z),Vector3(1.98,0.14,0.28),STONE if i%2 else SOOT)
		if rng.randf()>0.28:
			_box(Vector3(i*3.6,0.011,-21),Vector3(2.12,0.01,0.105),Color("ccaa69"))
	for i in [-42,-29,-19,16,25,38,52]:
		_palm(Vector3(i,0,-10.7),rng.randf_range(5.2,10.0))
		_drift(Vector3(i,0,-10.6),4.7,2.3,0.64)
	for i in [-36,-13,10,33,56]:
		var p := Vector3(i,0,-29.4)
		var a := p+Vector3(0,7,0)
		if i==10:
			a += Vector3(-2,-1.2,1)
		_rod(p,a,0.109,IRON,9,0.061)
		_rod(a,a+Vector3(0,0.65,2.2),0.052,IRON)
		_box(a+Vector3(0,0.65,2.2),Vector3(0.34,0.15,0.9),SOOT)
	for data in [[-22,-17,0.35],[12,-24,-0.44],[29,-20,0.8],[-6,-33,0.19],[-36,-24,0.1]]:
		_wreck(Vector3(data[0],0,data[1]),data[2])
	for i in [-28,-9,7,21,34]:
		_box(Vector3(i,0.53,-11),Vector3(4.2,1.06,0.86),STONE,true,0,"Plaster",true)
		_box(Vector3(i,1.04,-11),Vector3(4.21,0.04,0.75),SOOT)
		for j in 12:
			var a := Vector3(i+rng.randf_range(-1.8,1.8),1.06,-11)
			_tri(a,a+Vector3.RIGHT*0.15,a+Vector3(rng.randf()-0.5,rng.randf()*0.75,0.18),Color("796236"),"Fabric")
	for i in 33:
		var p := Vector3(rng.randf_range(-62,62),0,rng.randf_range(-39,-12))
		_drift(p,rng.randf_range(2,7),rng.randf_range(0.7,2),rng.randf_range(0.1,0.46))
	for i in 1150:
		var p := Vector3(rng.randf_range(-48,48),0.025,rng.randf_range(-36,1))
		if i<560:
			p = Vector3(rng.randfn(-14,4),0.025,rng.randfn(-1.9,2))
		var r := rng.randf_range(0.035,0.33)
		var a := p+Vector3.RIGHT*r
		var b := p+Vector3.BACK*r*0.76
		var c := p+Vector3.UP*r*rng.randf_range(0.18,0.85)
		var col := STONE.lerp(SOOT,rng.randf())
		_tri(p,a,c,col)
		_tri(p,c,b,col)
		_tri(a,b,c,col)
	# Exposed strands and a collapsed strip of concrete under the burn scar.
	for i in 18:
		var p := Vector3(-16+rng.randf()*4,15.4,-0.08)
		_rod(p,p+Vector3(rng.randf()-0.5,-rng.randf_range(0.5,3),-0.28),0.023,IRON)
	for i in 10:
		var a := Vector3(-19+i*0.6,0,-2.7)
		_box(a+Vector3.UP*0.32,Vector3(1.4,0.65,0.65),SOOT,false,rng.randf()*PI)

func _district() -> void:
	# Stucco compounds, arched loggias and shuttered ground-floor shops.
	for z in [-42,40]:
		for i in range(-6,7):
			var x := i*15.0
			if i in [-3,3]:
				continue
			var h := rng.randi_range(1,4)*3.3
			var front: float = z-signi(z)*rng.randf_range(0,2.8)
			var s := -signi(z)
			var col := STONE.lerp(COPPER,rng.randf()*0.59)
			var p := Vector3(x,0,front)
			_box(p+Vector3(0,h/2,-s*6),Vector3(14.8,h,12),col,true)
			_box(p+Vector3(0,h,-s*6),Vector3(15,0.25,12.7),STONE,true)
			_rod(p+Vector3(3,h,-s*3),p+Vector3(3,h+1.8,-s*3),0.91,SOOT,16)
			for j in range(-2,3):
				var q := p+Vector3(j*2.8,0,s*0.06)
				_box(q+Vector3.UP*1.36,Vector3(2.51,2.72,0.085),IRON)
				for k in 12:
					_box(q+Vector3(0,k*0.21,s*0.08),Vector3(2.5,0.045,0.08),SOOT,false,0,"Steel")
				for level in range(1,roundi(h/3.3)):
					var base := q+Vector3.UP*(level*3.3+0.53)
					_panel(base-Vector3.RIGHT*0.84,base+Vector3.RIGHT*0.84,1.43,CHAR,"Steel")
					var center := base+Vector3.UP*1.43
					for k in 12:
						var a := center+Vector3.RIGHT.rotated(Vector3.BACK,k*PI/12)*0.84
						var b := center+Vector3.RIGHT.rotated(Vector3.BACK,(k+1)*PI/12)*0.84
						_tri(a,b,center,CHAR,"Steel")
						_rod(a,b,0.076,STONE,4)
					_box(base,Vector3(2,0.15,0.41),STONE)
			_box(p+Vector3(0,3,s*0.55),Vector3(14.72,0.29,1.85),col.darkened(0.28),true)
			if s==1:
				_label(p+Vector3(0,2.98,1.52),["PHARMACIE","مخبز","ALIMENTATION","صيدلية"][posmod(i,4)],0.26,STONE,0)
	for s in [-1,1]:
		for i in 8:
			var p := Vector3(s*57,0,5+i*4)
			_box(p+Vector3.UP*1.1,Vector3(0.54,2.2,3.98),STONE,true)
			_box(p+Vector3(0,1.25,1.85),Vector3(0.77,2.5,0.46),COPPER,true)
		for j in 5:
			_palm(Vector3(s*48,0,j*7),rng.randf_range(6,10))


func _wire(a: Vector3,b: Vector3,sag: float) -> void:
	var prev := a
	for i in range(1,21):
		var t := i/20.0
		var q := a.lerp(b,t)+Vector3.DOWN*4*t*(1-t)*sag
		_rod(prev,q,0.022,CHAR,4)
		prev = q

func _ruin() -> void:
	# Severed conduits, hanging spandrels and the remnants of a sun shade.
	_wire(Vector3(-19,19.3,0),Vector3(-12,15.5,0.1),5.7)
	_wire(Vector3(-17.5,19.3,0),Vector3(-9.3,15.55,0.5),4.2)
	_wire(Vector3(-19.1,19.3,0),Vector3(-11.8,15.4,0.1),5.3)
	for i in 22:
		var a := Vector3(-19.0+i*0.43,15.38,-0.11)
		var b := a+Vector3.RIGHT*0.41
		var c := a+Vector3(0.23,-rng.randf_range(0.2,1.5),-0.14)
		_tri(a,b,c,SOOT)
		_rod(c,c+Vector3(0.27,-0.76,-0.11),0.029,IRON)
	for i in 3:
		var a := Vector3(-19+i*1.37,15.62,-0.34)
		var b := a+Vector3(0.97,-1.4,-0.52)
		_panel(a,b,0.27,IRON,"Steel")
		_rod(b,b+Vector3(2.36,-1.2,0.42),0.067,IRON)
	# Faded fabric in irregular tatters on the displaced upper guide.
	for i in 24:
		var t := i/24.0
		var a := Vector3(8.3+4.7*t,19.41,0.46-0.57*t)
		var b := a+Vector3(0.2,0,-0.024)
		var fall := Vector3(0.4,-3.8-0.57*sin(t*8)-rng.randf()*0.57,-0.42+0.18*sin(t*17))
		_quad(a,b,b+fall,a+fall*0.94,Color("8e4432").darkened(0.23*sin(13*t)+0.23),"Fabric")
	for i in 6:
		var a := Vector3(-47+i*23,7.5,-30)
		_rod(a-Vector3.UP*7.5,a,0.094,IRON)
		_rod(a+Vector3(0,0,-0.72),a+Vector3(0,0,0.72),0.074,IRON)
		if i==5:
			break
		for j in [-1,0,1]:
			var p := a+Vector3(0,0,j*0.48)
			_wire(p,p+Vector3.RIGHT*23,1.04+0.21*j if i!=2 else 3.1+0.7*j)
	_wreck(Vector3(-7,0,-22.5),-0.33)
	# Street checkpoint, peeling diagonal hazard markings.
	for x in [-16,17,23]:
		var p := Vector3(x,0,-19.3)
		_box(p+Vector3.UP*0.48,Vector3(3.7,0.96,0.58),STONE,true,0,"Plaster",true)
		_box(p+Vector3.UP*0.12,Vector3(3.8,0.24,0.84),SOOT)
		for j in 8:
			var l := p+Vector3(-1.8+j*0.44,0.23,-0.293)
			var r := l+Vector3.RIGHT*0.2
			var up := Vector3(0.22,0.71,0)
			_quad(l,r,r+up,l+up,CHAR)
	for i in 90:
		var q := Vector3(rng.randf_range(-7,7),0.034,rng.randf_range(0.1,11.2))
		var r := rng.randf_range(0.08,0.38)
		_tri(q,q+Vector3.RIGHT*r,q+Vector3(0.04,0.01,r),GLASS if i%4 else STONE,"Glazing")
	# Utility compounds and roof tanks behind the avenue.
	for side in [-1,1]:
		for i in 13:
			var p := Vector3(side*rng.randf_range(73,108),0,i*11-68)
			var h := rng.randf_range(4,17)
			_box(p+Vector3.UP*h/2,Vector3(18,h,10.8),STONE.lerp(COPPER,rng.randf()*0.6),true)
			for j in range(3,int(h),3):
				_box(p+Vector3.UP*j,Vector3(18.4,0.3,11.1),STONE)
				for k in 4:
					_box(p+Vector3(-9*side,j-1.45,-3.9+k*2.6),Vector3(0.1,1.68,1.3),SOOT)
			_rod(p+Vector3.UP*h,p+Vector3.UP*(h+1.7),1.1,IRON,12)

