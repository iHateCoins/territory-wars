extends RefCounted

const Plan = preload("planting.gd")
const CLAIM = 0
const PAUL = 3
const POSTER = 4
var walls := []
var sites := []
var pixels: Image
var territory: ImageTexture
var material = ShaderMaterial.new()

# Only called for solid service bays deliberately skipped by the window pass.
func wall(id,center,axis,outward,width):
	if outward.z<0.52: return
	if axis.x<0: axis = -axis
	var half = minf(2.1,width*0.43)
	walls.append({"id":id,"p":center+outward*0.055+Vector3.UP*1.48,
		"x":axis*half,"y":Vector3.UP*half*0.31})

func refresh(w):
	if territory==null: return
	for i in w.owners.size():
		var team = w.gang(i)
		var active = team>=0 and team<w.COLORS.size() and team!=w.war.start.NEUTRAL
		pixels.set_pixel(i,0,w.COLORS[team] if active else Color.TRANSPARENT)
	territory.update(pixels)

# The single rumor needs a clear view when the player stands beside it.
func readable(w,site):
	var eye = site.p+Vector3(0,32,10.88)
	for i in w.occlusion.bounds.size():
		if not w.occlusion.bounds[i].grow(11.0).has_point(Vector2(site.p.x,site.p.z)): continue
		for k in range(-2,3):
			if w.occlusion.obstructs(i,site.p+site.x*k*0.5,eye): return false
	return true

func plan(w):
	var density = clampf(w.profile.get("street_ink",0.65),0,1)
	if density==0: return
	var rng = RandomNumberGenerator.new()
	rng.seed = int(w.profile.seed)^93817
	var used = {}
	for spot in walls:
		if used.has(spot.id) or rng.randf()>density: continue
		used[spot.id] = true
		spot.row = POSTER+rng.randi_range(0,1)
		sites.append(spot)
	var map = Plan.new()
	map.index_map(w.profile,w.decor.furniture.sites)
	for green in map.zones: map.polygon(green.poly,"exclude")
	for b in w.CITY.blocks:
		for hole in b.get("holes",[]): map.polygon(hole,"exclude")
	for plant in w.vegetation.layout.sites: map.reserve(plant.p,plant.r)
	for prop in w.remnants.sites: map.reserve(prop.p,w.remnants.RADIUS[prop.kind])
	var rumors = []
	for id in w.blocks.size():
		var poly = w.blocks[id]
		if poly.size()<3: continue
		var box = Rect2(poly[0],Vector2.ZERO)
		for p in poly: box = box.expand(p)
		var placed = 0
		var target = clampi(ceili(box.get_area()*density/4100.0),1,6)
		var fallback = RandomNumberGenerator.new()
		fallback.seed = int(w.profile.seed)^id^931
		var dice = rng
		for attempt in 500:
			if attempt==180:
				if placed>0: break
				dice = fallback
				target = 1
			if placed>=target: break
			var p = box.position+box.size*Vector2(dice.randf(),dice.randf())
			if not Geometry2D.is_point_in_polygon(p,poly): continue
			# Overlapping circles cover the entire strip, even across angled streets.
			var dir = Vector2.from_angle(dice.randf_range(-0.23,0.23))
			var half = dice.randf_range(2.85,3.87) if attempt<180 else 2.15
			var clear = true
			for j in range(-3,4):
				var q = p+dir*half*j/3.0
				if not map.clear(q,half*0.33) or map.near_edge(q,poly,half*0.33):
					clear = false
					break
			if not clear: continue
			var row = CLAIM if placed==0 else rng.randi_range(1,2)
			var site = {"id":id,"row":row,"p":w.v(p,w.decor.pavement.DECK+0.034),
				"x":w.v(dir)*half,"y":w.v(dir.orthogonal())*half*0.25}
			sites.append(site)
			if row==2: rumors.append(site)
			map.reserve(p,10.0)
			placed += 1
	# One unsigned rumor per map at most. It never replaces a territorial mark.
	if not rumors.is_empty():
		var start = rng.randi_range(0,rumors.size()-1)
		for j in rumors.size():
			var candidate = rumors[(start+j)%rumors.size()]
			if readable(w,candidate):
				candidate.row = PAUL
				break

func build(w):
	plan(w)
	if sites.is_empty(): return
	pixels = Image.create(maxi(1,w.blocks.size()),1,false,Image.FORMAT_RGBA8)
	territory = ImageTexture.create_from_image(pixels)
	material.shader = preload("street_ink.gdshader")
	material.set_shader_parameter("artwork",preload("street_ink.svg"))
	material.set_shader_parameter("territory",territory)
	material.set_shader_parameter("fade_map",w.occlusion.mask)
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for site in sites:
		st.set_normal(site.x.cross(site.y).normalized())
		st.set_uv(Vector2(site.row,site.id))
		for i in [0,1,2,2,3,0]:
			var uv = w.facade.CORNERS[i]
			st.set_uv2(uv)
			st.add_vertex(site.p+site.x*(2*uv.x-1)+site.y*(1-2*uv.y))
	var node = MeshInstance3D.new()
	node.name = "StreetInk"
	node.mesh = st.commit()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.add_child(node)
