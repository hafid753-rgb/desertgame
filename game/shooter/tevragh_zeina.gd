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

## The ruined square (LastCity) in place of the district's own ground and
## houses, wherever it has been baked; `city = null`: the district as it was.
var city: LastCity
var ruined := true
var game_seed := 7
var start_at := Vector3(1.0, 0.0, -31.0)

func build() -> void:
	rng.seed = 180810
	if ruined and LastCity.here():
		city = LastCity.new()
		city.name = "LastCity"
		add_child(city)
		city.read()
	green.seed = 41
	cover.name = "StreetCover"
	structure.name = "HotelAndDistrict"
	add_child(cover)
	add_child(structure)
	_hotel()
	_service_access()
	_street()
	_geography()
	_terraces()
	_ruin()
	_interiors()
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
			weather.set_shader_parameter("aggregate",preload("res://game/art/third_party/polyhaven/ground/cast_diff.jpg"))
			weather.set_shader_parameter("relief",preload("res://game/art/third_party/polyhaven/ground/cast_nh.jpg"))
			weather.set_shader_parameter("stained",preload("res://game/art/third_party/polyhaven/ground/stained_diff.jpg"))
			weather.set_shader_parameter("metal",key=="Steel")
			weather.set_shader_parameter("asphalt",key=="Asphalt")
			mi.material_override = weather
			add_child(mi)
			continue
		if key == "Window":
			var pane := ShaderMaterial.new()
			pane.shader = preload("res://game/shooter/zeina_window.gdshader")
			mi.material_override = pane
			add_child(mi)
			continue
		if key in ["Terrain","Paving","Sand"]:
			mi.material_override = Dress.ground({"Terrain": 0, "Paving": 1, "Sand": 2}[key])
			add_child(mi)
			continue
		if key == "Paint":
			mi.material_override = _paint()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			continue
		var mat := StandardMaterial3D.new()
		if key == "Glazing":
			mat.metallic = 0.58
			mat.roughness = 0.24
		elif key == "Rail":
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(0.80,0.95,0.93,0.26)
			mat.roughness = 0.07
			mat.metallic_specular = 0.7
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
	_kerbs()
	var dress := Dress.new()
	dress.name = "Dressing"
	add_child(dress)
	dress.build(self)

const Dress := preload("res://game/shooter/zeina_dress.gd")

func _paint() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/shooter/zeina_paint.gdshader")
	var g := Dress.ground(0)
	for k in ["near_mask","noise","asphalt_nh","asphalt_diff"]:
		m.set_shader_parameter(k,g.get_shader_parameter(k))
	return m

# Kerbstones, painted by the pair; batched along the avenue so that only the
# stretch in view is drawn.
var kerbs := {}

func _kerb(p: Vector3,q: Vector3,out: Vector3,tone: Color) -> void:
	var d := (q-p).normalized()
	for i in 2:
		var at := p.lerp(q,0.25+0.5*i)
		var b := Basis(d,Y,d.cross(Y)) if d.cross(Y).dot(out)>0 else Basis(-d,Y,(-d).cross(Y))
		b = b*Basis(Y,rng.randfn(0,0.006))*Basis(Vector3.BACK,rng.randfn(0,0.008))
		b.x *= p.distance_to(q)*0.5/1.085
		var cell := floori(at.x/40.0)
		if not kerbs.has(cell): kerbs[cell] = [[],[]]
		kerbs[cell][0].append(Transform3D(b,at+Y*rng.randfn(0,0.004)))
		kerbs[cell][1].append(tone)

func _kerbs() -> void:
	for cell in kerbs:
		var places: Array[Transform3D] = []
		places.assign(kerbs[cell][0])
		ZeinaProps.scatter(self,"kerb",places,kerbs[cell][1],260.0)
	kerbs.clear()
	for i in range(0,lamps.size(),6):
		ZeinaProps.scatter(self,"lamp",lamps.slice(i,i+6),[],420.0)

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
	# Clip the slab into four pieces around the switchback stair void.
	for rect in [Rect2(-31,-1,36.6,25), Rect2(9.6,-1,22,25),
			Rect2(5.6,-1,4,12.4), Rect2(5.6,18.4,4,5)]:
		var corners := PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),
			rect.end,Vector2(rect.position.x,rect.end.y)])
		for piece in Geometry2D.intersect_polygons(pts,corners):
			var idx := Geometry2D.triangulate_polygon(piece)
			for i in range(0,idx.size(),3):
				var a := _pt(piece[idx[i]],y)
				var b := _pt(piece[idx[i+1]],y)
				var c := _pt(piece[idx[i+2]],y)
				if (b-a).cross(c-a).y>0:
					var swap := b
					b = c
					c = swap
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
			_tri(a,b,a+Vector3.UP*high*rng.randf_range(0.1,0.85),color,"Rail")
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
			if (l.z>19.6 and r.z>19.6 and absf((l.x+r.x)*0.5)<1.35) or (l.z<3.6 and absf(l.x)>7 and absf(l.x)<20 and (bay==1 or bay==2 or burn>0.5)):
				_panel(l+Y*2.8,r+Y*2.8,0.59,SOOT,"Plaster",true)
				_rod(l,l+Y*2.8,0.034,IRON,5)
				if l.z<3.6:
					_tri(l+Y*2.78,r+Y*2.78,l+Y*(2.48-burn),GLASS,"Rail")
					if burn<0.25 and bay==1:
						_panel(l+Y*0.14,r+Y*0.14,2.63,GLASS,"Rail",true)
				continue
			if bay==1 or bay==2:
				_panel(l,r,3.39,CHAR,"Steel",true)
				if rng.randf()>0.12+burn:
					_panel(l+out*0.035,r+out*0.035,2.74,GLASS.lerp(CHAR,rng.randf()*0.7),"Window")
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

	for x in range(-24,25,4):
		for z in [3.9,17.8]:
			if (x==8 and z>10) or (x==0 and z<5): continue
			_box(Vector3(x,3.89,z),Vector3(0.45,7.78,0.45),IRON,true)
			for i in 4:
				_rod(Vector3(x-0.18+i*0.12,0,z-0.24),Vector3(x-0.18+i*0.12,7.76,z-0.24),0.035,COPPER)
		if abs(x)>4:
			_box(Vector3(x,1.98,4),Vector3(3.96,3.96,0.19),GLASS.darkened(0.4),true,0,"Window")
			_shopfront(x)
		if abs(x)<23 and x!=0:
			for k in 4:
				var pane := Vector3(x-1.95+k*0.975,PORCH,5.4)
				_rod(pane,pane+Y*3.37,0.033,IRON,4)
				if (x+k)%3==0:
					_tri(pane+Y*3.33,pane+Y*2.6,pane+Y*3.33+Vector3.RIGHT*0.95,GLASS,"Rail")
				else:
					_panel(pane,pane+Vector3.RIGHT*0.97,3.36,GLASS,"Rail",true)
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
			_flag(p+Vector3(0.05,5.48,0))
	# Rooftop mechanical plant, ducts and louvres.
	for x in [-15,-8,13,19]:
		_box(Vector3(x,ROOF+0.75,15),Vector3(4,1.5,3),SOOT,true)
		for j in 11:
			_box(Vector3(x,ROOF+0.12+j*0.12,13.45),Vector3(3.8,0.052,0.17),STONE,false,0,"Steel")
		_rod(Vector3(x,ROOF+0.4,15),Vector3(x,ROOF+0.4,19),0.35,IRON,14)

