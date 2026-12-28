extends Node3D

@export_range(1,180,1) var hold_seconds: float = 30.0

const Geography = preload("geography.gd")
var profile = Geography.SPOKANE
var geo
var CITY
var START: Vector3
const COLORS = [Color("51dcb8"), Color("ff895b"), Color("b3a2ff"),Color("ffd45a"),Color("e773b5"),Color("6dbaff"),Color("d2ed75")]
var GANGS = ["Foundry", "Signal", "Violet Club", "", "", "", ""]
var player := CharacterBody3D.new()
var camera := Camera3D.new()
var model := Node3D.new()
var legs := []
var decor = preload("streetscape.gd").new()
var occlusion = preload("occlusion.gd").new()
var buildings_mat := ShaderMaterial.new()
var batch := SurfaceTool.new()
var ranks = preload("rank_stars.gd").new()
var hud := Label.new()
var radar = preload("radar.gd").new()
var manpower = preload("manpower.gd").new()
var chart := Control.new()
var blocks := []
var zoom := 44.0
var stride := 0.0
var district := -1
var aim := Vector3.FORWARD
var click_position = null
var trigger := false
var owners := []
var directory = preload("roster.gd").new()
var war = preload("war.gd").new()
var impact = preload("impact.gd").new()
var life = preload("living.gd").new()
var prompt := Label.new()
var counter := Label.new()

func v(p, h=0.0):
	return Vector3(p[0], h, p[1])

func polygon(points):
	var result := PackedVector2Array()
	for p in points:
		result.append(Vector2(p[0],p[1]))
	if result[0] == result[-1]:
		result.remove_at(result.size()-1)
	return result

func tri(a,b,c,color):
	var normal = (b-a).cross(c-a).normalized()
	batch.set_normal(normal if normal!=Vector3.ZERO else Vector3.UP)
	batch.set_color(color)
	for point in [a,b,c]:
		batch.add_vertex(point)

func quad(a,b,c,d,color):
	tri(a,b,c,color)
	tri(c,d,a,color)

func strip(a,b,width,color):
	var side = (b-a).normalized().cross(Vector3.UP)*width*0.5
	quad(a-side,b-side,b+side,a+side,color)

func finish_batch(solid=false,architecture=true):
	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = batch.commit()
	if architecture:
		if buildings_mat.shader==null:
			buildings_mat.shader = preload("district.gdshader")
			buildings_mat.set_shader_parameter("architecture",true)
		mesh_node.material_override = buildings_mat
	else:
		var paving := ShaderMaterial.new()
		paving.shader = preload("district.gdshader")
		mesh_node.material_override = paving
	add_child(mesh_node)
	if solid:
		var body := StaticBody3D.new()
		var collider := CollisionShape3D.new()
		var shape := mesh_node.mesh.create_trimesh_shape()
		shape.backface_collision = true
		collider.shape = shape
		body.add_child(collider)
		mesh_node.add_child(body)
	batch = SurfaceTool.new()
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)

func buildings():
	var roofs = [Color("515f69"),Color("827e76"),Color("677677"),Color("59616b"),Color("796e63")]
	decor.rng.seed = profile.seed ^ 2939
	for id in CITY.buildings.size():
		batch.set_uv(Vector2(id,0))
		var poly = polygon(CITY.buildings[id])
		var roof = roofs[decor.rng.randi_range(0,roofs.size()-1)]
		var indices = Geometry2D.triangulate_polygon(poly)
		var floors = geo.buildings[id].floors
		var up = Vector3.UP*(floors*3.1)
		occlusion.register(poly,up.y)
		var brick = [Color("ad6b57"),Color("b4a08a"),Color("717d89"),Color("8e5645")][geo.buildings[id].style]
		for j in range(0,indices.size(),3):
			tri(v(poly[indices[j]])+up,v(poly[indices[j+1]])+up,v(poly[indices[j+2]])+up,roof)
		for j in poly.size():
			var a = v(poly[j])
			var b = v(poly[j-1])
			var axis = (b-a).normalized()
			quad(a,b,b+up,a+up,brick.darkened(abs(axis.z)*0.23))
			strip(a+up+Vector3.UP*0.04,b+up+Vector3.UP*0.04,0.55,Color("c3b6a4"))
	finish_batch(true)
	# Windows are decorative and excluded from collision.
	for id in CITY.buildings.size():
		batch.set_uv(Vector2(id,1))
		var poly = occlusion.footprints[id]
		var floors = geo.buildings[id].floors
		var style = geo.buildings[id].style
		decor.rooftop(self,poly,floors*3.1)
		for j in poly.size():
			var a = v(poly[j])
			var b = v(poly[j-1])
			var axis = (b-a).normalized()
			var outward = axis.cross(Vector3.UP)
			if Geometry2D.is_point_in_polygon(Vector2((a.x+b.x)*0.5+outward.x*0.1,(a.z+b.z)*0.5+outward.z*0.1),poly):
				outward = -outward
			var normal = outward*0.055
			if a.distance_to(b)>12:
				decor.frontage(self,a,b,outward,style+j)
			for k in range(1,int(a.distance_to(b))-2,4):
				for level in floors:
					var base = a+axis*k+Vector3.UP*(level*3.1+0.8)
					if level==0 and a.distance_to(b)>12 and abs(k+0.9-a.distance_to(b)*0.5)<2:
						continue
					var p = base+normal
					var q = p+axis*1.8
					quad(p,q,q+Vector3.UP*1.65,p+Vector3.UP*1.65,Color("ffc680") if (j+k+level)%7==0 else Color("263641"))
	finish_batch()
	occlusion.setup(buildings_mat)

