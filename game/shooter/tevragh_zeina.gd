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
# Actual edges used by the traversal regression test. Gameplay uses the physics mesh.
var service_bays: Array[Dictionary] = []

# Imported scenes share meshes and textures. Only the proxies affect traversal.
const PROPS := {
	"pendant": preload("res://game/art/third_party/polyhaven/modern_ceiling_lamp_01/modern_ceiling_lamp_01.gltf"),
	"sofa": preload("res://game/art/third_party/polyhaven/sofa_03/sofa_03.gltf"),
	"chair": preload("res://game/art/third_party/polyhaven/dining_chair_02/dining_chair_02.gltf"),
	"table": preload("res://game/art/third_party/polyhaven/dining_table/dining_table.gltf"),
	"coffee": preload("res://game/art/third_party/polyhaven/modern_coffee_table_01/modern_coffee_table_01.gltf"),
	"plant": preload("res://game/art/third_party/polyhaven/potted_plant_01/potted_plant_01.gltf"),
	"barrel": preload("res://game/art/third_party/polyhaven/Barrel_02/Barrel_02.gltf"),
	"generator": preload("res://game/art/third_party/polyhaven/portable_generator/portable_generator.gltf"),
	"bag": preload("res://game/art/third_party/polyhaven/trashbag/trashbag.gltf"),
}
const FINISHES := {
	"Asphalt": [
		preload("res://game/art/third_party/polyhaven/worn_asphalt/textures/worn_asphalt_diff_1k.jpg"),
		preload("res://game/art/third_party/polyhaven/worn_asphalt/textures/worn_asphalt_nor_gl_1k.jpg"),
		preload("res://game/art/third_party/polyhaven/worn_asphalt/textures/worn_asphalt_arm_1k.jpg"),
	],
	"Marble": [
		preload("res://game/art/third_party/polyhaven/marble_tiles/textures/marble_tiles_diff_1k.jpg"),
		preload("res://game/art/third_party/polyhaven/marble_tiles/textures/marble_tiles_nor_gl_1k.jpg"),
		preload("res://game/art/third_party/polyhaven/marble_tiles/textures/marble_tiles_arm_1k.jpg"),
	],
	"Steel": [
		preload("res://game/art/third_party/polyhaven/rusty_metal_02/textures/rusty_metal_02_diff_1k.jpg"),
		preload("res://game/art/third_party/polyhaven/rusty_metal_02/textures/rusty_metal_02_nor_gl_1k.jpg"),
		preload("res://game/art/third_party/polyhaven/rusty_metal_02/textures/rusty_metal_02_rough_1k.jpg"),
	],
	"Plaster": [
		preload("res://game/art/third_party/polyhaven/damaged_plaster/textures/damaged_plaster_diff_1k.jpg"),
		preload("res://game/art/third_party/polyhaven/damaged_plaster/textures/damaged_plaster_nor_gl_1k.jpg"),
		preload("res://game/art/third_party/polyhaven/damaged_plaster/textures/damaged_plaster_arm_1k.jpg"),
	],
	"Linen": [
		preload("res://game/art/third_party/pbr/rough_linen_diff_1k.jpg"),
		preload("res://game/art/third_party/pbr/rough_linen_nor_gl_1k.jpg"),
		preload("res://game/art/third_party/pbr/rough_linen_arm_1k.jpg"),
	],
	"Glazing": [
		preload("res://game/art/third_party/pbr/clay_plaster_diff_2k.jpg"),
		preload("res://game/art/third_party/pbr/clay_plaster_nor_gl_2k.jpg"),
		preload("res://game/art/third_party/pbr/clay_plaster_arm_2k.jpg"),
	],
}