## Mauritania's flag as a tall banner (tools/zeina/flag.py), in the wind.
var _flag_mesh: ArrayMesh
func _flag(at: Vector3) -> void:
	if _flag_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 11:
			for j in 25:
				var uv := Vector2(i/10.0,j/24.0)
				st.set_uv(uv)
				st.set_normal(Vector3.BACK)
				st.add_vertex(Vector3(uv.x*0.86,-uv.y*2.34-uv.x*uv.x*0.14,0))
		for i in 10:
			for j in 24:
				var k := i*25+j
				for n in [k,k+25,k+1,k+1,k+25,k+26]:
					st.add_index(n)
		_flag_mesh = st.commit()
		_flag_mesh.custom_aabb = AABB(Vector3(-0.1,-2.6,-0.5),Vector3(1.1,2.7,1.0))
		var m := ShaderMaterial.new()
		m.shader = preload("res://game/shooter/zeina_flag.gdshader")
		m.set_shader_parameter("cloth",preload("res://game/shooter/zeina/flag.png"))
		_flag_mesh.surface_set_material(0,m)
	var mi := MeshInstance3D.new()
	mi.name = "Flag"
	mi.mesh = _flag_mesh
	mi.position = at
	add_child(mi)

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

# A car's body for cover and climbing; the dressing draws the car itself.
func _wreck(p: Vector3,yaw: float) -> void:
	var sh := BoxShape3D.new()
	sh.size = Vector3(4.5,0.65,1.88)
	_collision(cover,sh,p+Y*0.58,yaw)

func _street() -> void:

	# the forecourt's slab: pavers on top, its edge under the kerb
	for q in [Rect2(-45,-12.95,90,13.9),Rect2(-25.5,0.95,51,21.05)]:
		var c := [Vector3(q.position.x,0.012,q.position.y),Vector3(q.end.x,0.012,q.position.y),Vector3(q.end.x,0.012,q.end.y),Vector3(q.position.x,0.012,q.end.y)]
		_quad(c[0],c[1],c[2],c[3],Color.WHITE,"Paving")
		for i in 4:
			_panel(c[i]-Y*0.2,c[(i+1)%4]-Y*0.2,0.2,STONE.darkened(0.2))
	# palms: only their trunks stop anyone (the trees themselves are planted by the dressing)
	for i in [-43,-28,-19,16,25,38,50]:
		_trunk(Vector3(i,0,-10.7))
	for i in [-36,-13,10,33,56]:
		_lamp_post(Vector3(i,0,-29.4))
	for data in [[-22,-17,0.35],[12,-24,-0.44],[29,-20,0.8],[-6,-33,0.19],[-36,-24,0.1]]:
		_wreck(Vector3(data[0],0,data[1]),data[2])
	for i in [-28,-9,7,21,34]:
		_box(Vector3(i,0.53,-11),Vector3(4.2,1.06,0.86),STONE,true,0,"Plaster",true)
		# a cast lip round the soil, bronze fins below as on the valet kiosk
		for z in [-0.40,0.40]:
			_box(Vector3(i,1.09,-11+z),Vector3(4.28,0.07,0.12),STONE.lightened(0.1))
		for x in [-2.08,2.08]:
			_box(Vector3(i+x,1.09,-11),Vector3(0.12,0.07,0.80),STONE.lightened(0.1))
		_box(Vector3(i,0.05,-11),Vector3(4.24,0.10,0.90),IRON)
		_box(Vector3(i,1.066,-11),Vector3(4.0,0.012,0.68),Color("4a3626"),false,0,"Sand")
	# Exposed strands and a collapsed strip of concrete under the burn scar.
	for i in 18:
		var p := Vector3(-16+rng.randf()*4,15.4,-0.08)
		_rod(p,p+Vector3(rng.randf()-0.5,-rng.randf_range(0.5,3),-0.28),0.023,IRON)

