extends RefCounted

# Input is the same local metre coordinate system as the road and block data.
const Geo = preload("geography.gd")
const Pavement = preload("pavement.gd")
const CELL = 16.0
const GREEN = ["park","wood","grass"]
const TREE = 0
const PINE = 1
const SHRUB = 2
const TUFT = 3
var sites := []
var counts := [0,0,0,0]
var zones := []
var exclusions := []
var grid := {}
var bounds: Rect2
var rng = RandomNumberGenerator.new()
var density = 1.0
var conifers = 0.33
var dryness = 0.35
var tint = Color.WHITE

func land(tags):
	if tags.get("natural","") in ["water","wetland","bare_rock","beach"] or tags.has("water") or tags.has("building"):
		return "exclude"
	if tags.get("amenity","") in ["parking","parking_space"] or tags.get("leisure","") in ["pitch","playground"] or tags.get("surface","") in ["paved","asphalt","concrete"]:
		return "exclude"
	if tags.get("natural","")=="wood" or tags.get("landuse","")=="forest":
		return "wood"
	if tags.get("landuse","") in ["grass","meadow","village_green"] or tags.get("natural","") in ["grassland","scrub"]:
		return "grass"
	if tags.get("leisure","") in ["park","garden","nature_reserve","recreation_ground"] or tags.get("landuse","")=="recreation_ground":
		return "park"
	return ""

func index_region(rect,record):
	var first = Vector2i((rect.position/CELL).floor())
	var last = Vector2i((rect.end/CELL).floor())
	for x in range(first.x,last.x+1):
		for y in range(first.y,last.y+1):
			var key = Vector2i(x,y)
			if not grid.has(key): grid[key] = []
			grid[key].append(record)

func polygon(points,kind,holes=[]):
	var poly = Geo.polygon(points)
	if poly.size()<3 or Geo.area(poly)<0.01: return
	var rect = Rect2(poly[0],Vector2.ZERO)
	for p in poly: rect = rect.expand(p)
	if not rect.intersects(bounds): return
	var region = {"kind":kind,"poly":poly,"box":rect,"holes":[]}
	for ring in holes:
		var inner = Geo.polygon(ring)
		if inner.size()>=3: region.holes.append(inner)
	if kind in GREEN: zones.append(region)
	if kind in ["building","exclude"]: exclusions.append(region)
	index_region(rect.grow(3.0).intersection(bounds),region)

func near_edge(p,poly,r):
	for i in poly.size():
		if Geometry2D.get_closest_point_to_segment(p,poly[i-1],poly[i]).distance_squared_to(p)<r*r:
			return true
	return false

func zone_at(p):
	var zone = ""
	for item in grid.get(Vector2i((p/CELL).floor()),[]):
		if item.kind not in GREEN and item.kind!="block": continue
		if not item.box.has_point(p) or not Geometry2D.is_point_in_polygon(p,item.poly): continue
		for hole in item.holes:
			if Geometry2D.is_point_in_polygon(p,hole): return "exclude"
		if item.kind!="block" or zone=="": zone = item.kind
	return zone

func clear(p,r):
	if not bounds.grow(-r).has_point(p): return false
	for item in grid.get(Vector2i((p/CELL).floor()),[]):
		match item.kind:
			"road":
				var margin = Pavement.HALF+Pavement.WALK+r+0.1
				if Geometry2D.get_closest_point_to_segment(p,item.a,item.b).distance_squared_to(p)<margin*margin:
					return false
			"circle":
				if p.distance_to(item.p)<item.r+r: return false
			"building","exclude":
				var gap = r+(0.56 if item.kind=="building" else 0.1)
				if item.box.grow(gap).has_point(p) and (Geometry2D.is_point_in_polygon(p,item.poly) or near_edge(p,item.poly,gap)):
					return false
			"park","grass","wood":
				for hole in item.holes:
					if Geometry2D.is_point_in_polygon(p,hole) or near_edge(p,hole,r): return false
	return true

func reserve(p,r):
	index_region(Rect2(p,Vector2.ZERO).grow(r+2.5),{"kind":"circle","p":p,"r":r})

func plant(p,kind,scale,zone):
	var r = [2.18,1.73,0.97,0.54][kind]*scale
	if not clear(p,r): return false
	sites.append({"p":p,"kind":kind,"r":r,"scale":scale,"zone":zone,
		"yaw":rng.randf()*TAU,"tone":rng.randf_range(0.78,1.14),"dry":rng.randf()<dryness})
	counts[kind] += 1
	reserve(p,r)
	return true

# Also used to check salvage sites when vegetation is disabled.
func index_map(profile,fixtures):
	bounds = Rect2(Vector2.ZERO,profile.size)
	var data = profile.data
	for b in data.get("blocks",[]):
		var zone = land(b.get("tags",{}))
		polygon(b.poly,"block" if zone=="" else zone,b.get("holes",[]))
	for area in data.get("areas",[]):
		var zone = land(area.get("tags",{}))
		if zone!="": polygon(area.get("poly",[]),zone,area.get("holes",[]))
	for footprint in data.get("buildings",[]):
		polygon(footprint,"building")
	for line in data.get("roads",[]):
		for j in range(1,line.size()):
			var a = Vector2(line[j-1][0],line[j-1][1])
			var b = Vector2(line[j][0],line[j][1])
			if a==b: continue
			var rect = Rect2(a,Vector2.ZERO).expand(b).grow(Pavement.HALF+Pavement.WALK+2.6)
			if rect.intersects(bounds):
				index_region(rect.intersection(bounds),{"kind":"road","a":a,"b":b})
	for fixture in fixtures:
		reserve(fixture.point,fixture.radius+0.25)
	if profile.has("spawn"):
		reserve(Vector2(profile.spawn.x,profile.spawn.z),2.2)