func _prop(kind: String, pos: Vector3, yaw: float, size: Vector3, factor := 1.0) -> void:
	var model: Node3D = PROPS[kind].instantiate()
	model.position = pos
	model.rotation.y = yaw
	model.scale = Vector3.ONE * factor
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		mesh.visibility_range_end = 48.0 if kind in ["chair","table","coffee"] else 78.0
		mesh.visibility_range_end_margin = 4.0
		if kind == "pendant":
			# Let the frosted shade diffuse the bulb in the imported fixture.
			var shade: StandardMaterial3D = mesh.mesh.surface_get_material(0).duplicate()
			shade.emission_enabled = true
			shade.emission = Color("ffd299")
			shade.emission_energy_multiplier = 1.4
			mesh.set_surface_override_material(0,shade)
	add_child(model)
	if size == Vector3.ZERO:
		return
	var proxy := BoxShape3D.new()
	proxy.size = size
	_collision(structure,proxy,pos+Y*size.y*0.5,yaw)

func build() -> void:
	rng.seed = 180810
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
		if FINISHES.has(key):
			var weather := ShaderMaterial.new()
			weather.shader = preload("res://game/shooter/zeina_weather.gdshader")
			weather.set_shader_parameter("grit",grit)
			weather.set_shader_parameter("aggregate",FINISHES[key][0])
			weather.set_shader_parameter("detail",FINISHES[key][1])
			weather.set_shader_parameter("arm",FINISHES[key][2])
			weather.set_shader_parameter("ambient",load("res://game/shooter/fasq_ambient.png"))
			weather.set_shader_parameter("cloth",key=="Linen")
			weather.set_shader_parameter("polished",key=="Marble")
			weather.set_shader_parameter("glass",key=="Glazing")
			weather.set_shader_parameter("metal",key=="Steel")
			weather.set_shader_parameter("asphalt",key=="Asphalt")
			mi.material_override = weather
			add_child(mi)
			continue
		var mat := StandardMaterial3D.new()
		if key in ["Sand","Terrain"]:
			mat = PbrMaterials.sand()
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

func _rod(a: Vector3,b: Vector3,r: float,col: Color,sides := 7,tip := -1.0,finish := "Steel") -> void:
	var axis := (b-a).normalized()
	var v := axis.cross(Vector3.UP if absf(axis.y)<0.98 else Vector3.RIGHT).normalized()
	for i in sides:
		var l := v.rotated(axis,TAU*i/sides)
		var k := v.rotated(axis,TAU*(i+1)/sides)
		var t := r if tip < 0 else tip
		_quad(a+l*r,a+k*r,b+k*t,b+l*t,col,finish)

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

	for x in range(-24,25,4):
		for z in [3.9,17.8]:
			if (x==8 and z>10) or (x==0 and z<5): continue
			_box(Vector3(x,3.89,z),Vector3(0.45,7.78,0.45),IRON,true)
			for i in 4:
				_rod(Vector3(x-0.18+i*0.12,0,z-0.24),Vector3(x-0.18+i*0.12,7.76,z-0.24),0.035,COPPER)
		if abs(x)>4:
			_box(Vector3(x,1.98,4),Vector3(3.96,3.96,0.19),GLASS.darkened(0.4),true,0,"Glazing")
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
			for j in 6:
				var a := p+Vector3(0.09*sin(j),5.48-j*0.39,0.13*cos(j))
				var b := p+Vector3(0.09*sin(j+1),5.09-j*0.39,0.13*cos(j+1))
				_quad(a,b,b+Vector3(0.8,-0.22,0.18),a+Vector3(0.87,-0.17,0.22),Color("85342c") if j in [0,5] else Color("215447"),"Fabric")
	# Rooftop mechanical plant, ducts and louvres.
	for x in [-15,-8,13,19]:
		_box(Vector3(x,ROOF+0.75,15),Vector3(4,1.5,3),SOOT,true)
		for j in 11:
			_box(Vector3(x,ROOF+0.12+j*0.12,13.45),Vector3(3.8,0.052,0.17),STONE,false,0,"Steel")
		_rod(Vector3(x,ROOF+0.4,15),Vector3(x,ROOF+0.4,19),0.35,IRON,14)

