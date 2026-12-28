extends RefCounted

# A sidewalk is a patrol preference. Tactical movement uses all walkable ground.
const STEP = 2
var grid := AStarGrid2D.new()
var city

func build(world):
	city = world
	grid.region = Rect2i(0,0,564,334)
	grid.cell_size = Vector2.ONE*STEP
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for footprint in city.CITY.buildings:
		for poly in Geometry2D.offset_polygon(city.polygon(footprint),1.15):
			var rect = Rect2(poly[0],Vector2.ZERO)
			for v in poly:
				rect = rect.expand(v)
			for y in range(maxi(0,floori(rect.position.y/STEP)),mini(334,ceili(rect.end.y/STEP)+1)):
				for x in range(maxi(0,floori(rect.position.x/STEP)),mini(564,ceili(rect.end.x/STEP)+1)):
					if Geometry2D.is_point_in_polygon(Vector2(x,y)*STEP,poly):
						grid.set_point_solid(Vector2i(x,y))

func cell(p):
	var c = Vector2i(roundi(p.x/STEP),roundi(p.z/STEP))
	for r in 9:
		for x in range(-r,r+1):
			for y in range(-r,r+1):
				var q = c+Vector2i(x,y)
				if grid.region.has_point(q) and not grid.is_point_solid(q):
					return q
	return c

func clear(a,b):
	if a.distance_squared_to(b)<0.001:
		return true
	var lift = Vector3.UP
	var ray = PhysicsRayQueryParameters3D.create(a+lift,b+lift,1)
	return city.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func path(a,b):
	if clear(a,b):
		return [b]
	var nodes = grid.get_point_path(cell(a),cell(b),true)
	var queue = []
	var p = a
	var j = 0
	while j<nodes.size():
		var end = mini(j+12,nodes.size()-1)
		while end>j and not clear(p,city.v(nodes[end])):
			end -= 1
		var next = city.v(nodes[end])
		if not clear(p,next):
			break
		queue.append(next)
		p = next
		j = end+1
	if clear(p,b):
		queue.append(b)
	return queue

func flank(start,goal,side):
	# Approach from different sides instead of funneling onto a single waypoint.
	var tangent = (goal-start).normalized().cross(Vector3.UP)
	var point = goal+tangent*side
	if not clear(goal,point):
		point = goal
	return path(start,point)
