extends Control

# One atlas for the three star finishes. Centered offsets are in star widths
# from the bottom row, keeping the boss triangle clear of the character.
const CELL = 64
const GREY = Color("b6bdc6")
const GOLD = Color("ffcf43")
const FINISH = [0,1,2,2,2]
const LAYOUT = [
	[Vector2.ZERO],
	[Vector2.ZERO],
	[Vector2.ZERO],
	[Vector2(-0.49,0),Vector2(0.49,0)],
	[Vector2(-0.49,0),Vector2(0.49,0),Vector2(0,-0.83)]
]
var city
var atlas: ImageTexture
var tiles = {}
var roof_limit: float
const TILE = 32.0

func make_atlas():
	var image = Image.create(CELL*3,CELL,false,Image.FORMAT_RGBA8)
	var polygon = PackedVector2Array()
	for k in 10:
		polygon.append(Vector2.UP.rotated(k*TAU/10)*(24.5 if k%2==0 else 11.7))
	for y in CELL:
		for x in CELL:
			var p = Vector2(x+0.5-32,y+0.5-34)
			var distance = INF
			for k in 10:
				distance = minf(distance,p.distance_to(Geometry2D.get_closest_point_to_segment(p,polygon[k-1],polygon[k])))
			var inside = Geometry2D.is_point_in_polygon(p,polygon)
			if not inside and distance>4:
				continue
			for style in 3:
				var color = Color("111924")
				if inside:
					color = GOLD if style==2 else GREY
				if style==1 and (inside or distance<1.2):
					color = Color("758396") if inside and distance>2.8 else GOLD
				image.set_pixel(style*CELL+x,y,color)
	image.fix_alpha_edges()
	image.generate_mipmaps()
	return image

func setup(world):
	city = world
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	atlas = ImageTexture.create_from_image(make_atlas())
	# Only test roofs in tiles touched by the head-to-camera sightline.
	roof_limit = city.occlusion.heights.max()
	for i in city.occlusion.bounds.size():
		var rect = city.occlusion.bounds[i]
		for x in range(floori(rect.position.x/TILE),floori(rect.end.x/TILE)+1):
			for z in range(floori(rect.position.y/TILE),floori(rect.end.y/TILE)+1):
				var key = Vector2i(x,z)
				if not tiles.has(key):
					tiles[key] = []
				tiles[key].append(i)

func obscured(head):
	var eye = city.camera.position
	var oc = city.occlusion
	var far = head.lerp(eye,clampf((roof_limit-head.y)/(eye.y-head.y),0,1))
	var a = Vector2i(floori(head.x/TILE),floori(head.z/TILE))
	var b = Vector2i(floori(far.x/TILE),floori(far.z/TILE))
	for x in range(mini(a.x,b.x),maxi(a.x,b.x)+1):
		for z in range(mini(a.y,b.y),maxi(a.y,b.y)+1):
			for i in tiles.get(Vector2i(x,z),[]):
				if oc.fading.get(i,0.0)<0.65 and oc.obstructs(i,head,eye):
					return true
	return false

func diameter():
	return roundf(clampf(size.y/72.0+2.0-(city.zoom-44)*0.065,13,18))

func marker_rect(pos,rank,bar=false,player=false):
	var cam = city.camera
	var head = pos+Vector3.UP*2.33
	if not cam.is_position_in_frustum(head) or (not player and obscured(head)):
		return Rect2()
	var at = cam.unproject_position(head)
	# Account for the projected cap, active health bar and player ring.
	var gap = maxf(6,0.55*size.y/city.zoom+2)
	if bar:
		gap = maxf(gap,19)
	if player:
		gap = maxf(gap,cam.unproject_position(pos).y-at.y+17)
	var d = diameter()
	var extent = Vector2(1 if rank<3 else 1.98,1.83 if rank==4 else 1)*d
	return Rect2((at-Vector2(extent.x*0.5,extent.y+gap)).round(),extent)

func badge(rect,rank):
	if not rect.has_area():
		return
	var d = diameter()
	var source = Rect2(CELL*FINISH[rank],0,CELL,CELL)
	var origin = rect.end-Vector2((rect.size.x+d)*0.5,d)
	for offset in LAYOUT[rank]:
		draw_texture_rect_region(atlas,Rect2((origin+offset*d).round(),Vector2.ONE*d),source)

func _draw():
	if city==null or city.chart.visible or city.directory.visible:
		return
	var war = city.war
	for n in war.roster:
		if not city.camera.is_position_in_frustum(n.body.position) or not war.fronts.standing(n):
			continue
		var active = n.role=="crew" or n in war.rivals
		badge(marker_rect(n.body.position,n.rank,active),n.rank)
	if city.life.riding==null and city.impact.stunned<=0 and city.player.visible:
		var rank = war.org.player_rank
		badge(marker_rect(city.player.position,rank,false,true),rank)