func _service_access() -> void:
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
	# Preserve the random stream used by the street and district.
	for i in 126:
		rng.randf()
	# The service yard has two banks of condensers. Use either wing and
	# switch at any gallery. Their maintenance walkways alternate sides.
	# Loading yard. Keep the clear apron in front of each handhold.
	for x in [-9.4,4.2,14.5]:
		_prop("barrel",Vector3(x,0.015,22.57),x,Vector3(0.44,0.88,0.44))
		_prop("bag",Vector3(x+0.54,0.015,22.72),x*0.2,Vector3(0.38,0.38,0.36))
	_prop("generator",Vector3(-10.5,0.015,22.74),-0.3,Vector3(0.81,0.56,0.55))
	var west := [-14.2,-5.6,-12.8,-8.1,-15.4,-6.2,-13.4]
	var east := [10.2,16.1,6.2,13.6,8.4,16.2,6.3]
	for level in 7:
		_service_bay(level,west[level],1 if level in [0,2,3,6] else -1,level%3)
		_service_bay(level,east[level],-1 if level in [0,2,5] else 1,(level+1)%3)

func _service_bay(level: int,x: float,side: int,style: int) -> void:
	var y := 0.0 if level==0 else PORCH+(level-1)*LEVEL
	var top := PORCH+level*LEVEL
	var h := (top-y)*0.5
	var depth := 2.12+0.22*style
	var width := 2.34+style*0.38
	var p := Vector3(x,y,22+depth*0.5)
	var approach := Vector3.RIGHT*side
	var edge := p-approach*width*0.5+Y*h
	service_bays.append({"edge":edge,"dir":approach,"base":y,"exit":Vector3(x,top,22)})
	if level>0:
		var slab := p-approach*1.02
		_box(slab-Y*0.145,Vector3(width+2.36,0.29,depth),STONE,true)
		_box(slab+Vector3(0,-0.08,depth*0.5),Vector3(width+2.39,0.075,0.055),COPPER,false,0,"Steel")
		for dx in [-1,1]:
			var foot := slab+Vector3(dx*(width*0.5+0.87),-0.27,-depth*0.5)
			_rod(foot-Y*1.18,foot,0.09,IRON)
			_rod(foot-Y*1.18,foot+Vector3.BACK*(depth-0.21),0.085,IRON)
			_rod(foot,foot+Vector3.BACK*depth,0.075,IRON)
	var face := p+Vector3.BACK*depth*0.5
	# Recessed service doors close the space under each gallery lip.
	# They also give the player a wall to brace against before the pull-up.
	var wall := Vector3(x,y+h+(top-y-h-0.43)*0.5,22.035)
	_box(wall,Vector3(width,top-y-h-0.43,0.07),IRON,true,0,"Steel")
	for dx in [-1,0,1]:
		_box(wall+Vector3(dx*(width/2-0.035),0,0.045),Vector3(0.055,top-y-h-0.43,0.06),COPPER,false,0,"Steel")
	for j in 6:
		_box(wall+Vector3(0,0.04+j*0.084,0.058),Vector3(width-0.19,0.034,0.06),SOOT,false,0,"Steel")
	if style==0:
		# Finned cooling cabinet with a rolled lip and a pair of fan shrouds.
		_box(p+Y*h*0.5,Vector3(width,h,depth),SOOT,true,0,"Steel")
		for k in 17:
			_box(face+Y*(0.18+k*0.09),Vector3(width-0.13,0.034,0.08),IRON,false,0,"Steel")
		for sign_x in [-1,1]:
			var hub := face+Vector3(sign_x*0.57,h*0.51,0.06)
			_rod(hub,hub+Vector3.BACK*0.08,0.48,CHAR,18)
			for k in 8:
				var spoke := Vector3.RIGHT.rotated(Vector3.BACK,PI*k/4)
				_rod(hub+Vector3.BACK*0.09,hub+Vector3.BACK*0.09+spoke*0.47,0.016,IRON,4)
	elif style==1:
		# Folded sheet awning over the loading doors.
		_box(p+Y*(h-0.28)*0.5,Vector3(width,h-0.28,depth-0.14),SOOT,true,0,"Steel")
		for j in 12:
			_box(face+Y*(0.09+j*0.12),Vector3(width-0.18,0.022,0.06),COPPER,false,0,"Steel")
		_box(p+Y*(h-0.14),Vector3(width,0.28,depth),COPPER,true,0,"Steel")
		for dx in [-1,1]:
			var post := p+Vector3(dx*(width/2-0.14),0,depth/2-0.12)
			_rod(post,post+Y*(h-0.14),0.063,IRON)
		for j in 13:
			_box(p+Vector3(width*(j/13.0-0.46),h,0),Vector3(0.035,0.026,depth),BRASS,false,0,"Steel")
	else:
		# Plaster screen around a riser with recessed bronze shutters.
		_box(p+Y*h*0.5,Vector3(width,h,depth),STONE,true)
		_box(face+Y*0.94,Vector3(width-0.4,1.49,0.08),CHAR,false,0,"Steel")
		for k in 18:
			_box(face+Vector3((k-8.5)*0.14,0.94,0.09),Vector3(0.06,1.5,0.11),COPPER,false,0,"Steel")
	# Polished edges and cut-back finishes suggest handholds without paint.
	_box(face+Y*(h-0.055),Vector3(width+0.025,0.105,0.063),STONE)
	_box(edge-Y*0.05,Vector3(0.036,0.10,depth),STONE)
	for dx in [0.0,side*0.82]:
		var mount := face+Vector3(dx,h-0.12,0)
		_rod(mount,mount+Vector3.BACK*0.18,0.024,IRON)
	_wire(face+Vector3(0,h-0.12,0.18),face+Vector3(side*0.82,h-0.12,0.18),0.47)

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

	_box(Vector3(0,-0.09,-6),Vector3(90,0.2,13.9),Color("a99177"))
	_box(Vector3(0,-0.097,11),Vector3(51,0.22,22),Color("907f70"))
	for i in [-43,-28,-19,16,25,38,50]:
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
	_prop("generator",Vector3(16.55,0.055,-21.46),0.22,Vector3(0.81,0.56,0.55))
	for x in [-16,23]:
		_prop("barrel",Vector3(x,0.055,-21.38),x*0.6,Vector3(0.44,0.88,0.44))
		_prop("barrel",Vector3(x+0.59,0.055,-21.54),x*0.3,Vector3(0.44,0.88,0.44))
		_prop("bag",Vector3(x-0.64,0.055,-21.50),x,Vector3(0.38,0.38,0.36))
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