func part(pos,size,color):
	var part_node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	box.material = mat
	part_node.mesh = box
	model.add_child(part_node)
	part_node.position = pos
	return part_node

func _ready():
	geo = Geography.new(profile)
	CITY = profile.data
	START = geo.spawn
	district = geo.start_block
	blocks = geo.blocks
	owners = geo.owners.duplicate()
	decor.lighting(self)
	decor.roads(self)
	buildings()
	add_child(player)
	player.position = START
	player.collision_mask = 7
	player.collision_layer = 8
	player.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.9
	collision.shape = capsule
	collision.position.y = 1.05
	player.add_child(collision)
	player.add_child(model)
	part(Vector3(0,1.25,0),Vector3(0.94,0.88,0.55),COLORS[0])
	part(Vector3(0,1.94,0),Vector3(0.54,0.55,0.55),Color("af7152"))
	part(Vector3(0,2.24,-0.09),Vector3(0.64,0.16,0.79),Color("ffda60"))
	for sign_value in [-1,1]:
		legs.append(part(Vector3(sign_value*0.23,0.5,0),Vector3(0.36,0.79,0.44),Color("192334")))
	for side in [-1,1]:
		part(Vector3(side*0.46,1.29,-0.27),Vector3(0.23,0.35,0.59),Color("254542"))
		part(Vector3(side*0.4,1.3,-0.61),Vector3(0.2,0.26,0.22),Color("af7152"))
	part(Vector3(0,1.57,0.24),Vector3(0.76,0.18,0.15),Color("233343"))
	part(Vector3(0,2.33,-0.04),Vector3(0.13,0.03,0.48),Color("fff0a6"))
	# A short barrel makes the facing direction readable from overhead.
	part(Vector3(0.24,1.36,-0.65),Vector3(0.19,0.22,0.94),Color("222b35"))
	add_child(life)
	life.populate(self)
	add_child(camera)
	camera.current = true
	camera.fov = 49
	var layer := CanvasLayer.new()
	add_child(layer)
	var marker := Control.new()
	layer.add_child(marker)
	marker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marker.draw.connect(func(): marker.draw_arc(marker.size*0.5, 15, 0, TAU, 40, Color("ffdf73"), 2, true))
	layer.add_child(ranks)
	ranks.setup(self)
	layer.add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	prompt.offset_bottom = -58
	prompt.offset_left = 230
	prompt.offset_right = -85
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	prompt.add_theme_color_override("font_color",Color("ffe18e"))
	prompt.add_theme_font_size_override("font_size",19)
	prompt.add_theme_constant_override("outline_size",8)
	layer.add_child(counter)
	counter.position = Vector2(14,96)
	counter.add_theme_constant_override("outline_size",6)
	layer.add_child(war)
	add_child(impact)
	impact.setup(self)
	war.setup(self)
	layer.add_child(radar)
	radar.setup(self)
	radar.update_map()
	layer.add_child(chart)
	chart.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	chart.draw.connect(draw_chart)
	manpower.setup(self)
	chart.hide()
	layer.add_child(hud)
	layer.add_child(directory)
	directory.setup(self)
	hud.position = Vector2(18,138)
	hud.hide()
	hud.text = "CONTROLS   /   F1 to close\nWASD   Move / drive     Shift   Sprint\nMouse   Aim     LMB   Fire     Wheel   Zoom\nE   Enter / exit     Space   Brake\nF   Talk     G   Recruit     Enter, hold and clear\nM   Map     P   Manpower     I   Influence     H   Roster     R   Reset\nF2   Rank stars     F3   Stats     Esc   Pause"
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("101a25ed")
	panel.border_color = Color("f4d273")
	panel.border_width_left = 3
	panel.content_margin_left = 12
	panel.content_margin_right = 12
	panel.content_margin_top = 7
	panel.content_margin_bottom = 7
	hud.add_theme_stylebox_override("normal",panel)
	hud.add_theme_font_size_override("font_size",15)
	hud.add_theme_constant_override("outline_size",0)
	hud.add_theme_color_override("font_outline_color",Color("111822"))
	print("Loaded ",blocks.size()," blocks and ",CITY.buildings.size()," footprints")

