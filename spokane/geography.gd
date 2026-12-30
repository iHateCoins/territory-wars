extends RefCounted

# Immutable import + scenario metadata. The live campaign owns the changes.
const SPOKANE = {
	"id":"downtown-spokane", "version":1, "seed":2147, "name":"Downtown Spokane",
	"degradation":0.72,
	"remnants":0.65,
	"advertising":0.52,
	"notice_share":0.32,
	"street_ink":0.72,
	"vegetation":{"density":1.0,"conifers":0.56,"dryness":0.43},
	"size":Vector2(1126,667), "data":preload("city.gd").DATA,
	"spawn":Vector3(351,0,380), "anchors":[Vector2(349,351),Vector2(693,348),Vector2(964,346)]
}
var source
var size: Vector2
var blocks := []
var owners := []
var start_block := 0
var spawn: Vector3
var buildings := []
var by_block := []
var residents := []
var conversions := {}

static func signature(profile):
	return [profile.id,profile.version,profile.seed]

static func polygon(points):
	var result := PackedVector2Array()
	for p in points:
		result.append(Vector2(p[0],p[1]))
	if result.size()>1 and result[0]==result[-1]:
		result.remove_at(result.size()-1)
	return result

static func area(poly):
	var total = 0.0
	for j in poly.size():
		total += poly[j-1].cross(poly[j])
	return absf(total)*0.5

func locate(point):
	for i in blocks.size():
		if Geometry2D.is_point_in_polygon(point,blocks[i]):
			return i
	return -1

func clamp_point(pos,margin=1):
	return pos.clamp(Vector3(margin,0,margin),Vector3(size.x-margin,0,size.y-margin))

func _init(profile=SPOKANE):
	source = profile
	size = profile.size
	var centers = []
	for b in profile.data.blocks:
		blocks.append(polygon(b.poly))
		centers.append(Vector2(b.c[0],b.c[1]))
		by_block.append([])
	# Unauthored maps start centrally, then use farthest separated centers.
	var anchors = profile.get("anchors",[]).duplicate()
	if anchors.is_empty():
		var middle = centers[0]
		for c in centers:
			if c.distance_to(size/2)<middle.distance_to(size/2):
				middle = c
		anchors.append(middle)
		while anchors.size()<mini(3,centers.size()):
			var best = -1.0
			var next
			for c in centers:
				var dist = INF
				for a in anchors:
					dist = minf(dist,c.distance_squared_to(a))
				if dist>best:
					best = dist
					next = c
			anchors.append(next)
	for c in centers:
		var team = 0
		for j in anchors.size():
			if c.distance_squared_to(anchors[j])<c.distance_squared_to(anchors[team]):
				team = j
		owners.append(team)
	var closest = INF
	for i in centers.size():
		var dist = centers[i].distance_squared_to(anchors[0])
		if owners[i]==0 and dist<closest:
			closest = dist
			start_block = i
	var rng = RandomNumberGenerator.new()
	rng.seed = profile.seed
	for id in profile.data.buildings.size():
		var poly = polygon(profile.data.buildings[id])
		var center = Vector2.ZERO
		for p in poly:
			center += p
		var block = locate(center/poly.size())
		var tags = profile.data.get("attributes",{}).get(str(id),{})
		var floors = maxi(1,int(tags.get("building:levels",rng.randi_range(2,6))))
		var kind = tags.get("building:use",tags.get("building","unknown"))
		var sqm = area(poly)
		var capacity = -1
		if tags.has("building:flats"):
			capacity = roundi(float(tags["building:flats"])*2.5)
		elif kind in ["residential","apartments","house","detached"]:
			capacity = maxi(1,roundi(sqm*floors/50.0))
		elif kind in ["warehouse","industrial","commercial","retail","office","garage"]:
			capacity = 0
		var record = {"id":tags.get("id",profile.id+"-"+str(id)),"block":block,"kind":kind,
			"area":sqm,"floors":floors,"floor_area":sqm*floors,"style":rng.randi_range(0,3),
			"tags":tags,"estimated_floors":not tags.has("building:levels"),"capacity":capacity}
		buildings.append(record)
		if block>=0:
			by_block[block].append(id)
	for i in blocks.size():
		var known = 0
		var unknown_area = 0.0
		for id in by_block[i]:
			var b = buildings[id]
			if b.capacity<0:
				unknown_area += b.floor_area
			else:
				known += b.capacity
		# Distribute only the unresolved share of the legacy estimate.
		var fallback = clampi(roundi(area(blocks[i])/200.0),30,100)
		var remaining = maxi(0,fallback-known)
		var weight = 0.0
		var allocated = 0
		for id in by_block[i]:
			var b = buildings[id]
			if b.capacity<0:
				weight += b.floor_area
				b.capacity = roundi(remaining*weight/maxf(unknown_area,0.001))-allocated
				allocated += b.capacity
		residents.append(fallback if by_block[i].is_empty() else known+allocated)
	var sidewalk = Geometry2D.offset_polygon(blocks[start_block],-6.47,Geometry2D.JOIN_MITER)
	var point = sidewalk[0][0] if not sidewalk.is_empty() else blocks[start_block][0]
	spawn = profile.get("spawn",Vector3(point.x,0,point.y))

# Existing street simulation has two guards and four ambient civilians per
# playable block. Keep this separate from uncapped building capacity.
func street_count(block):
	return clampi(residents[block],6,100)

func street_slots():
	var total = 0
	for i in blocks.size():
		var count = street_count(i)
		total += maxi(2,roundi(count*0.30))+maxi(4,ceili(count*0.22))
	return total

func housing(block):
	var count = residents[block]
	for id in by_block[block]:
		var b = buildings[id]
		if conversions.has(b.id):
			count -= b.capacity
	return count

func convert(id,use):
	if id<0 or id>=buildings.size() or buildings[id].block<0:
		return 0
	var building = buildings[id]
	var before = housing(building.block)
	if use.is_empty():
		conversions.erase(building.id)
	else:
		conversions[building.id] = use
	return before-housing(building.block)