func plan(profile,fixtures=[]):
	sites.clear()
	zones.clear()
	exclusions.clear()
	counts = [0,0,0,0]
	grid.clear()
	var cfg = profile.get("vegetation",{})
	bounds = Rect2(Vector2.ZERO,profile.size)
	density = clampf(cfg.get("density",1.0),0,2)
	conifers = clampf(cfg.get("conifers",0.33),0,1)
	dryness = clampf(cfg.get("dryness",0.35),0,1)
	tint = Color(cfg.get("tint","ffffff"))
	rng.seed = int(profile.seed)^691927
	if density==0: return
	index_map(profile,fixtures)
	# Large plants get first choice. A jittered grid bounds the work and
	# avoids repeated random trials on a fully occupied lot.
	for pass_id in 2:
		var spacing = (8.3 if pass_id==0 else 5.3)/sqrt(density)
		for x in ceili(profile.size.x/spacing):
			for y in ceili(profile.size.y/spacing):
				var p = Vector2(x+rng.randf(),y+rng.randf())*spacing
				var zone = zone_at(p)
				if zone=="" or zone=="exclude": continue
				if pass_id==0:
					var chance = {"wood":1.0,"park":0.81,"block":0.29,"grass":0.04}[zone]
					if rng.randf()<chance:
						plant(p,PINE if rng.randf()<conifers else TREE,rng.randf_range(0.64,1.07),zone)
				else:
					if zone=="block" and rng.randf()>0.26: continue
					var brush = rng.randf()<(0.15 if zone=="grass" else 0.36)
					if plant(p,SHRUB if brush else TUFT,rng.randf_range(0.57,1.09),zone):
						for j in (2 if zone=="block" else 5):
							var q = p+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(0.78,2.2)
							if zone_at(q)==zone:
								plant(q,TUFT,rng.randf_range(0.45,0.84),zone)
	# Colonise the sheltered margins of long walls. The same tests still
	# reject interiors, narrow alleys, roads, and hard-surface exclusions.
	for record in exclusions:
		if record.kind!="building": continue
		var poly = record.poly
		for i in poly.size():
			var a = poly[i-1]
			var b = poly[i]
			var edge = a.direction_to(b)
			var normal = edge.orthogonal()
			var length = a.distance_to(b)
			if length<5: continue
			if Geometry2D.is_point_in_polygon((a+b)*0.5+normal*0.1,poly):
				normal = -normal
			var distance = rng.randf_range(1.5,8.0)/density
			while distance<length-1.0:
				var center = a+edge*distance+normal*1.02
				var zone = zone_at(center)
				if zone in GREEN or zone=="block":
					for j in 4:
						var point = center+edge*(j-1.5)*0.68+normal*rng.randf_range(-0.08,0.19)
						if zone_at(point)==zone:
							plant(point,TUFT,rng.randf_range(0.42,0.72),zone)
				distance += rng.randf_range(9.0,18.0)/density
	grid.clear()

# Scan-convert projected rings once per map. The pavement shader samples
# this mask only inside lots, leaving the road and sidewalk passes intact.
func paint_ring(image,poly,scale,value):
	var points = PackedVector2Array()
	var first = image.get_height()
	var last = 0
	for p in poly:
		var q = p*scale
		points.append(q)
		first = mini(first,floori(q.y))
		last = maxi(last,ceili(q.y))
	for row in range(maxi(first,0),mini(last,image.get_height())):
		var y = row+0.5
		var hits = PackedFloat32Array()
		for i in points.size():
			var a = points[i-1]
			var b = points[i]
			if (a.y>y)!=(b.y>y):
				hits.append(a.x+(b.x-a.x)*(y-a.y)/(b.y-a.y))
		hits.sort()
		for i in range(1,hits.size(),2):
			var x = maxi(0,ceili(hits[i-1]-0.5))
			var end = mini(image.get_width(),ceili(hits[i]-0.5))
			if end>x: image.fill_rect(Rect2i(x,row,end-x,1),value)

func ground_mask():
	var ratio = minf(2.0,2048.0/maxf(bounds.size.x,bounds.size.y))
	var size = Vector2i((bounds.size*ratio).ceil())
	var image = Image.create(size.x,size.y,false,Image.FORMAT_R8)
	var scale = Vector2(size)/bounds.size
	image.fill(Color.BLACK)
	# Feather the edges of spontaneous growth on untagged lots. Draw
	# successive bands globally so small patches never erase larger ones.
	for band in [0.99,0.78,0.59,0.41,0.27]:
		var value = Color(1.0-band*0.89,0,0)
		for site in sites:
			if site.zone!="block": continue
			if site.kind==TUFT and band!=0.78 and band!=0.41: continue
			var spread = [5.5,4.6,2.5,1.24][site.kind]*site.scale*band
			var ring = PackedVector2Array()
			for i in 10:
				var angle = TAU*i/10
				var extent = 0.94+0.13*sin(angle*3+site.yaw)+0.09*cos(angle*4-site.yaw)
				ring.append(site.p+Vector2.from_angle(angle)*spread*extent)
			paint_ring(image,ring,scale,value)
	for area in zones:
		paint_ring(image,area.poly,scale,Color.WHITE)
	for area in zones:
		for hole in area.holes:
			paint_ring(image,hole,scale,Color.BLACK)
	for area in exclusions:
		paint_ring(image,area.poly,scale,Color.BLACK)
	return ImageTexture.create_from_image(image)