func _trunk(p: Vector3) -> void:
	var sh := CylinderShape3D.new()
	sh.height = 6.0
	sh.radius = 0.24
	_collision(structure,sh,p+Y*3.0)

func _lamp_post(p: Vector3,yaw := 0.0) -> void:
	var m := MeshInstance3D.new()
	m.mesh = ZeinaProps.mesh("lamp")
	m.position = p
	m.rotation.y = yaw
	add_child(m)
	var sh := CylinderShape3D.new()
	sh.height = 8.0
	sh.radius = 0.11
	_collision(structure,sh,p+Y*4.0)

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
		var a := Vector3(-51.5+i*23,7.5,-30)
		var pole := MeshInstance3D.new()
		pole.mesh = ZeinaProps.mesh(["power_pole_a","power_pole_b","power_pole_c"][i%3])
		pole.transform = Transform3D(Basis(Y,PI/2+rng.randfn(0,0.05)).scaled(Vector3.ONE*1.24),a-Y*7.62)
		add_child(pole)
		var trunk := CylinderShape3D.new()
		trunk.height = 7.0
		trunk.radius = 0.1
		_collision(structure,trunk,a-Y*4.0)
		if i==5:
			break
		for j in [-1,0,1]:
			var p := a+Vector3(0,0,j*0.48)
			_wire(p,p+Vector3.RIGHT*23,1.04+0.21*j if i!=2 else 3.1+0.7*j)
	_wreck(Vector3(-7,0,-22.5),-0.33)
	# Street checkpoint: pairs of concrete barriers, their boxes as before.
	for x in [-16,17,23]:
		var p := Vector3(x,0,-19.3)
		var sh := BoxShape3D.new()
		sh.size = Vector3(3.7,0.96,0.58)
		_collision(cover,sh,p+Y*0.48)
		for side in [-1,1]:
			var m := MeshInstance3D.new()
			m.mesh = ZeinaProps.mesh("barrier_painted" if side*x>0 else "barrier_plain")
			var wide: float = m.mesh.get_aabb().size.x
			m.transform = Transform3D(Basis(Y,rng.randfn(0,0.03)+(PI if side>0 else 0.0)).scaled(Vector3(1.82/wide,0.98/m.mesh.get_aabb().size.y,1.12)),p+Vector3(side*0.93,-0.01,rng.randfn(0,0.03)))
			add_child(m)
	for i in 90:
		var q := Vector3(rng.randf_range(-7,7),0.034,rng.randf_range(0.1,11.2))
		var r := rng.randf_range(0.08,0.38)
		_tri(q,q+Vector3.RIGHT*r,q+Vector3(0.04,0.01,r),GLASS if i%4 else STONE,"Glazing")

# 16 m local terrain lattice. Sample the same two triangles for drawing,
# ground queries, foundations, roads and physics.
var geo: Dictionary = preload("res://game/shooter/zeina_map.json").data

func height_at(x: float, z: float) -> float:
	if city:
		return city.height_at(x, z)
	var col := clampf(x/16.0+32,0,63.99999)
	var row := clampf(z/16.0+32,0,63.99999)
	var i := floori(row)*65+floori(col)
	var u := col-floorf(col)
	var v := row-floorf(row)
	var h: Array = geo.heights
	return float(h[i])*(1-maxf(u,v))+float(h[i+66])*minf(u,v)+float(h[i+1] if u>v else h[i+65])*absf(u-v)

func _land(x: float,z: float,dy := 0.0) -> Vector3:
	return Vector3(x,height_at(x,z)+dy,z)

func _surface(q: Array,dy := 0.0) -> Vector3:
	return _land(q[0],q[1],dy)

func _at(p: Vector3,dy := 0.0) -> Vector3:
	return _land(p.x,p.z,dy)

func _geography() -> void:
	if city:
		city.build(start_at, game_seed)
		for road in geo.roads:
			if int(road[0])==450861495:
				_avenue(road[3])
		_forecourt()
		return
	var terrain := StaticBody3D.new()
	terrain.name = "DistrictTerrain"
	terrain.add_to_group("sand")
	add_child(terrain)
	var tris := PackedVector3Array()
	for i in range(-512,512,16):
		for k in range(-512,512,16):
			var a := _land(i,k)
			var b := _land(i+16,k)
			var c := _land(i+16,k+16)
			var d := _land(i,k+16)
			_quad(a,b,c,d,Color.WHITE,"Terrain")
			tris.append_array(PackedVector3Array([a,b,c,a,c,d]))
	var floor_shape := ConcavePolygonShape3D.new()
	floor_shape.set_faces(tris)
	floor_shape.backface_collision = true
	_collision(terrain,floor_shape,Vector3.ZERO)
	for road in geo.roads:
		if int(road[0])==450861495:
			_avenue(road[3])
	for row in geo.buildings:
		_compound(row)
	var houses := preload("res://game/shooter/zeina_houses.gd").new()
	houses.name = "Houses"
	add_child(houses)
	houses.build(self,geo.buildings)
	for pitch in geo.pitches:
		_pitch(pitch[1])
	for wall in geo.walls:
		for i in range(1,wall.size()):
			var a := _surface(wall[i-1])
			var b := _surface(wall[i])
			var count := ceili(a.distance_to(b)/4.0)
			for k in count:
				var p := _at(a.lerp(b,float(k)/count),-0.12)
				var q := _at(a.lerp(b,float(k+1)/count),-0.12)
				_panel(p,q,2.32,Color("c6ab88"),"Plaster",true)
				_panel(p+Y*2.32,q+Y*2.32,0.13,STONE)
	_forecourt()
	_stadium()