func _input(event):
	if directory.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode==KEY_ESCAPE or (event.keycode==KEY_H and not directory.name_field.has_focus()):
				directory.hide()
				get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_H and not chart.visible:
			directory.open()
			get_viewport().set_input_as_handled()
			return
		if event.keycode in [KEY_P,KEY_I] or (chart.visible and event.keycode==KEY_TAB):
			var current = (2 if manpower.influence_view else 1) if chart.visible and manpower.active else 0
			var mode = (current+1)%3 if event.keycode==KEY_TAB else (1 if event.keycode==KEY_P else 2)
			if mode==current or mode==0:
				manpower.active = false
				chart.visible = mode==0
			elif mode==1:
				manpower.open()
			else:
				manpower.open_influence()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_M:
			manpower.active = false
			chart.visible = not chart.visible
			release_trigger()
			return
		if event.keycode == KEY_R and impact.stunned<=0 and not war.fronts.local_fight() and not chart.visible:
			war.reset_player()
		if event.keycode == KEY_G and not chart.visible:
			war.recruit = true
		if event.keycode==KEY_F1:
			hud.visible = not hud.visible
		if event.keycode == KEY_F2:
			ranks.visible = not ranks.visible
		if event.keycode == KEY_F3:
			life.debug = not life.debug
		if event.keycode in [KEY_E,KEY_F] and not chart.visible:
			life.request = event.keycode
	if chart.visible and event is InputEventMouseButton:
		if manpower.active and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
			manpower.click(event.position,event.shift_pressed)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		trigger = event.pressed and not chart.visible and life.riding==null and impact.stunned<=0
		if trigger:
			click_position = event.position
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = maxf(32,zoom-4)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = minf(90,zoom+4)

func release_trigger():
	trigger = false
	click_position = null

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		release_trigger()

func face_pointer(pixel: Vector2):
	var origin = camera.project_ray_origin(pixel)
	var ray = camera.project_ray_normal(pixel)
	var point = Plane(Vector3.UP,player.position.y+1.3).intersects_ray(origin,ray)
	if point==null:
		return
	var offset = Vector3(point.x-player.position.x,0,point.z-player.position.z)
	if offset.length_squared()>0.01:
		aim = offset.normalized()
		model.rotation.y = atan2(-aim.x,-aim.z)

func gang(i):
	return owners[i]

func _physics_process(delta):
	impact.pause_motion(directory.visible or chart.visible)
	if directory.visible:
		return
	var x = int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A))
	var z = int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W))
	if not chart.visible:
		impact.update(delta)
	if chart.visible or impact.stunned>0:
		x = 0
		z = 0
	elif life.riding==null:
		var direction := Vector3(x,0,z).normalized()
		var pace = 10 if Input.is_key_pressed(KEY_SHIFT) and war.hp>30 else 5
		player.velocity = direction*pace
		player.move_and_slide()
		player.position = geo.clamp_point(player.position)
		if direction:
			stride += delta*player.velocity.length()*2.4
		for j in 2:
			legs[j].rotation.x = sin(stride)*0.6*(1 if j else -1) if direction else 0
	if not chart.visible:
		prompt.text = life.tick(delta,x,z)
	counter.visible = life.debug
	if life.debug:
		counter.text = "%d FPS    %d draws    %d people    %d cars    X %.1f  Z %.1f" % [Engine.get_frames_per_second(),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),life.walkers.size()+1-life.pop.pending.size(),life.cars.size(),player.position.x,player.position.z]
	var pos = player.position
	camera.position = pos+Vector3(0,zoom,zoom*0.34)
	camera.look_at(pos)
	occlusion.update(pos,camera.position,delta)
	war.projects.visibility()
	district = war.fronts.territory(pos)
	radar.update_map()
	if life.debug:
		counter.text += "\nWheel  Zoom     R  Reset"
	if chart.visible:
		chart.queue_redraw()
	else:
		if life.riding==null:
			face_pointer(click_position if click_position!=null else get_viewport().get_mouse_position())
		else:
			release_trigger()
		war.tick(delta,trigger or click_position!=null)
		if ranks.visible:
			ranks.queue_redraw()
		click_position = null
	Input.set_default_cursor_shape(Input.CURSOR_CROSS if not chart.visible and life.riding==null else Input.CURSOR_ARROW)

