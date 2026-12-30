extends RefCounted

const Plan = preload("planting.gd")
const Parts = preload("motorworks.gd")
const WRECK = 0
const RUIN = 1
const BARRIER = 2
const RUBBLE = 3
const RADIUS = [2.49,2.42,1.94,1.64]
const TILE = 160.0
var sites := []
var counts := [0,0,0,0]

# Use a private spatial index so no prop can change the G5.1 planting pass.
func plan(profile,fixtures,plants):
	sites.clear()
	counts = [0,0,0,0]
	var density = clampf(profile.get("remnants",0.5),0,1)
	if density==0: return
	var map = Plan.new()
	map.index_map(profile,fixtures)
	for plant in plants:
		map.reserve(plant.p,plant.r)
	# Keep even the edges of a cluster out of green space and block holes.
	for area in map.zones:
		map.polygon(area.poly,"exclude")
	for b in profile.data.get("blocks",[]):
		for hole in b.get("holes",[]): map.polygon(hole,"exclude")
	var rng = RandomNumberGenerator.new()
	rng.seed = int(profile.seed)^53049
	var spacing = 42.0/sqrt(density)
	for x in ceili(profile.size.x/spacing):
		for y in ceili(profile.size.y/spacing):
			var roll = rng.randf()
			var kind = WRECK if roll<0.27 else (RUIN if roll<0.46 else (BARRIER if roll<0.67 else RUBBLE))
			var r = RADIUS[kind]
			for attempt in 12:
				var p = (Vector2(x,y)+Vector2(rng.randf_range(0.16,0.84),rng.randf_range(0.16,0.84)))*spacing
				if map.zone_at(p)!="block" or not map.clear(p,r): continue
				var heading = 0.0
				var nearest = INF
				for region in map.grid.get(Vector2i((p/Plan.CELL).floor()),[]):
					if region.kind!="block" or not Geometry2D.is_point_in_polygon(p,region.poly): continue
					for j in region.poly.size():
						var a = region.poly[j-1]
						var b = region.poly[j]
						var d = Geometry2D.get_closest_point_to_segment(p,a,b).distance_to(p)
						if d<nearest:
							nearest = d
							heading = -a.direction_to(b).angle()
				if nearest<r or nearest==INF: continue
				var yaw = heading+rng.randf_range(-0.33,0.33)+PI*rng.randi_range(0,1)
				if kind==WRECK: yaw += PI/2
				sites.append({"kind":kind,"p":p,"yaw":yaw,"variant":rng.randi_range(0,1)})
				counts[kind] += 1
				break

# Bake dents, collapsed suspension and a crushed front into a copy of G6 geometry.
func wreck(variant):
	var mesh = Parts.new().build(variant,Color("a89b83") if variant else Color("457074"))
	var a = mesh.surface_get_arrays(0)
	var positions = a[Mesh.ARRAY_VERTEX]
	var colors = a[Mesh.ARRAY_COLOR]
	for i in positions.size():
		var v = positions[i]
		var crush = smoothstep(1.2,2.5,-v.z)
		var dent = sin(v.x*7.3+v.z*5.3+v.y*4.7)
		v.y = maxf(0.0,v.y*(0.89+0.068*v.x)-0.14+crush*(0.18*dent-0.1))
		v.z += crush*(0.5+0.21*v.x)
		v.x += crush*0.13
		positions[i] = v*0.86
		var finish = roundi(a[Mesh.ARRAY_TEX_UV][i].x)
		if finish==Parts.GLASS or finish>=Parts.HEAD:
			colors[i] = Color("202625")
		elif a[Mesh.ARRAY_TEX_UV][i].y<0.1:
			colors[i] = colors[i].darkened(0.31).lerp(Color("995334"),clampf(0.29+0.31*dent+crush,0,1))
	# Open the roof from above. Keep the pillars.
	var indices = PackedInt32Array()
	var source = a[Mesh.ARRAY_INDEX]
	for i in range(0,source.size(),3):
		var roof = true
		for j in 3:
			var idx = source[i+j]
			if positions[idx].y<(1.16 if variant else 0.8):
				roof = false
		if not roof:
			indices.append_array(source.slice(i,i+3))
	var parts = Parts.new()
	parts.radius = 0.0
	parts.st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for idx in indices:
		parts.st.set_color(colors[idx])
		parts.st.set_normal(a[Mesh.ARRAY_NORMAL][idx])
		parts.st.set_uv(Vector2.ZERO)
		parts.st.set_uv2(Vector2.ZERO)
		parts.st.add_vertex(positions[idx])
	var rust = Color("86462b")
	var soot = Color("211f1a")
	var h = 1.33 if variant else 0.95
	var z = -0.86 if variant else -0.54
	parts.block(Vector3(0,h-0.41,0.28),Vector3(1.22 if variant else 1.03,0.09,2.49 if variant else 1.08),soot)
	for j in (4 if variant else 2):
		var rot = Basis(Vector3.BACK,0.09-0.16*(j%2))
		parts.block(Vector3(0,h-0.02,z+0.12+j*0.71),Vector3(1.34 if variant else 1.12,0.045,0.078),rust,0,rot)
	if variant:
		parts.block(Vector3(0,1.37,1.04),Vector3(1.27,0.05,1.23),Color("977359"),0,Basis(Vector3.RIGHT,-0.11))
	var door = Basis(Vector3.UP,1.02)
	var pivot = Vector3(0.76,0.35,z)
	parts.block(pivot+door.z*0.48,Vector3(0.09,0.49,0.96),rust,0,door)
	for t in [0.05,0.93]:
		parts.block(pivot+door.z*t+Vector3.UP*0.42,Vector3(0.046,0.46,0.053),rust,0,door)
	parts.block(pivot+door.z*0.48+Vector3.UP*0.65,Vector3(0.045,0.046,0.94),rust,0,door)
	for j in 23:
		var dir = Basis(Vector3.UP,j*2.19+sin(j)*0.42)
		var p = dir.z*(1.51+0.68*absf(sin(j*5.21)))+Vector3.UP*0.046
		parts.block(p,Vector3(0.07+0.085*(j%4),0.085,0.08+0.045*(j%3)),rust if j%2 else soot,0,Basis(Vector3.UP,j))
	parts.st.index()
	return parts.st.commit()

