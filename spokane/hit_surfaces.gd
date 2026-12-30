extends RefCounted

enum { CONCRETE, BRICK, METAL, GLASS, ASPHALT, BLOOD }
const CELL = 12.0
const Motor = preload("motorworks.gd")
const Paving = preload("pavement.gd")
var edges = {}
var lots = []
var chassis = {}

# The physics shell is continuous. Record the actual bays emitted by the
# facade generator so the effects do not depend on physics face ordering.
func register(id,a,b,style,shop,pitch):
	var edge = {"id":id,"a":a,"b":b,"axis":a.direction_to(b),"pitch":pitch,
		"surface":BRICK if style in [0,3] else CONCRETE,"shop":shop,"panels":[]}
	var start = Vector2(a.x,a.z)
	var end = Vector2(b.x,b.z)
	var steps = maxi(1,ceili(start.distance_to(end)/(CELL*0.5)))
	for i in steps+1:
		var key = Vector2i((start.lerp(end,float(i)/steps)/CELL).floor())
		if not edges.has(key): edges[key] = []
		if edges[key].is_empty() or edges[key].back().id!=id or edges[key].back().a!=a:
			edges[key].append(edge)
	return edge

func facade(point,normal):
	var key = Vector2i((Vector2(point.x,point.z)/CELL).floor())
	var flat = Vector3(point.x,0,point.z)
	var best = 0.035
	var found = null
	for x in range(key.x-1,key.x+2):
		for y in range(key.y-1,key.y+2):
			for edge in edges.get(Vector2i(x,y),[]):
				var distance = flat.distance_to(Geometry3D.get_closest_point_to_segment(flat,edge.a,edge.b))
				if distance<best:
					best = distance
					found = edge
	if found==null:
		return {"kind":CONCRETE,"point":point,"normal":normal,"id":-1}
	var at = (flat-found.a).dot(found.axis)
	var kind = found.surface
	var depth = 0.0
	for pane in found.panels:
		if absf(at-pane.x)<=absf(pane.y) and point.y>=pane.z and point.y<=pane.w:
			kind = METAL if pane.y<0 else GLASS
			depth = 0.062
			break
	if found.shop and absf(at-roundf(at/found.pitch)*found.pitch)<0.12 and at>0.13 and at<found.a.distance_to(found.b)-0.13:
		kind = CONCRETE
		depth = 0.19
	return {"kind":kind,"point":point+normal*depth,"normal":normal,"id":found.id}

func ground(p):
	var q = Vector2(p.x,p.z)
	for lot in lots:
		if lot.bounds.has_point(q) and Geometry2D.is_point_in_polygon(q,lot.poly):
			return Paving.DECK+0.008
	return Paving.ROAD

# Refine only the visible contact on the static car mesh. Physics still
# resolves the original vehicle box. Skip rotating wheels below shot height.
func vehicle(body,point,normal,dir):
	var view = body.get_child(0)
	if not chassis.has(view.kind):
		var arrays = view.mesh.surface_get_arrays(0)
		var vertices = arrays[Mesh.ARRAY_VERTEX]
		var indices = arrays[Mesh.ARRAY_INDEX]
		var uv = arrays[Mesh.ARRAY_TEX_UV]
		var faces = []
		for i in range(0,indices.size(),3):
			var a = vertices[indices[i]]
			var b = vertices[indices[i+1]]
			var c = vertices[indices[i+2]]
			if maxf(a.y,maxf(b.y,c.y))<0.9: continue
			faces.append([a,b,c,roundi(uv[indices[i]].x)==Motor.GLASS])
		chassis[view.kind] = faces
	var local = body.to_local(point)
	var ray = body.global_basis.inverse()*dir
	var start = local-ray*0.25
	var best = 1.5
	var result = {"kind":METAL,"point":point,"normal":normal,"id":-1,"mark":false}
	for face in chassis[view.kind]:
		var hit = Geometry3D.ray_intersects_triangle(start,ray,face[0],face[1],face[2])
		if hit==null or start.distance_to(hit)>=best: continue
		best = start.distance_to(hit)
		var n = body.global_basis*((face[1]-face[0]).cross(face[2]-face[0])).normalized()
		result = {"kind":GLASS if face[3] else METAL,"point":body.to_global(hit),
			"normal":-n if n.dot(dir)>0 else n,"id":-1,"body":body}
	return result