func draw_chart():
	if manpower.active:
		manpower.paint()
		return
	var scale_factor = maxf(0.01,minf((chart.size.x-24)/geo.size.x,(chart.size.y-130)/geo.size.y))
	var origin = (chart.size-geo.size*scale_factor)*0.5+Vector2(0,45)
	chart.draw_rect(Rect2(Vector2.ZERO,chart.size),Color("101822ee"))
	for i in blocks.size():
		var points = PackedVector2Array()
		for pt in blocks[i]:
			points.append(origin+pt*scale_factor)
		chart.draw_colored_polygon(points,COLORS[gang(i)].darkened(0.4))
		points.append(points[0])
		var edge = Color("ffcf5a") if war.border(i) else Color("101822")
		if i==district:
			edge = Color.WHITE
		if war.fronts.battles.has(i):
			edge = Color("ff4455")
		chart.draw_polyline(points,edge,3)
		if war.fronts.battles.has(i):
			var fight = war.fronts.battles[i]
			var mid = origin+Vector2(fight.gate.x,fight.gate.z)*scale_factor
			chart.draw_circle(mid,6,COLORS[fight.attack])
			chart.draw_rect(Rect2(mid-Vector2(16,13),Vector2(32,4)),Color.BLACK)
			chart.draw_rect(Rect2(mid-Vector2(16,13),Vector2(32*fight.held/war.fronts.hold_time,4)),COLORS[fight.attack])
		var c = CITY.blocks[i].c
		chart.draw_string(ThemeDB.fallback_font,origin+Vector2(c[0],c[1])*scale_factor+Vector2(-6,5),str(i+1))
		if scale_factor>0.65:
			chart.draw_string(ThemeDB.fallback_font,origin+Vector2(c[0],c[1])*scale_factor+Vector2(-20,18),"%d / %d" % [life.pop.quotas[i],life.pop.totals[i]],HORIZONTAL_ALIGNMENT_CENTER,40,10)
	chart.draw_string(ThemeDB.fallback_font,Vector2(14,109),"Tab   Manpower    •    Gold   Attackable    •    Red   Conflict    •    Yellow dot   You    •    Gang / population")
	draw_properties(origin,scale_factor)
	chart.draw_circle(origin+Vector2(player.position.x,player.position.z)*scale_factor,6,Color.YELLOW)

func draw_properties(origin,factor):
	var mouse = chart.get_local_mouse_position()
	var pos = (mouse-origin)/factor
	var block = geo.locate(pos)
	if block<0:
		return
	var selected = -1
	for id in geo.by_block[block]:
		var shape = occlusion.footprints[id]
		var hover = Geometry2D.is_point_in_polygon(pos,shape)
		var points = PackedVector2Array()
		for p in shape:
			points.append(origin+p*factor)
		var use = geo.conversions.get(geo.buildings[id].id,"")
		var tint = Color("09122055") if use=="" else (Color("ffb840") if use=="Construction" else Color("54e2ba"))
		chart.draw_colored_polygon(points,Color("ffda64bd") if hover else tint)
		if hover:
			selected = id
	var title = "#%02d   %s" % [block+1,CITY.blocks[block].name]
	var info = "%d buildings    /    %d residents" % [geo.by_block[block].size(),life.pop.totals[block]]
	var detail = "Hover a footprint to inspect estimates"
	if selected>=0:
		var record = geo.buildings[selected]
		title = "#%02d    /    Building %03d" % [block+1,selected+1]
		info = "%d m² footprint    /    %d floors" % [roundi(record.area),record.floors]
		detail = "Est. %d m² total    /    %d housing slots" % [roundi(record.floor_area),record.capacity]
		if geo.conversions.has(record.id):
			detail = "%s    /    %d displaced" % [geo.conversions[record.id],record.capacity]
	var at = Vector2(mouse.x+20 if mouse.x+314<chart.size.x else mouse.x-310,clampf(mouse.y-40,0,maxf(0,chart.size.y-86)))
	at.x = maxf(0,at.x)
	chart.draw_rect(Rect2(at,Vector2(290,82)),Color("091420f8"))
	chart.draw_rect(Rect2(at,Vector2(3,82)),Color("ffda64"))
	for j in 3:
		chart.draw_string(ThemeDB.fallback_font,at+Vector2(13,22+22*j),[title,info,detail][j],HORIZONTAL_ALIGNMENT_LEFT,270,14,Color("ffda64") if j==0 else Color.WHITE)