# 16 m local terrain lattice. Sample the same two triangles for drawing,
# ground queries, foundations, roads and physics.
var geo: Dictionary = preload("res://game/shooter/zeina_map.json").data

func height_at(x: float, z: float) -> float:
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
	for t in geo.asphalt:
		var a := _surface(t[0],0.014)
		var b := _surface(t[1],0.014)
		var c := _surface(t[2],0.014)
		if (b-a).cross(c-a).y>0:
			_tri(c,b,a,Color("605d57"),"Asphalt")
		else:
			_tri(a,b,c,Color("605d57"),"Asphalt")
	for road in geo.roads:
		if int(road[0])==450861495:
			_avenue(road[3])
	for row in geo.buildings:
		_compound(row)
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
			if rng.randf()>0.1:
				_stripe(_at(l,0.026),_at(r,0.026),0.105,Color("d6b773"))
			for s in [-1,1]:
				var u: Vector3 = side*s*3.7
				if k%3==0:
					_stripe(_at(l+u,0.026),_at(r+u,0.026),0.11,Color("c6bfab"))
				var p := _at(l+2*u)
				var q := _at(r+2*u)
				var tone := STONE if k%2 else SOOT
				_panel(p,q,0.14,tone)
				_stripe(p+Y*0.14,q+Y*0.14,0.29,tone)
				if absf(p.x)>65 and k%12==0 and r.distance_to(b)>12:
					_rod(p,p+Y*7,0.09,IRON,6,0.045)
					_rod(p+Y*7,p+Y*7.55-u*0.5,0.056,IRON,5)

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
	var top := hi+floors*3.24
	var stucco := STONE.lerp(Color("ae6944"),rng.randf()*0.68)
	var roof := stucco.darkened(0.19)
	var near := dist<175 or palace
	for k in range(0,idx.size(),3):
		_tri(_pt(poly[idx[k]],top),_pt(poly[idx[k+1]],top),_pt(poly[idx[k+2]],top),roof,"Plaster",true)
	for i in poly.size():
		var a := _pt(poly[i-1],lo-0.18)
		var b := _pt(poly[i],lo-0.18)
		var out := Y.cross(b-a).normalized()*signf(area)
		var length := a.distance_to(b)
		_panel(a,b,top-a.y,stucco,"Plaster",true)
		var l := _pt(poly[i-1],top)
		var r := _pt(poly[i],top)
		_panel(l,r,0.55,stucco,"Plaster",true)
		_panel(l+Y*0.55,r+Y*0.55,0.14,STONE)
		if length<2.7: continue
		var bays := clampi(floori(length/3.4),1,18)
		var tangent := (b-a).normalized()
		if not near:
			for level in floors:
				_panel(l+out*0.04-Y*(level*3.24+2.1)+tangent*0.55,r+out*0.04-Y*(level*3.24+2.1)-tangent*0.55,1.14,SOOT,"Steel")
			continue
		for level in floors:
			var base := l-Y*(floors-level)*3.24
			for k in bays:
				var pos := base.lerp(r-Y*(floors-level)*3.24,(k+0.5)/bays)+out*0.07
				var door := level==0 and k==bays/2
				var w := tangent*(1.18 if door else 0.74)
				var sill := pos+Y*(-0.18 if door else 0.84)
				_panel(sill-w,sill+w,2.62 if door else 1.47,CHAR if door else GLASS.darkened(0.47),"Steel")
				if door:
					for m in 9:
						var off := Y*m*0.26+out*0.018
						_panel(sill-w+off,sill+w+off,0.19,IRON,"Steel")
				elif id%3==0 or palace:
					var pivot := sill+Y*1.47
					for m in 10:
						var u := pivot+w*cos(m*PI/10)+Y*0.74*sin(m*PI/10)
						var v := pivot+w*cos((m+1)*PI/10)+Y*0.74*sin((m+1)*PI/10)
						_tri(pivot,u,v,CHAR,"Steel")
						_panel(u,v,0.106,STONE)
				else:
					_panel(sill-w+out*0.05,sill+w+out*0.05,0.13,STONE)
					_panel(sill+out*0.03,sill+tangent*0.08+out*0.03,1.5,IRON)
			if palace:
				_rod(base+out*0.5,base+out*0.5+Y*3.24,0.65,STONE,10)
				_panel(base+out*0.55,r-Y*(floors-level)*3.24+out*0.55,0.38,STONE)
	if Geometry2D.is_point_in_polygon(center,poly) and absf(area)>90:
		var c := _pt(center,top)
		_rod(c,c+Y*1.55,0.83,IRON,12)
		_rod(c+Y*1.55,c+Y*1.68,0.87,SOOT,12,0.02)
		if near:
			_rod(c+Vector3(1,0,0),c+Vector3(1,3,0),0.047,IRON,5)
			_rod(c+Vector3(1,2.8,0),c+Vector3(1,3.1,0.7),0.09,STONE,12,0.64)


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