const Y := Vector3.UP

func _stripe(a: Vector3,b: Vector3,w: float,color: Color) -> void:
	var side := Y.cross(b-a).normalized()*w*0.5
	_quad(a-side,a+side,b+side,b-side,color,"Paint")

var lamps: Array[Transform3D] = []

func _avenue(path: Array) -> void:
	# Surveyed four-lane arterial. Gaps for Rue d'Italie, Mohamed Lemine
	# Ould Ahmed and the other connecting roads come from their OSM endpoints.
	var junctions: Array[Vector3] = []
	for road in geo.roads:
		if int(road[0])!=450861495:
			for point in road[3]:
				junctions.append(_surface(point))
	for i in range(1,path.size()):
		var a := _surface(path[i-1])
		var b := _surface(path[i])
		var side := Y.cross(b-a).normalized()
		var d := a.distance_to(b)
		var count := ceili(d/2.2)
		for k in count:
			var l := a.lerp(b,float(k)/count)
			var r := a.lerp(b,float(k+1)/count)
			var mid := (l+r)*0.5
			var crossroad := false
			for n in junctions:
				if n.distance_squared_to(mid)<85:
					crossroad=true
					break
			if crossroad: continue
			if city:
				var there := city.turned(l)
				var on := city.turned(r)
				if city.buried(city.turned(mid)) or there.distance_to(on)>3.0*l.distance_to(r):
					rng.randf()
					continue
				l = _at(there)
				r = _at(on)
				side = Y.cross(r-l).normalized()
			if rng.randf()>0.1:
				_stripe(_at(l,0.026),_at(r,0.026),0.105,Color("d6b773"))
			for s in [-1,1]:
				var u: Vector3 = side*s*3.7
				if k%3==0:
					_stripe(_at(l+u,0.026),_at(r+u,0.026),0.11,Color("c6bfab"))
				var p := _at(l+2*u)
				var q := _at(r+2*u)
				_kerb(p,q,-u,Color("e2ddd0") if k%2 else Color("2b2927"))
				if absf(p.x)>65 and k%12==0 and r.distance_to(b)>12:
					lamps.append(Transform3D(Basis(Y,atan2(-u.x,-u.z)),p+u.normalized()*0.55))

func _compound(row: Array) -> void:
	var id := int(row[0])
	var poly := PackedVector2Array()
	for v in row[1]: poly.append(Vector2(v[0],v[1]))
	var idx := Geometry2D.triangulate_polygon(poly)
	if idx.is_empty(): return
	var center := Vector2.ZERO
	var lo := INF
	var hi := -INF
	for v in poly:
		center+=v
		var y := height_at(v.x,v.y)
		lo=minf(y,lo)
		hi=maxf(y,hi)
	center/=poly.size()
	var dist := center.length()
	var area := 0.0
	for i in poly.size(): area+=poly[i-1].cross(poly[i])*0.5
	var palace := id==453754197
	var floors := int(row[2])
	if floors<1:
		floors = 1+absi(id*17)%3 if absf(area)>150 else 1
		if palace or id==1010183915: floors=4
	# only what stops a man or a bullet: zeina_houses.gd draws them
	var top := hi+floors*3.24
	for k in range(0,idx.size(),3):
		for v in [poly[idx[k]],poly[idx[k+1]],poly[idx[k+2]]]:
			shell.append(_pt(v,top))
	for i in poly.size():
		var a := _pt(poly[i-1],lo-0.18)
		var b := _pt(poly[i],lo-0.18)
		var c := _pt(poly[i],top+0.62)
		var d := _pt(poly[i-1],top+0.62)
		for v in [a,b,c,a,c,d]: shell.append(v)

func _pitch(points: Array) -> void:
	if points.size()!=4: return
	var p := _surface(points[0])
	var u := _surface(points[1])-p
	var v := _surface(points[3])-p
	if u.length()>v.length():
		var tmp := u
		u=v
		v=tmp
	var mid := p+u*0.5+v*0.5
	var grass := Color("556044")
	for i in 12:
		var a := p+v*i/12.0
		var b := p+v*(i+1)/12.0
		for k in 8:
			var l := u*k/8.0
			var r := u*(k+1)/8.0
			_quad(_at(a+l,0.068),_at(a+r,0.068),_at(b+r,0.068),_at(b+l,0.068),grass.lightened(0.035*(i%2)),"Paint")
		for side in [0,1]:
			_stripe(_at(a+u*side,0.11),_at(b+u*side,0.11),0.24,STONE)
	for t in [0.0,0.5,1.0]:
		for i in 8:
			_stripe(_at(p+v*t+u*i/8,0.11),_at(p+v*t+u*(i+1)/8,0.11),0.24,STONE)
	for i in 32:
		_stripe(_at(mid+Vector3.RIGHT.rotated(Y,i*TAU/32)*u.length()*0.13,0.11),
			_at(mid+Vector3.RIGHT.rotated(Y,(i+1)*TAU/32)*u.length()*0.13,0.11),0.22,STONE)
	if u.length()<28: return
	for end in [0,1]:
		var a := _at(p+v*end+u*0.5)
		var bar := u.normalized()*3.66
		for s in [-1,1]: _rod(a+bar*s,a+bar*s+Y*2.44,0.09,STONE)
		_rod(a-bar+Y*2.44,a+bar+Y*2.44,0.09,STONE)

