extends RefCounted

# Each footprint has one visibility value shared by the two city meshes.
# Use the real building heights, including for concave and overlapping lots.
var footprints := []
var bounds := []
var heights := []
var pixels: Image
var mask: ImageTexture
var solid: ShaderMaterial
var ghost := ShaderMaterial.new()
var fading := {}
const FADE_OUT = 0.13
const FADE_IN = 0.22

func register(poly,height):
	var rect = Rect2(poly[0],Vector2.ZERO)
	for point in poly:
		rect = rect.expand(point)
	bounds.append(rect)
	footprints.append(poly)
	heights.append(height)

func setup(material):
	solid = material
	pixels = Image.create(footprints.size(),1,false,Image.FORMAT_R8)
	pixels.fill(Color.BLACK)
	mask = ImageTexture.create_from_image(pixels)
	ghost.shader = preload("faded.gdshader")
	for param in ["windows","envelope","brands","notices"]:
		ghost.set_shader_parameter(param,solid.get_shader_parameter(param))
	for mat in [solid,ghost]:
		mat.set_shader_parameter("fade_map",mask)

func obstructs(i,target,eye):
	# Clip the sight segment to this building's vertical extent. Nothing
	# beyond its roof in the camera direction can occlude the subject.
	if eye.y<=target.y or heights[i]<=target.y:
		return false
	var top = target.lerp(eye,minf(1.0,(heights[i]-target.y)/(eye.y-target.y)))
	var start = Vector2(target.x,target.z)
	var end = Vector2(top.x,top.z)
	var poly = footprints[i]
	if Geometry2D.is_point_in_polygon(start,poly) or Geometry2D.is_point_in_polygon(end,poly):
		return true
	for j in poly.size():
		if Geometry2D.segment_intersects_segment(start,end,poly[j-1],poly[j])!=null:
			return true
	return false

func update(target,eye,delta):
	var base = target+Vector3.UP*0.15
	var shoulder = (eye-base).cross(Vector3.UP).normalized()*0.36
	var area = Rect2(Vector2(target.x,target.z),Vector2.ZERO).expand(Vector2(eye.x,eye.z)).grow(0.4)
	var changed = false
	for i in bounds.size():
		var blocked = bounds[i].intersects(area) and (obstructs(i,base,eye) or obstructs(i,base+shoulder,eye) or obstructs(i,base-shoulder,eye))
		if not blocked and not fading.has(i):
			continue
		var previous = fading.get(i,0.0)
		var amount = move_toward(previous,1.0 if blocked else 0.0,delta/(FADE_OUT if blocked else FADE_IN))
		if previous==amount:
			continue
		if amount==0:
			fading.erase(i)
		else:
			fading[i] = amount
		pixels.set_pixel(i,0,Color(amount,0,0))
		changed = true
	if changed:
		mask.update(pixels)
		solid.next_pass = null if fading.is_empty() else ghost