func _tree(p: Vector3,h: float) -> void:
	var top := p+Y*h
	_rod(p,top,0.15,IRON,6,0.075)
	for i in 6:
		var t := i*2.4
		var a := top+Vector3(cos(t),rng.randf_range(-0.7,0.8),sin(t))*h*0.23
		_rod(top-Y*1.8,a,0.057,IRON,4)
		for j in 7:
			var u := Vector3.RIGHT.rotated(Y,j*TAU/7)*rng.randf_range(0.7,1.48)
			var v := Vector3.RIGHT.rotated(Y,(j+1)*TAU/7)*1.2
			_tri(a+u,a+v,a+Y*1.4,Color("565736").lightened(rng.randf()*0.13),"Fabric")
			_tri(a+v,a+u,a-Y*1.12,Color("43452d"),"Fabric")

func _forecourt() -> void:
	# Opposite FASQ, parking bays flank the Palais des Congrès approach.
	for lot in geo.parking:
		if int(lot[0]) not in [970106009,970104819]: continue
		var origin := _surface(lot[1][0])
		var u := (_surface(lot[1][1])-origin).normalized()
		var v := Y.cross(u).normalized()
		for i in 32:
			for depth in [1,12,17,28]:
				var p: Vector3 = origin+u*(2+i*2.54)+v*depth
				_stripe(_at(p,0.042),_at(p+v*4.5,0.042),0.11,STONE)
	for i in 29:
		var x := -28+i*9.0
		if x>76 and x<134: continue
		for z in [-40,-55]:
			var p := _land(x,z+0.012*x)
			_tree(p,rng.randf_range(2.5,4.8))
			_rod(p,p+Y*0.18,1.17,STONE,10)
	for i in 21:
		var t := i/20.0
		for side in [-1,1]:
			var p := _land(109+side*11+30*t,-39-168*t)
			_tree(p,5.4)
			if i<20:
				_stripe(p+Y*0.03,_land(p.x+1.5,p.z-8.4,0.03),0.46,STONE)
	for i in 40:
		_tree(_land(rng.randf_range(37,81),rng.randf_range(-134,-101)),rng.randf_range(3.0,6.2))
	# Street corner near Rue d'Italie.
	for x in [-55,55]:
		var p := _land(x,-11)
		_rod(p,p+Y*3.6,0.065,IRON)
		_box(p+Y*3.1,Vector3(4.15,0.86,0.12),Color("204f4a"),false,0,"Steel")
		_label(p+Vector3(0,3.1,-0.08),"شارع المختار ولد داداه\nAV. MOKTAR OULD DADDAH",0.226,STONE)
	for x in [-40,42]:
		for z in [1,13,24]:
			_palm(_land(x,z),rng.randf_range(5.0,8.5))
	for d in [[-9,-94,0.06],[14,-80,-0.12],[39,-92,0.18],[53,-68,-0.32]]:
		_wreck(_land(d[0],d[1]),PI/2+d[2])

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
			for i in 70:
				var a := p+Vector3(rng.randf_range(-1.25,1.25),0.72,rng.randf_range(-0.36,0.36))
				_tri(a,a+Vector3(0.14,0,0.1),a+Vector3(rng.randf_range(-0.36,0.36),rng.randf_range(0.18,0.76),0.06),Color("565f37").lightened(rng.randf()*0.14),"Fabric")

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
			if i % 2 == 0:
				_box(step+Vector3(-sign_z*0.72,0.076,-sign_z*0.14),Vector3(0.16,0.012,0.04),STONE,false,0,"Light")
		var rail := start+Vector3(-sign_z*0.88,0.9,0)
		_rod(rail,rail+run,0.038,BRASS)
		for i in 5:
			var p := rail+run*i/4.0
			_rod(p,p-Y*0.9,0.025,IRON)
	_label(Vector3(7.6,y+rise/2+1.26,18.38),"%02d   /   ↑   %02d" % [floor_no,floor_no+1],0.34,STONE)
	_box(Vector3(5.635,y+1.1,12.15),Vector3(0.08,0.09,0.56),STONE,false,0,"Light")
	_lamp(Vector3(5.91,y+1.12,12.15),Color("ffc681"),1.8,4.2)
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
	_box(p+Vector3(2.39,1.04,0),Vector3(0.19,2.08,3.7),blue,true,0,"Linen")
	_box(p+Vector3(1.2,0.25,0),Vector3(2.21,0.5,1.95),blue,true,0,"Linen")
	_box(p+Vector3(1.13,0.56,0),Vector3(2.17,0.19,1.97),cloth,false,0,"Linen")
	for i in [-1,1]:
		_pillow(p+Vector3(1.87,0.739,i*0.45),cloth,rng.randf_range(-0.28,0.28))
		var lamp := p+Vector3(1.97,0.63,i*1.41)
		_rod(lamp,lamp+Y*0.49,0.028,BRASS,5)
		var powered: bool = i == -1 and not burnt and number % 5 == 2
		_rod(lamp+Y*0.29,lamp+Y*0.59,0.22,COPPER,9,0.13,"Light" if powered else "Steel")
		if powered:
			_lamp(lamp+Y*0.46,Color("ffbf79"),2.3,4.0)
		_box(p+Vector3(1.97,0.31,i*1.41),Vector3(0.64,0.62,0.61),IRON,true)
	_box(p+Vector3(0.57,0.67,0),Vector3(0.62,0.034,2.03),blue,false,0,"Linen")
	for side in [-1,1]:
		for i in 13:
			var a := p+Vector3(0.045+i*0.157,0.649,side*0.985)
			var b := a+Vector3.RIGHT*0.157
			var drop := Vector3(0,-0.22,side*0.046)
			_quad(a,b,b+drop+Y*0.044*sin(i+1),a+drop+Y*0.044*sin(i),cloth.darkened(0.1),"Linen")
	for i in 11:
		_box(p+Vector3(0.57,0.692,i*0.18-0.9),Vector3(0.123,0.009,0.123),BRASS,false,PI/4,"Linen")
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
			_panel(a,a+Vector3(0.098,0,0.09*(sin((i+1)*2.1)-sin(i*2.1))),3.23,cloth.darkened(0.38),"Linen")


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
		_box(Vector3(0,y+0.014,10.15),Vector3(42,0.028,2.15),Color("67372a"),false,0,"Linen")
		for side in [-1,1]:
			_box(Vector3(0,y+0.03,10.15+side*0.94),Vector3(42,0.012,0.04),BRASS,false,0,"Linen")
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
				_prop("table",p,0,Vector3(1.8,0.72,1.01),0.89)
				for s in [-1,1]:
					var offset := sin(x*side+z*s)
					var chair := p+Vector3(0.12*offset,0,s*(0.86+0.11*offset))
					_prop("chair",chair,(PI if s>0 else 0.0)+offset*0.26,Vector3(0.43,0.84,0.49))
				_prop("pendant",p+Y*1.73,0,Vector3.ZERO,1.4)
		_lamp(Vector3(13*side,6.4,9.4),Color("ffd399"),3.4,8)
	_debris(Vector3(-6,PORCH,9),2,62)
	_drift(Vector3(0,PORCH,5.4),3,3.2,0.16)
	# Dust-blown lobby, inset tile joints, emergency lighting and dead foliage.
	for x in range(-13,13):
		for z in range(2,9):
			_box(Vector3(2*x+1,0.008,2*z+1),Vector3(1.988,0.016,1.987),STONE.darkened(rng.randf_range(0.06,0.19)),false,0,"Marble")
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
			var p := Vector3(side*[8.5,11.9,17.7,22.3][j],0.02,8.6)
			_prop("sofa",p,PI,Vector3(2.46,0.82,0.82),0.91)
			if j in [0,3]:
				_prop("pendant",p+Vector3(0,2.3,-1.15),0,Vector3.ZERO,1.4)
				_lamp(p+Vector3(0,2.47,-1.15),Color("ffcf97"),3.9,5.4)
			if j != 2:
				_prop("coffee",p+Vector3(0,0,-1.21),PI/2+0.09*side*j,Vector3(1.2,0.39,0.6))
			_debris(p+Vector3.BACK*1.35,1.2,25)
		_prop("plant",Vector3(side*4.24,0.035,11.5),side*0.79,Vector3(0.43,0.66,0.43),1.32)
		_prop("plant",Vector3(side*10.2,0.035,8.54),side*1.56,Vector3(0.38,0.51,0.38))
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
				_quad(prev[k-1],prev[k],ring[k],ring[k-1],tint.darkened(0.08*(4-j)),"Linen")
		prev = ring

