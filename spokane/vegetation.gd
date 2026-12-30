extends RefCounted

const Plan = preload("planting.gd")
const Y = Vector3.UP
const BARK = Color("69513d")
const LEAF = Color("75994c")
const NEEDLE = Color("416b50")
const STRAW = Color("b59c53")
const TILE = 144.0
var layout = Plan.new()
var material = ShaderMaterial.new()
var rng = RandomNumberGenerator.new()
var st: SurfaceTool
var linear: bool

func triangle(a,b,c,col):
	var n = (b-a).cross(c-a).normalized()
	if n.y<0: n = -n
	st.set_normal(n)
	st.set_color(col.srgb_to_linear() if linear else col)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

func radial(angle):
	return Vector3(cos(angle),0,sin(angle))

func branch(base,tip,r):
	var up = base.direction_to(tip)
	var u = up.cross(Vector3.RIGHT).normalized()
	var v = up.cross(u)
	for i in 6:
		var a = r*(u*cos(i*TAU/6)+v*sin(i*TAU/6))
		var b = r*(u*cos((i+1)*TAU/6)+v*sin((i+1)*TAU/6))
		var col = BARK.darkened(i%3*0.09)
		triangle(base+a,base+b,tip+b*0.42,col)
		triangle(base+a,tip+b*0.42,tip+a*0.42,col)

# Irregular overlapping sprays break the outline even at steep camera angles.
func spray(center,r,h,tint):
	var ring = []
	var inner = []
	for j in 8:
		var axis = radial(j*TAU/8)
		ring.append(center+axis*r*rng.randf_range(0.69,1.0)+Y*h*rng.randf_range(-0.28,0.18))
		inner.append(center+axis*r*0.52+Y*h*rng.randf_range(0.41,0.88))
	for j in 8:
		var col = tint.darkened(rng.randf()*0.24)
		triangle(center-Y*h*0.78,ring[j],ring[j-1],col.darkened(0.39))
		triangle(ring[j-1],ring[j],inner[j],col.darkened(0.16))
		triangle(inner[j],inner[j-1],ring[j-1],col)
		triangle(inner[j],inner[j-1],center+Y*h,col.lightened(0.07))

func broadleaf():
	branch(Vector3.ZERO,Y*3.83,0.182)
	for j in 9:
		var axis = radial(j*2.4)
		var top = axis*rng.randf_range(0.81,1.11)+Y*(3.15+j*0.147)
		branch(Y*(1.36+j*0.14),top,0.092)
		spray(top,1.015,1.16,LEAF.darkened(0.18-j*0.019))
		spray(top+axis*0.44+Y*0.53,0.61,0.68,LEAF)
	spray(Y*4.79,1.04,0.94,LEAF.lightened(0.07))

func evergreen():
	branch(Vector3.ZERO,Y*6.3,0.176)
	for j in 7:
		var rise = Y*(1.52+j*0.67)
		var span = 1.69-j*0.174
		var col = NEEDLE.lightened(0.018*j)
		for k in 10:
			var angle = k*TAU/10+j*0.84
			var tip = rise+radial(angle)*span*rng.randf_range(0.77,1.0)-Y*rng.randf_range(0.08,0.41)
			var left = rise+radial(angle-0.45)*span*0.55
			var right = rise+radial(angle+0.45)*span*0.55
			var top = rise+Y*1.08
			triangle(left,tip,top,col.darkened(rng.randf()*0.26))
			triangle(right,tip,top,col.lightened(rng.randf()*0.07))
			triangle(left,tip,right,col.darkened(0.38))
			var wing = rise+radial(angle+0.27)*span*0.88-Y*0.17
			triangle(wing,tip,top-Y*0.19,col.darkened(0.16))
			triangle(right,wing,top-Y*0.19,col.lightened(0.045))

func grass():
	for j in 21:
		var axis = radial(rng.randf()*TAU)
		var p = axis*rng.randf_range(0.03,0.28)
		var edge = axis.cross(Y)*rng.randf_range(0.024,0.061)
		var tip = p+axis*rng.randf_range(0.05,0.21)+Y*rng.randf_range(0.17,0.52)
		triangle(p-edge,p+edge,tip,STRAW.lerp(LEAF,rng.randf()).darkened(rng.randf()*0.21))

func prototype(kind,variation):
	rng.seed = 763+kind*103+variation*47
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		Plan.TREE: broadleaf()
		Plan.PINE: evergreen()
		Plan.SHRUB:
			for j in 5:
				spray(radial(j*2.4)*0.39+Y*rng.randf_range(0.29,0.52),0.56,0.59,LEAF.darkened(0.15))
		Plan.TUFT: grass()
	st.index()
	return st.commit()

func build(w):
	linear = w.linear_palette
	layout.plan(w.profile,w.decor.furniture.sites)
	if layout.sites.is_empty() and layout.zones.is_empty(): return
	material.shader = preload("foliage.gdshader")
	focus(w.START,w.START+Vector3(0,1,0.34))
	var parent = Node3D.new()
	parent.name = "Vegetation"
	w.add_child(parent)
	var meshes = {}
	var batches = {}
	for i in layout.sites.size():
		var site = layout.sites[i]
		var variant = i%2 if site.kind<=Plan.PINE else 0
		var key = Vector3i(floori(site.p.x/TILE),floori(site.p.y/TILE),site.kind*2+variant)
		if not batches.has(key): batches[key] = []
		batches[key].append(site)
	for key in batches:
		var items = batches[key]
		if not meshes.has(key.z):
			meshes[key.z] = prototype(items[0].kind,key.z%2)
		var batch = MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = meshes[key.z]
		batch.instance_count = items.size()
		for i in items.size():
			var site = items[i]
			var basis = Basis(Y,site.yaw).scaled(Vector3.ONE*site.scale)
			batch.set_instance_transform(i,Transform3D(basis,w.v(site.p,w.decor.pavement.DECK+0.011)))
			var tone = Color(1.0,0.75,0.47) if site.dry else Color(0.86,1.0,0.92)
			var c = tone*layout.tint*site.tone
			c.a = 1.0
			batch.set_instance_color(i,c)
		var group = MultiMeshInstance3D.new()
		group.multimesh = batch
		group.material_override = material
		if items[0].kind==Plan.TUFT:
			group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(group)
	if not layout.zones.is_empty() or not layout.sites.is_empty():
		var paving = w.get_node("Streets").material_override
		paving.set_shader_parameter("greens",layout.ground_mask())
		paving.set_shader_parameter("map_size",w.geo.size)
		paving.set_shader_parameter("grass_tint",Color("577343").lerp(Color("968445"),layout.dryness)*layout.tint)

func focus(point,eye):
	if material.shader!=null:
		material.set_shader_parameter("focus_point",point)
		material.set_shader_parameter("eye_point",eye)
