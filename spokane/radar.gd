extends Control

# Local north-up map. Canvas clipping keeps roads and polygons inside its bezel.
var city
var atlas = SubViewport.new()
var ink = Node2D.new()
var owners = []
var dot
var refreshes = 0
var dots_drawn = 0
var polygons := []
var roads := []
const INK = Color("101926")
const GOLD = Color("ffda64")

func setup(world):
	city = world
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for block in world.blocks:
		var c = Vector2.ZERO
		for p in block:
			c += p
		c /= block.size()
		var shape = PackedVector2Array()
		for p in block:
			shape.append(c+(p-c)*0.90)
		polygons.append(shape)
	for line in world.CITY.roads:
		var points = PackedVector2Array()
		for p in line:
			points.append(Vector2(p[0],p[1]))
		roads.append(points)

	# The offscreen viewport renders once per ownership change, in world units.
	atlas.size = Vector2i(world.geo.size.ceil())+Vector2i(2,1)
	atlas.world_2d = World2D.new()
	atlas.disable_3d = true
	atlas.transparent_bg = true
	atlas.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(atlas)
	atlas.add_child(ink)
	ink.draw.connect(paint_atlas)
	var pixels = Image.create(16,16,false,Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			pixels.set_pixel(x,y,Color(1,1,1,clampf(8-Vector2(x-7.5,y-7.5).length(),0,1)))
	dot = ImageTexture.create_from_image(pixels)

func paint_atlas():
	for i in polygons.size():
		ink.draw_colored_polygon(polygons[i],city.COLORS[city.gang(i)].darkened(0.58))
	for road in roads:
		ink.draw_polyline(road,Color("617084"),3.2)

func update_map():
	if owners!=city.owners:
		owners = city.owners.duplicate()
		city.ink.refresh(city)
		ink.queue_redraw()
		atlas.render_target_update_mode = SubViewport.UPDATE_ONCE
		refreshes += 1
	var side = clampf(get_viewport_rect().size.y*0.265,116,218)
	size = Vector2.ONE*side
	position = Vector2(18,get_viewport_rect().size.y-side-35)
	queue_redraw()

func _draw():
	var center = size*0.5
	var war = city.war
	var focus = Vector2(city.player.position.x,city.player.position.z)
	var ratio = size.x/(390.0 if city.life.riding!=null else 290.0)
	var origin = center-focus*ratio
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	draw_texture_rect(atlas.get_texture(),Rect2(origin,Vector2(atlas.size)*ratio),false)
	var objective = war.fronts.focus
	if objective>=0:
		var point = city.CITY.blocks[objective].c
		var p = origin+Vector2(point[0],point[1])*ratio
		var diff = p-center
		var edge = maxf(absf(diff.x),absf(diff.y))
		if edge>center.x-12:
			p = center+diff*(center.x-12)/edge
		draw_arc(p,8,0,TAU,24,GOLD,2,true)
		draw_circle(p,3,GOLD)
	dots_drawn = 0
	var bounds = Rect2(Vector2.ZERO,size).grow(4)
	for npc in war.roster:
		if not npc.body.visible:
			continue
		var spot = npc.body.position
		var p = origin+Vector2(spot.x,spot.z)*ratio
		if not bounds.has_point(p):
			continue
		var hostile = npc.team!=war.org.team and npc.role in ["assault","defend","respond"]
		var radius = 4 if hostile else (3 if npc.role=="crew" else 2)
		draw_texture_rect(dot,Rect2(p-Vector2.ONE*radius,Vector2.ONE*radius*2),false,Color("ff4845") if hostile else city.COLORS[npc.team])
		dots_drawn += 1
	var facing = city.aim if city.life.riding==null else -city.life.riding.body.basis.z
	var dir = Vector2(facing.x,facing.z)
	var right = dir.orthogonal()
	draw_circle(center,8,INK)
	draw_colored_polygon(PackedVector2Array([center+dir*10,center-dir*6+right*6,center-dir*3,center-dir*6-right*6]),Color.WHITE)
	draw_rect(Rect2(Vector2.ONE,size-Vector2.ONE*2),Color("8394a7"),false,2)
	draw_rect(Rect2(4,4,18,20),INK)
	draw_string(ThemeDB.fallback_font,Vector2(8,19),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,12,GOLD)