func _stadium() -> void:
	# Approximate grandstands around the mapped Olympic pitch.
	var mid := _land(287,357)
	for i in 64:
		var a := i*TAU/64
		var b := (i+1)*TAU/64
		var u := Vector3(63*cos(a),0,87*sin(a)).rotated(Y,0.283)
		var v := Vector3(63*cos(b),0,87*sin(b)).rotated(Y,0.283)
		var high := 9+6*pow(absf(cos(a)),4)
		_panel(mid+u-Y*2,mid+v-Y*2,high+2,STONE,"Plaster",true)
		_quad(mid+u+Y*high,mid+v+Y*high,mid+v*0.75,mid+u*0.75,Color("a56a53"))
		if i%16==8:
			_rod(mid+u,mid+u+Y*31,0.32,IRON)
			_box(mid+u+Y*32,Vector3(7,3,0.4),SOOT)
			for k in 7:
				_box(mid+u+Y*32+Vector3(k-3,0,-0.25),Vector3(0.78,2.5,0.1),STONE)

# Slim frames over the ground-floor glass: jambs, a transom and a kick plate.
func _shopfront(x: float) -> void:
	for k in 4:
		_box(Vector3(x-1.95+k*1.3,1.98,3.88),Vector3(0.055,3.94,0.07),IRON,false,0,"Steel")
	_box(Vector3(x,2.92,3.88),Vector3(3.94,0.06,0.08),IRON,false,0,"Steel")
	_box(Vector3(x,0.13,3.87),Vector3(3.94,0.26,0.05),IRON,false,0,"Steel")

# A trough of planting: soil, then arching leaves in clumps. Its own random
# stream, so the rest of the street keeps its layout.
var green := RandomNumberGenerator.new()

func _planting(top: Vector3, size: Vector2, tall := 1.0) -> void:
	_box(top+Y*0.004,Vector3(size.x-0.12,0.012,size.y-0.12),Color("4a3626"))
	var clumps := maxi(2,roundi(size.x/0.42))
	for i in clumps:
		var p := top+Vector3((i+0.5)/clumps*size.x-size.x*0.5+green.randf_range(-0.08,0.08),0,green.randf_range(-0.22,0.22)*size.y)
		var tint := Color("5d6b3b").lerp(Color("8d8350"),green.randf()*0.7)
		var h := tall*green.randf_range(0.42,0.88)
		var blades := green.randi_range(16,24)
		for j in blades:
			var yaw := TAU*j/blades+green.randf_range(-0.2,0.2)
			var out := Vector3(cos(yaw),0,sin(yaw))
			var wide := out.cross(Y)*green.randf_range(0.013,0.026)*(1.0+h)
			var reach := h*green.randf_range(0.35,0.95)
			var lift := h*green.randf_range(0.55,1.0)
			var last := p
			var lw := wide
			for k in range(1,5):
				var f := k/4.0
				var q := p+out*reach*pow(f,1.35)+Y*lift*(f*1.55-0.75*f*f)
				var w := wide*(1.0-f*0.94)
				_quad(last-lw,last+lw,q+w,q-w,tint.lightened(0.16*f+green.randf()*0.05),"Fabric")
				last = q
				lw = w

func _forecourt() -> void:
	# Opposite FASQ, parking bays flank the Palais des Congrès approach.
	for lot in ([] if city else geo.parking):          # (the sand has them)
		if int(lot[0]) not in [970106009,970104819]: continue
		var origin := _surface(lot[1][0])
		var u := (_surface(lot[1][1])-origin).normalized()
		var v := Y.cross(u).normalized()
		for i in 32:
			for depth in [1,12,17,28]:
				var p: Vector3 = origin+u*(2+i*2.54)+v*depth
				_stripe(_at(p,0.042),_at(p+v*4.5,0.042),0.11,STONE)
	for i in (0 if city else 21):
		var t := i/20.0
		for side in [-1,1]:
			var p := _land(109+side*11+30*t,-39-168*t)
			if i<20:
				_stripe(p+Y*0.03,_land(p.x+1.5,p.z-8.4,0.03),0.46,STONE)
	# Street corner near Rue d'Italie.
	for x in [-55,55]:
		var p := _land(x,-11)
		_rod(p,p+Y*3.6,0.065,IRON)
		_box(p+Y*3.1,Vector3(4.15,0.86,0.12),Color("204f4a"),false,0,"Steel")
		_label(p+Vector3(0,3.1,-0.08),"شارع المختار ولد داداه\nAV. MOKTAR OULD DADDAH",0.226,STONE)
	for x in [-40,42]:
		for z in [1,13,24]:
			_trunk(_land(x,z))

