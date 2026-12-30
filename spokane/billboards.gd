extends RefCounted

# Three commercial rows followed by five public notices. UV.x remains the building's occlusion index.
const FIRST = 15
const Y = Vector3.UP
const STEEL = Color("252a34")
var sites := []
const COMMERCIAL = 3
const NOTICES = 5
var counts := [0,0,0,0,0,0,0,0]

# Test the entire rectangle, including re-entrant edges of concave roofs.
func fits(poly,center,right,inward,half,depth,units):
	var a = center-right*half
	var b = center+right*half
	var corners = [a,b,b+inward*depth,a+inward*depth]
	for i in 4:
		if not Geometry2D.is_point_in_polygon(corners[i],poly): return false
		for j in poly.size():
			if Geometry2D.segment_intersects_segment(corners[i-1],corners[i],poly[j-1],poly[j])!=null:
				return false
	for unit in units:
		var delta = unit-center
		if absf(delta.dot(right))<half+2.45 and delta.dot(inward)<depth+2.45 and delta.dot(inward)>-2.45:
			return false
	return true

func place(w,id,poly,info,units):
	var rng = RandomNumberGenerator.new()
	rng.seed = (int(w.profile.seed)^91831)+id*617
	if rng.randf()>=clampf(w.profile.get("advertising",0.46),0,1): return
	var best = {}
	var score = 0.0
	for i in poly.size():
		var a = poly[i-1]
		var b = poly[i]
		var length = a.distance_to(b)
		if length<10.0: continue
		var right = a.direction_to(b)
		if right.x<0: right = -right
		# The gameplay camera looks north. Reject back faces and edge-on text.
		if right.x<0.73: continue
		var inward = right.orthogonal()
		var half = minf(6.6,(length-1.6)*0.5)
		var depth = 0.42*half
		if half*right.x<=score: continue
		for shift in [0.0,-0.42,0.42]:
			var center = (a+b)*0.5+inward*0.31+right*shift*(length-half*2.0)
			if not fits(poly,center,right,inward,half,depth,units): continue
			var crowded = false
			for other in sites:
				if center.distance_to(other.p)<30.0:
					crowded = true
					break
			if crowded: continue
			best = {"id":id,"p":center,"right":right,"half":half,"depth":depth}
			score = half*right.x
			break
	if best.is_empty(): return
	best.brand = [0,0,1,2][rng.randi_range(0,3)]
	# Reuse existing screens. Local rolls preserve G9.1 geometry and brand choices.
	if rng.randf()<clampf(w.profile.get("notice_share",0.30),0,1):
		best.brand = COMMERCIAL+rng.randi_range(0,NOTICES-1)
	counts[best.brand] += 1
	sites.append(best)
	var base = w.v(best.p,info.floors*3.1)
	var axis = w.v(best.right)
	var back = w.v(best.right.orthogonal())
	var low = base+Y*0.59
	var rise = (back*0.78+Y*0.626)*best.half*0.5
	var span = axis*best.half
	var front = (Y*0.78-back*0.626)*0.044
	w.facade.tag(w,id,w.facade.METAL)
	for s in [-1,1]:
		var foot = base+span*(s*0.72)
		var top = foot+rise+Y*0.55
		var side = axis*0.096
		var rear = foot+back*best.depth
		w.quad(foot-side,foot+side,low+foot-base+side,low+foot-base-side,STEEL)
		w.quad(rear-side,rear+side,top+side,top-side,STEEL)
		w.strip(foot+Y*0.025,rear+Y*0.025,0.31,STEEL)
	w.quad(low-span,low+span,low+span+rise,low-span+rise,STEEL)
	var edge = span.normalized()*0.14
	var lip = rise.normalized()*0.115
	var bottom = low+front+lip
	var upper = low+front+rise-lip
	w.facade.panel(w,id,FIRST+best.brand,bottom-span+edge,bottom+span-edge,upper+span-edge,upper-span+edge,Color.WHITE)
