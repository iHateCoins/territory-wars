extends Node3D

@export_range(1,180,1) var hold_seconds: float = 30.0

const Geography = preload("geography.gd")
var profile = Geography.SPOKANE
var geo
var CITY
var START: Vector3
const COLORS = [Color("51dcb8"), Color("ff895b"), Color("b3a2ff"),Color("ffd45a"),Color("e773b5"),Color("6dbaff"),Color("d2ed75"), Color("8593a1")]
var GANGS = ["Foundry", "Signal", "Violet Club", "", "", "", ""]
var player := CharacterBody3D.new()
var camera := Camera3D.new()
var model = preload("human.gd").new()
var facade = preload("facades.gd").new()
var decor = preload("streetscape.gd").new()
var vegetation = preload("vegetation.gd").new()
var remnants = preload("remnants.gd").new()
var ink = preload("street_ink.gd").new()
var occlusion = preload("occlusion.gd").new()
var buildings_mat := ShaderMaterial.new()
# Custom shaders read vertex colors directly. Match StandardMaterial3D's
# albedo color space in both the opaque and see-through building passes.
var linear_palette := RenderingServer.get_current_rendering_method() != "gl_compatibility"
var batch := SurfaceTool.new()
var ranks = preload("rank_stars.gd").new()
var hud := Label.new()
var radar = preload("radar.gd").new()
var manpower = preload("manpower.gd").new()
var chart := Control.new()
var blocks := []
const MIN_ZOOM = 16.0
const MAX_ZOOM = 74.0
var zoom := 44.0:
	set(value):
		# Also clamp camera heights restored from older checkpoints.
		zoom = clampf(value,MIN_ZOOM,MAX_ZOOM)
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
	batch.set_color(color.srgb_to_linear() if linear_palette else color)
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
			buildings_mat.set_shader_parameter("envelope",preload("envelope.webp"))
			buildings_mat.set_shader_parameter("windows",preload("windows.webp"))
			buildings_mat.set_shader_parameter("brands",preload("brands.svg"))
			buildings_mat.set_shader_parameter("notices",preload("notices.svg"))
		mesh_node.material_override = buildings_mat
		# Camera occlusion removes triangles from the visible pass. Keep
		# shadows stable with the same geometry and no fade shader.
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var caster := MeshInstance3D.new()
		caster.name = "StaticCaster"
		caster.mesh = mesh_node.mesh
		caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		var depth := StandardMaterial3D.new()
		depth.cull_mode = BaseMaterial3D.CULL_DISABLED
		caster.material_override = depth
		mesh_node.add_child(caster)
	else:
		var paving := ShaderMaterial.new()
		paving.shader = preload("pavement.gdshader")
		paving.set_shader_parameter("aggregate",preload("asphalt.webp"))
		mesh_node.name = "Streets"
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
		var poly = polygon(CITY.buildings[id])
		var info = geo.buildings[id]
		occlusion.register(poly,info.floors*3.1)
		facade.shell(self,id,poly,info,roofs[decor.rng.randi_range(0,roofs.size()-1)])
	finish_batch(true)
	# All facade and rooftop details share one visual-only mesh.
	for id in CITY.buildings.size():
		facade.details(self,id,occlusion.footprints[id],geo.buildings[id])
	finish_batch()
	occlusion.setup(buildings_mat)