func _terraces() -> void:
	# Official Boulevard and rooftop photographs show open slatted pergolas,
	# suspended basket seats, planters, pale dining tables and woven chairs.
	for side in [-1,1]:
		var base := Vector3(side*14,ROOF,6.4)
		for dx in [-3,3]:
			for dz in [-2,2]:
				var leg := base+Vector3(dx,0,dz)
				_box(leg+Y*1.55,Vector3(0.14,3.1,0.14),IRON,true,0,"Steel")
			_box(base+Vector3(dx,3.09,0),Vector3(0.16,0.18,4.24),IRON,false,0,"Steel")
		for k in 31:
			_box(base+Vector3(0,3.18,0.14*k-2.1),Vector3(6.24,0.09,0.085),SOOT,false,0,"Steel")
		for k in [-1,0,1]:
			var p := base+Vector3(1.86*k,0.57,0)
			for x in [-0.49,0.49]:
				_rod(p+Vector3(x,0,-0.4),p+Vector3(x,2.6,0),0.017,IRON)
				_rod(p+Vector3(x,0,0.4),p+Vector3(x,2.6,0),0.017,IRON)
			_box(p,Vector3(1.08,0.14,0.92),COPPER,true)
			for i in 14:
				_rod(p+Vector3(-0.51+i*0.078,0,0.42),p+Vector3(-0.51+i*0.078,0.79,0.68),0.025,IRON,5)
	for y in [PORCH,ROOF]:
		for x in [-20,-15,-10,10,15,20]:
			var p := Vector3(x,y,2.0 if y==PORCH else 10.65)
			_box(p+Y*0.77,Vector3(1.4,0.095,0.84),STONE,true)
			for i in [-1,1]:
				_rod(p+Vector3(i*0.54,0,0),p+Vector3(i*0.54,0.75,0),0.047,IRON)
				var seat := p+Vector3(i*1.05,0,0)
				_box(seat+Y*0.45,Vector3(0.54,0.09,0.53),IRON)
				for k in [-1,1]:
					for s in [-1,1]:
						var leg := seat+Vector3(k*0.22,0,s*0.22)
						_rod(leg,leg+Y*(0.98 if k==i else 0.43),0.024,IRON)
				_box(seat+Vector3(i*0.22,0.81,0),Vector3(0.06,0.32,0.5),Color("86694e"))
		for x in [-18,-12,12,18]:
			var p := Vector3(x,y,0.78)
			_box(p+Y*0.36,Vector3(2.6,0.72,0.75),SOOT,true)
			_planting(p+Y*0.72,Vector2(2.6,0.75))

# A continuous walkable route. The treads use a smooth collision plane
# so feet can advance without a separate step-up controller.
func _stairs(y: float, rise: float, floor_no: int) -> void:
	for x in [5.5,9.7]:
		_box(Vector3(x,y+rise/2,14.9),Vector3(0.2,rise,7.2),STONE,true)
	_box(Vector3(7.6,y+rise/2,18.49),Vector3(4,rise,0.18),SOOT,true)
	_box(Vector3(7.6,y+rise/2-0.09,17.3),Vector3(4,0.18,2.2),IRON,true)
	_box(Vector3(7.6,y+rise/2,13.8),Vector3(0.13,rise,4.8),IRON,true)
	for flight in 2:
		var sign_z := 1-2*flight
		var start := Vector3(6.6+2*flight,y+flight*rise*0.5,11.4+flight*4.8)
		var run := Vector3(0,rise*0.5,sign_z*4.8)
		var w := Vector3.RIGHT
		var slope := ConcavePolygonShape3D.new()
		slope.backface_collision = true
		# Overlap the slab and half landing slightly to seal collision seams.
		var extension := Vector3.BACK*sign_z*0.035
		start -= extension
		run += extension*2
		slope.set_faces(PackedVector3Array([start-w,start+w,start+run+w,start-w,start+run+w,start+run-w]))
		_collision(structure,slope,Vector3.ZERO)
		start += extension
		run -= extension*2
		for i in 14:
			var step := start+run*((i+0.5)/14.0)
			_box(step-Y*0.075,Vector3(1.97,0.27,0.345),Color("89837b"))
			_box(step+Vector3(0,0.065,-sign_z*0.14),Vector3(1.95,0.014,0.052),BRASS,false,0,"Steel")
		var rail := start+Vector3(-sign_z*0.88,0.9,0)
		_rod(rail,rail+run,0.038,BRASS)
		for i in 5:
			var p := rail+run*i/4.0
			_rod(p,p-Y*0.9,0.025,IRON)
	_label(Vector3(7.6,y+rise/2+1.26,18.38),"%02d   /   ↑   %02d" % [floor_no,floor_no+1],0.34,STONE)
	_lamp(Vector3(7.55,y+rise/2+1.88,18.19),Color("ffac54"),1.6,4.5)
	_box(Vector3(7.55,y+rise/2+1.88,18.34),Vector3(1.26,0.08,0.1),STONE,false,0,"Light")

