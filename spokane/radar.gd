extends Control

# Local north-up map. Canvas clipping keeps roads and polygons inside its bezel.
var city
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

func update_map():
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
	draw_set_transform(origin,0,Vector2.ONE*ratio)
	for i in polygons.size():
		var tint = city.COLORS[city.gang(i)]
		draw_colored_polygon(polygons[i],tint.darkened(0.58))
	for road in roads:
		draw_polyline(road,Color("617084"),3.2)
	draw_set_transform(Vector2.ZERO)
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
	for npc in war.roster:
		if not npc.body.visible:
			continue
		var spot = npc.body.position
		var p = origin+Vector2(spot.x,spot.z)*ratio
		var tint = city.COLORS[npc.team]
		if npc.team!=war.org.team and npc.role in ["assault","defend"]:
			draw_circle(p,4,Color("ff4845"))
		else:
			draw_circle(p,3 if npc.role=="crew" else 2,tint)
	var facing = city.aim if city.life.riding==null else -city.life.riding.body.basis.z
	var dir = Vector2(facing.x,facing.z)
	var right = dir.orthogonal()
	draw_circle(center,8,INK)
	draw_colored_polygon(PackedVector2Array([center+dir*10,center-dir*6+right*6,center-dir*3,center-dir*6-right*6]),Color.WHITE)
	draw_rect(Rect2(Vector2.ONE,size-Vector2.ONE*2),Color("8394a7"),false,2)
	draw_rect(Rect2(4,4,18,20),INK)
	draw_string(ThemeDB.fallback_font,Vector2(8,19),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,12,GOLD)