# Surface wear is visual only. A separate RNG keeps simulation and planting stable.
func apply_weathering(value):
	ink.material.set_shader_parameter("degradation",clampf(value,0,1))
	var rng = RandomNumberGenerator.new()
	rng.seed = profile.seed ^ 52017
	var offset = Vector2(rng.randf_range(0,120),rng.randf_range(0,120))
	for mat in [get_node("Streets").material_override,buildings_mat,occlusion.ghost]:
		mat.set_shader_parameter("weather_offset",offset)
		mat.set_shader_parameter("degradation",clampf(value,0,1))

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
	vegetation.build(self)
	remnants.build(self)
	ink.build(self)
	apply_weathering(profile.get("degradation",0.55))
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
	model.dress(life.models,COLORS[0],true,0,true)
	model.pose(0.0,Vector3.ZERO)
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
	hud.text = "CONTROLS   /   F1 to close\nWASD   Move / drive     Shift   Sprint\nMouse   Aim     LMB   Fire     Wheel   Zoom\nE   Interact     F   Enter / exit car     Space   Brake     G   Recruit"
	if war.ground:
		hud.text += "\nR   Reload     Tab   Inventory / shop / trunk     Q   Switch task     J   Finances"
	hud.text += "\nM   Map     H   Roster     Esc   Back / pause\nF2   Rank stars     F3   Stats     F9   Reset"
	if war.ground:
		hud.text += "     F4   Command override"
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
	if chart.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_M,KEY_ESCAPE,KEY_J]:
			manpower.close()
		elif event is InputEventMouse:
			manpower.pointer(event)
		get_viewport().set_input_as_handled()
		return
	if war.org.team in war.projects.defeated:
		return
	if directory.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode==KEY_ESCAPE or (event.keycode==KEY_H and not directory.name_field.has_focus()):
				directory.hide()
				get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if war.ground and war.start.q.key(event.keycode):
			get_viewport().set_input_as_handled()
			return
		if war.ground and event.keycode in [KEY_H,KEY_M,KEY_J]:
			war.start.q.menu = false
		if event.keycode==KEY_H and not chart.visible:
			directory.open()
			get_viewport().set_input_as_handled()
			return
		if event.keycode==KEY_F4 and war.ground:
			war.start.override_rank = not war.start.override_rank
			life.say("Command override "+("enabled" if war.start.override_rank else "disabled"))
		if event.keycode==KEY_M or (war.ground and event.keycode==KEY_J):
			hud.hide()
			manpower.open(event.keycode==KEY_J)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F9 and impact.stunned<=0 and not war.fronts.local_fight() and not chart.visible:
			war.reset_player()
		if event.keycode==KEY_Q and war.ground:
			if war.start.wallet.cash>0:
				war.start.returning = not war.start.returning
			elif war.org.player_rank==1 and war.start.drops(war.start.wallet)>0:
				var bag = war.start.wallet
				if war.start.drops(bag)<war.start.DROP_LIMIT:
					bag.turn_in = not bag.get("turn_in",false)
			elif war.org.player_rank in [1,2,3] and war.start.wallet.goods==0:
				war.start.officer_duty = not war.start.officer_duty
			war.start.next_review = 0
		if event.keycode==KEY_E and war.ground:
			war.start.request = true
		if event.keycode == KEY_G and not chart.visible:
			war.recruit = true
		if event.keycode == KEY_F10:
			var env = camera.environment
			if RenderingServer.get_current_rendering_method() == "forward_plus":
				env.ssao_enabled = not env.ssao_enabled
				env.glow_enabled = env.ssao_enabled
				life.say("Ambient occlusion and glow " + ("on" if env.ssao_enabled else "off"))
			else:
				life.say("Ambient occlusion and glow require Forward+")
			get_viewport().set_input_as_handled()
			return
		if event.keycode==KEY_F1:
			hud.visible = not hud.visible
		if event.keycode == KEY_F2:
			ranks.visible = not ranks.visible
		if event.keycode == KEY_F3:
			life.debug = not life.debug
		if event.keycode==KEY_F or (event.keycode==KEY_E and not war.ground):
			if war.ground:
				war.start.q.menu = false
			life.request = event.keycode
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if war.ground and event.pressed and war.start.q.click(event.position):
			release_trigger()
			get_viewport().set_input_as_handled()
			return
		trigger = event.pressed and not chart.visible and life.riding==null and impact.stunned<=0
		if trigger:
			click_position = event.position
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom -= 4
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom += 4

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
	if war.org.team in war.projects.defeated:
		impact.pause_motion(true)
		prompt.text = "DEFEAT   •   Your last HQ fell. Press Esc to load or return to the main menu."
		return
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
	if not chart.visible:
		prompt.text = life.tick(delta,x,z)
	counter.visible = life.debug
	if life.debug:
		counter.text = "%d FPS    %d draws    %d people    %d cars    X %.1f  Z %.1f" % [Engine.get_frames_per_second(),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),life.walkers.size()+1-life.pop.pending.size(),life.cars.size(),player.position.x,player.position.z]
	var pos = player.position
	camera.position = pos+Vector3(0,zoom,zoom*0.34)
	camera.look_at(pos)
	occlusion.update(pos,camera.position,delta)
	vegetation.focus(pos,camera.position)
	war.projects.visibility()
	district = war.fronts.territory(pos)
	radar.update_map()
	if life.debug:
		counter.text += "\nWheel  Zoom     F9  Reset"
	if chart.visible:
		chart.queue_redraw()
	else:
		if life.riding==null:
			face_pointer(click_position if click_position!=null else get_viewport().get_mouse_position())
		else:
			release_trigger()
		war.tick(delta,trigger or click_position!=null)
		if player.visible:
			model.advance(delta,player.position,0.0)
		else:
			model.last = Vector3.INF
		life.animate_driver(delta)
		for n in life.walkers:
			n.body.advance(delta,n.body.position,n.body.position.distance_squared_to(player.position))
		if ranks.visible:
			ranks.queue_redraw()
		click_position = null
	Input.set_default_cursor_shape(Input.CURSOR_CROSS if not chart.visible and life.riding==null else Input.CURSOR_ARROW)

func draw_chart():
	manpower.paint()