func prototype(kind,variant):
	if kind==WRECK: return wreck(variant)
	var rng = RandomNumberGenerator.new()
	rng.seed = 531+kind*47+variant
	var parts = Parts.new()
	parts.radius = 0.0
	parts.st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone = Color("918578")
	var iron = Color("71402d")
	if kind==RUIN:
		# A stepped masonry corner with a broken lintel and exposed rebar.
		var brick = Color("985e47") if variant else Color("807769")
		for row in 8:
			for side in 2:
				var length = (6 if side==0 else 4)-floori(row*0.5)+rng.randi_range(0,1)
				for j in length:
					var p = Vector3(-1.26,0.117+row*0.234,-0.78)
					var size = Vector3(0.43,0.235,0.28)
					if side==0:
						p.x += 0.438*j+0.09*(row%2)
					else:
						p.z += 0.37+0.438*j
						size = Vector3(0.28,0.235,0.43)
					parts.block(p,size,brick.darkened(rng.randf()*0.35))
		for j in 3:
			parts.block(Vector3(-1.27+j*0.16,1.84,-0.78),Vector3(0.036,rng.randf_range(0.45,0.91),0.036),iron,0,Basis(Vector3.BACK,0.14*j))
		parts.block(Vector3(0.39,0.22,0.46),Vector3(2.36,0.29,0.35),stone,0,Basis(Vector3.UP,-0.37)*Basis(Vector3.BACK,0.078))
	if kind==BARRIER:
		for s in [-1,1]:
			parts.block(Vector3(s*1.1,0.13,0),Vector3(0.34,0.26,0.81),stone)
			parts.block(Vector3(s*1.1,0.53,0),Vector3(0.12,1.04,0.12),iron)
		var tilt = Basis(Vector3.BACK,0.085 if variant else -0.035)
		var center = Vector3(0,0.83,0)
		parts.block(center,Vector3(2.97,0.36,0.15),Color("373532"),0,tilt)
		for j in range(-3,4):
			parts.block(center+tilt*Vector3(j*0.39,0,0),Vector3(0.182,0.37,0.158),Color("d69837"),0,tilt*Basis(Vector3.BACK,-0.41))
	for i in (12 if kind==BARRIER else 33):
		var angle = rng.randf()*TAU
		var d = rng.randf_range(0.16,1.34)
		var extent = rng.randf_range(0.07,0.36)*(1.12-d*0.39)
		var p = Vector3(cos(angle)*d,extent*0.22,sin(angle)*d)
		var rot = Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-0.41,0.41))
		parts.block(p,Vector3(extent*1.36,extent*0.56,extent),stone.lerp(iron,rng.randf()).darkened(rng.randf()*0.37),0,rot)
	if kind==RUBBLE:
		for j in 4:
			parts.block(Vector3(0,0.16+j*0.061,j*0.13),Vector3(1.85-j*0.18,0.07,0.14),iron,0,Basis(Vector3.UP,rng.randf_range(-1,1)))
	parts.st.index()
	return parts.st.commit()

func build(w):
	plan(w.profile,w.decor.furniture.sites,w.vegetation.layout.sites)
	if sites.is_empty(): return
	var parent = Node3D.new()
	parent.name = "Remnants"
	w.add_child(parent)
	var material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.94
	var groups = {}
	var meshes = {}
	for site in sites:
		var key = Vector3i(floori(site.p.x/TILE),floori(site.p.y/TILE),site.kind*2+site.variant)
		if not groups.has(key): groups[key] = []
		groups[key].append(site)
	for key in groups:
		var items = groups[key]
		if not meshes.has(key.z):
			meshes[key.z] = prototype(items[0].kind,items[0].variant)
		var batch = MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = meshes[key.z]
		batch.instance_count = items.size()
		for i in items.size():
			var site = items[i]
			batch.set_instance_transform(i,Transform3D(Basis(Vector3.UP,site.yaw),w.v(site.p,w.decor.pavement.DECK+0.01)))
		var group = MultiMeshInstance3D.new()
		group.multimesh = batch
		group.material_override = material
		group.visibility_range_end = 195.0
		parent.add_child(group)