func _lamp(p: Vector3, color: Color, energy: float, radius: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = radius
	light.position = p
	light.distance_fade_enabled = true
	light.distance_fade_begin = 18
	light.distance_fade_length = 8
	add_child(light)

func _debris(p: Vector3, radius: float, amount: int) -> void:
	for i in amount:
		var at := p+Vector3.RIGHT.rotated(Y,rng.randf()*TAU)*rng.randf_range(0,radius)
		var s := rng.randf_range(0.045,0.28)
		var u := Vector3.RIGHT.rotated(Y,rng.randf()*TAU)*s
		var v := Y.cross(u)*rng.randf_range(0.3,1.0)
		var top := at+Y*rng.randf_range(0.02,s*0.65)
		var col := STONE.lerp(SOOT,rng.randf())
		_tri(at-u,at+u,top,col)
		_tri(at+u,at+v,top,col)
		_tri(at+v,at-u,top,col)
		if i%4==0:
			_quad(at+Y*0.018,at+u+Y*0.02,at+u+v+Y*0.025,at+v+Y*0.018,STONE,"Fabric")

func _suite(x: float,y: float,rear: bool,number: int) -> void:
	var d := -1 if rear else 1
	var door := Vector3(x,y,12.3 if rear else 8.1)
	var p := door-Vector3.BACK*d*2.9
	var burnt := x< -8 and not rear and y>11 and y<19
	var cloth := SOOT if burnt else Color("e3ddca")
	var blue := CHAR if burnt else Color("21516a")
	# Doorway at the left of the bed, opening onto the through corridor.
	_box(door+Vector3(0.75,1.68,0),Vector3(3.7,3.36,0.16),STONE,true)
	_box(door+Vector3(-1.85,2.94,0),Vector3(1.5,0.84,0.16),IRON,true)
	_box(door+Vector3(-1.05,1.26,0),Vector3(0.1,2.52,0.22),COPPER,true)
	_label(door+Vector3(-0.64,1.54,d*0.095),str(number),0.18,CHAR,0 if d>0 else PI)
	_box(door+Vector3(-2.6,1.68,-d*2.82),Vector3(0.13,3.36,5.68),STONE,true)
	# Upholstered headboard, turned-down linen and woven bed runner.
	_box(p+Vector3(2.39,1.04,0),Vector3(0.19,2.08,3.7),blue,true,0,"Fabric")
	_box(p+Vector3(1.2,0.25,0),Vector3(2.21,0.5,1.95),blue,true,0,"Fabric")
	_box(p+Vector3(1.13,0.56,0),Vector3(2.17,0.19,1.97),cloth,false,0,"Fabric")
	for i in [-1,1]:
		_pillow(p+Vector3(1.87,0.739,i*0.45),cloth,rng.randf_range(-0.28,0.28))
		var lamp := p+Vector3(1.97,0.63,i*1.41)
		_rod(lamp,lamp+Y*0.49,0.028,BRASS,5)
		_rod(lamp+Y*0.29,lamp+Y*0.59,0.22,COPPER,9,0.13)
		_box(p+Vector3(1.97,0.31,i*1.41),Vector3(0.64,0.62,0.61),IRON,true)
	_box(p+Vector3(0.57,0.67,0),Vector3(0.62,0.034,2.03),blue,false,0,"Fabric")
	for side in [-1,1]:
		for i in 13:
			var a := p+Vector3(0.045+i*0.157,0.649,side*0.985)
			var b := a+Vector3.RIGHT*0.157
			var drop := Vector3(0,-0.22,side*0.046)
			_quad(a,b,b+drop+Y*0.044*sin(i+1),a+drop+Y*0.044*sin(i),cloth.darkened(0.1),"Fabric")
	for i in 11:
		_box(p+Vector3(0.57,0.692,i*0.18-0.9),Vector3(0.123,0.009,0.123),BRASS,false,PI/4,"Fabric")
	# Round vanity mirror opposite the bed.
	_box(p+Vector3(-2.25,0.81,0),Vector3(0.55,0.1,2.5),IRON,true)
	var mirror := p+Vector3(-2.51,1.56,0)
	for j in 20:
		var a := mirror+Vector3.BACK.rotated(Vector3.RIGHT,j*TAU/20)*0.47
		var b := mirror+Vector3.BACK.rotated(Vector3.RIGHT,(j+1)*TAU/20)*0.47
		_tri(mirror,a,b,GLASS,"Glazing")
		_rod(a,b,0.021,BRASS,4)
	if burnt:
		_debris(p,1.75,42)
		_wire(p+Vector3(-1,3.36,0),p+Vector3(0.5,3.36,0.7),1.35)
	elif number%3==0:
		_debris(p-Vector3.RIGHT,1,12)
		_box(p+Vector3(-0.55,0.18,1.2),Vector3(0.81,0.36,0.54),COPPER,true,0.3)
	if not rear:
		for i in 10:
			var a := p+Vector3(-2.43+0.093*i,0.1,-2.42+0.09*sin(i*2.1))
			_panel(a,a+Vector3(0.098,0,0.09*(sin((i+1)*2.1)-sin(i*2.1))),3.23,cloth.darkened(0.38),"Fabric")


func _interiors() -> void:
	rng.seed = 43313
	for floor_no in 7:
		var y := 0.0 if floor_no==0 else PORCH+(floor_no-1)*LEVEL
		_stairs(y,PORCH if floor_no==0 else LEVEL,floor_no)
		if floor_no<2: continue
		for side in [-1,1]:
			for j in 3:
				_suite(side*(8.5+j*5.2),y,false,floor_no*100+j+(1 if side<0 else 4))
			_box(Vector3(side*13.7+7.8,y+1.68,5.28),Vector3(0.14,3.36,5.66),STONE,true)
		for j in 3:
			_suite(-5.1-j*5.2,y,true,floor_no*100+7+j)
			_box(Vector3(-7.7-j*5.2,y+1.68,18.8),Vector3(0.14,3.36,1.75),STONE,true)
		_box(Vector3(-2.5,y+1.68,15.94),Vector3(0.14,3.36,7.33),STONE,true)
		_box(Vector3(0,y+0.014,10.15),Vector3(42,0.028,2.15),Color("67372a"),false,0,"Fabric")
		for side in [-1,1]:
			_box(Vector3(0,y+0.03,10.15+side*0.94),Vector3(42,0.012,0.04),BRASS,false,0,"Fabric")
		for x in [-17,-10,-3,4,11,18]:
			var lit: bool = (x+floor_no)%3!=0
			_box(Vector3(x,y+3.31,10.1),Vector3(1.3,0.1,0.18),IRON,false,0,"Light" if lit else "Steel")
			if lit: _lamp(Vector3(x,y+2.85,10.1),Color("ffc17b"),2.3,5.8)
		_label(Vector3(7.6,y+2.42,11.29),"↑   TOIT   /   %02d" % floor_no,0.21,STONE)
		_debris(Vector3(-12,y+0.03,9.1),1.3,25)
		_drift(Vector3(-0.6,y,19.7),2.1,2.2,0.145)
	# Roof stair shelter, open toward the avenue.
	for x in [5.5,9.7]:
		_box(Vector3(x,ROOF+1.35,14.9),Vector3(0.2,2.7,7.2),STONE,true)
	_box(Vector3(7.6,ROOF+1.35,18.49),Vector3(4,2.7,0.18),STONE,true)
	_box(Vector3(7.6,ROOF+2.76,14.9),Vector3(4.6,0.18,7.65),IRON,true)
	# Dining floor. The central openings lead onto the terrace and rear gallery.
	for side in [-1,1]:
		_box(Vector3(side*22,PORCH+1.68,12),Vector3(0.2,3.36,13),SOOT,true)
		_box(Vector3(side*12,PORCH+1.68,18.6),Vector3(20,3.36,0.18),STONE,true)
		for x in [5,12,17,20]:
			for z in [7.3,13.5,16.4]:
				if side>0 and x==5 and z>10: continue
				var p := Vector3(side*x,PORCH,z)
				_box(p+Y*0.78,Vector3(1.37,0.09,0.95),STONE,true)
				_rod(p,p+Y*0.78,0.12,IRON)
				for s in [-1,1]:
					var chair := p+Vector3(0,0,s*0.86)
					_box(chair+Y*0.24,Vector3(0.55,0.48,0.5),Color("375054"),true)
					_box(chair+Vector3(0,0.7,s*0.21),Vector3(0.55,0.51,0.09),IRON)
				_rod(p+Y*3.37,p+Y*2.25,0.015,IRON)
				_rod(p+Y*2.25,p+Y*1.99,0.09,COPPER,10,0.29)
				_box(p+Y*1.98,Vector3(0.18,0.06,0.18),BRASS,false,0,"Light")
		_lamp(Vector3(13*side,6.4,9.4),Color("ffd399"),3.4,8)
	_debris(Vector3(-6,PORCH,9),2,62)
	_drift(Vector3(0,PORCH,5.4),3,3.2,0.16)
	# Dust-blown lobby, inset tile joints, emergency lighting and dead foliage.
	for x in range(-13,13):
		for z in range(2,9):
			_box(Vector3(2*x+1,0.008,2*z+1),Vector3(1.988,0.016,1.987),STONE.darkened(rng.randf_range(0.06,0.19)),false,0,"Glazing")
	for side in [-1,1]:
		_lamp(Vector3(side*2.7,2.98,10),Color("ffb866"),3.2,7)
		_box(Vector3(side*3.8,1.97,3.87),Vector3(0.21,3.94,0.46),BRASS,true)
		for k in 13:
			var a := Vector3(side*(3.25+0.047*k),3.78,4)
			for j in (7 if side==1 else 12):
				var b := Vector3(side*(3.25+0.047*k+pow((j+1)/12.0,2)*5.0),3.78,5+j)
				_rod(a,b,0.025,BRASS if k==12 else COPPER,4)
				a=b
		_drift(Vector3(side*3.9,0.03,4.7),2.9,3.5,0.34)
		_debris(Vector3(side*3.75,0.025,6),2.6,75)
		for j in 4:
			var p := Vector3(side*(8.5+j*4.6),0.02,8.6)
			_box(p+Y*0.26,Vector3(2.5,0.52,0.94),Color("335257"),true)
			_box(p+Vector3(0,0.74,0.39),Vector3(2.52,0.54,0.23),Color("2b424a"),true)
			for s in [-1,1]:
				_box(p+Vector3(s*1.18,0.57,0),Vector3(0.22,0.42,0.95),IRON)
			_debris(p+Vector3.BACK*1.35,1.2,25)
	for x in [-2,0,2]:
		_box(Vector3(x,1.35,11.95),Vector3(0.63,0.4,0.06),CHAR,false,0.18,"Glazing")
		_rod(Vector3(x,1.09,11.95),Vector3(x,1.32,11.95),0.045,IRON)
	_wire(Vector3(-3,3.84,7),Vector3(-0.5,3.84,5.2),1.6)
	_debris(Vector3(-2.1,0.024,10.6),1.6,72)
	_label(Vector3(3.15,1.48,14.72),"ESCALIER   →",0.19,STONE)


# Rounded seams and varying loft keep the bedding from reading as solid masonry.
func _pillow(p: Vector3, tint: Color, yaw: float) -> void:
	var prev := PackedVector3Array()
	for j in 5:
		var ring := PackedVector3Array()
		for k in 13:
			var angle := k*TAU/12
			var scale_x := sin(j*PI/4)
			var a := cos(angle)
			var b := sin(angle)
			var pt := Vector3(signf(a)*sqrt(absf(a))*0.293*scale_x,
				-0.118*cos(j*PI/4)+0.018*sin(3*angle)*scale_x,
				signf(b)*sqrt(absf(b))*0.424*scale_x)
			ring.append(p+pt.rotated(Y,yaw))
			if k>0 and j>0:
				_quad(prev[k-1],prev[k],ring[k],ring[k-1],tint.darkened(0.08*(4-j)),"Fabric")
		prev = ring

