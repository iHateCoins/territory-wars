extends Node3D

const S = preload("hit_surfaces.gd")
const UP = Vector3.UP
const MAX_BITS = 240
const MAX_MARKS = 192
const MAX_PUFFS = 20
const TINT = [Color("d5c6b1"),Color("be6041"),Color("ffb637"),Color("b5effa"),Color("807e74"),Color("841322")]
var surfaces = S.new()
var rng = RandomNumberGenerator.new()
var bits = []
var marks = []
var puffs = []
var next_puff = 0
var fragments: MultiMesh
var sparks: MultiMesh
var scars: MultiMesh
var fade
var clock = 0.0
var active_until = 0.0
var blood_enabled = true

func batch(mesh,limit,glow=false):
	var material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.91
	if glow:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.emission_enabled = true
		material.emission = Color("ff7314")
		material.emission_energy_multiplier = 2.4
	var multi = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = limit
	multi.visible_instance_count = 0
	var node = MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return multi

# Ragged outer spall and recessed dark core share one non-transparent mesh.
func scar_mesh():
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	for i in 12:
		var a = Vector2.from_angle(i*TAU/12)
		var b = Vector2.from_angle((i+1)*TAU/12)
		var p = Vector3(a.x,a.y,0)
		var q = Vector3(b.x,b.y,0)
		var u = p*(0.68+0.076*((i*7)%5))
		var v = q*(0.68+0.076*(((i+1)%12*7)%5))
		st.set_color(Color("242127"))
		for vertex in [Vector3.ZERO,p*0.48,q*0.48]: st.add_vertex(vertex)
		st.set_color(Color.WHITE.darkened(0.13*(i%4)))
		for vertex in [p*0.48,q*0.48,v,v,u,p*0.48]: st.add_vertex(vertex)
	return st.commit()

func _ready():
	rng.seed = 82109
	var chip = PrismMesh.new()
	chip.size = Vector3.ONE
	fragments = batch(chip,MAX_BITS)
	sparks = batch(BoxMesh.new(),MAX_BITS,true)
	scars = batch(scar_mesh(),MAX_MARKS)
	var texture = GradientTexture2D.new()
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5,0.5)
	texture.fill_to = Vector2(1,0.5)
	texture.gradient = Gradient.new()
	texture.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	for i in MAX_PUFFS:
		var node = Sprite3D.new()
		node.texture = texture
		node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.hide()
		add_child(node)
		puffs.append({"node":node,"end":0.0})

func puff(p,velocity,kind):
	var item = puffs[next_puff]
	next_puff = (next_puff+1)%MAX_PUFFS
	item.life = 0.21 if kind==S.BLOOD else 0.43
	item.end = clock+item.life
	active_until = maxf(active_until,item.end+1.0)
	item.velocity = velocity
	item.node.position = p
	item.node.modulate = TINT[kind]
	item.node.modulate.a = 0.56
	item.node.pixel_size = 0.006
	item.node.show()

func mark(p,n,kind,size,id=-1,body=null):
	if marks.size()==MAX_MARKS: marks.pop_front()
	var side = Vector3.RIGHT if absf(n.y)>0.99 else UP.cross(n).normalized()
	var basis = Basis(side,n.cross(side),n).rotated(n,rng.randf()*TAU)
	var xf = Transform3D(basis.scaled_local(Vector3(size,size*rng.randf_range(0.69,1.0),1)),p+n*0.009)
	if body!=null: xf = body.global_transform.affine_inverse()*xf
	var tint = TINT[kind] if kind!=S.METAL else Color("a8a5a0")
	marks.append({"xf":xf,"body":body,"id":id,"tint":tint,"end":clock+35.0})

func burst(kind,p,n,dir):
	var reflected = dir.bounce(n)
	if kind in [S.CONCRETE,S.BRICK,S.ASPHALT,S.BLOOD]:
		puff(p,(dir if kind==S.BLOOD else n)*0.83+UP*0.38,kind)
	for i in [7,9,12,11,4,8][kind]:
		var noise = Vector3(rng.randf_range(-1,1),rng.randf_range(-1,1),rng.randf_range(-1,1))
		var velocity = n*1.95+noise*1.55+UP*0.68
		var size = rng.randf_range(0.054,0.128)
		var life = rng.randf_range(0.32,0.64)
		match kind:
			S.METAL:
				velocity = (reflected*0.82+n*0.48+noise*0.67)*rng.randf_range(4.0,8.5)
				size = 0.026
				life = rng.randf_range(0.11,0.29)
				# One downward spark can kick up grit on the road below.
				if i==0:
					velocity.y = -6.4
					life = 0.27
			S.GLASS:
				velocity = n*1.6+noise*1.49
			S.BLOOD:
				velocity = dir*rng.randf_range(1.5,3.3)+noise*1.26
				size *= 0.72
			S.ASPHALT:
				velocity *= 0.54
				life = 0.23
				size *= 0.65
		if bits.size()==MAX_BITS: bits.pop_front()
		bits.append({"p":p,"v":velocity,"kind":kind,"size":size,"end":clock+life,
			"tint":TINT[kind].darkened(rng.randf()*0.28),"angle":rng.randf()*TAU,"secondary":i==0})

func hit_world(hit,dir,focus):
	if hit.position.distance_squared_to(focus)>14400.0: return
	var n = hit.normal
	if n.is_zero_approx(): n = -dir
	if n.dot(dir)>0: n = -n
	var surface
	if hit.collider.has_meta("vehicle") or hit.collider.has_meta("freight"):
		surface = surfaces.vehicle(hit.collider,hit.position,n,dir)
	else:
		surface = surfaces.facade(hit.position,n)
	burst(surface.kind,surface.point,surface.normal,dir)
	if surface.get("mark",true):
		mark(surface.point,surface.normal,surface.kind,0.15,surface.id,surface.get("body"))

func hit_person(p,dir,focus):
	if not blood_enabled or p.distance_squared_to(focus)>14400.0: return
	burst(S.BLOOD,p,-dir,dir)
	for i in 4:
		var q = p+dir*rng.randf_range(0.39,1.72)+UP.cross(dir)*rng.randf_range(-0.36,0.36)
		q.y = surfaces.ground(q)
		mark(q,UP,S.BLOOD,rng.randf_range(0.058,0.147))

func advance(dt):
	clock += dt
	if bits.is_empty() and marks.is_empty() and scars.visible_instance_count==0 and clock>active_until: return
	for puff_data in puffs:
		if not puff_data.node.visible: continue
		var left = (puff_data.end-clock)/puff_data.life
		puff_data.node.visible = left>0
		if left>0:
			puff_data.node.position += puff_data.velocity*dt
			puff_data.node.pixel_size = 0.006+0.021*(1-left)
			puff_data.node.modulate.a = left*left*0.56
	var count = 0
	var hot = 0
	var ground_hits = []
	for i in range(bits.size()-1,-1,-1):
		var bit = bits[i]
		bit.p += bit.v*dt-UP*4.905*dt*dt
		bit.v.y -= 9.81*dt
		if bit.p.y<=0.13 and bit.kind!=S.ASPHALT:
			if bit.secondary and bit.kind!=S.BLOOD and surfaces.ground(bit.p)==S.Paving.ROAD:
				ground_hits.append(Vector3(bit.p.x,S.Paving.ROAD+0.01,bit.p.z))
			bits.remove_at(i)
			continue
		if bit.end<=clock or bit.p.y<0:
			bits.remove_at(i)
			continue
		var r = bit.size*minf(1,(bit.end-clock)*16)
		if bit.kind==S.METAL:
			var axis = bit.v.normalized()
			var tangent = (UP if absf(axis.y)<0.99 else Vector3.RIGHT).cross(axis).normalized()
			var frame = Basis(tangent*r,axis.cross(tangent)*r,axis*r*bit.v.length()*1.48)
			sparks.set_instance_transform(hot,Transform3D(frame,bit.p))
			sparks.set_instance_color(hot,bit.tint)
			hot += 1
		else:
			var thin = 0.14 if bit.kind==S.GLASS else 0.65
			var frame = Basis(UP,bit.angle+clock*8).rotated(Vector3.RIGHT,clock*13)
			fragments.set_instance_transform(count,Transform3D(frame.scaled_local(Vector3(r,r*thin,r*1.46)),bit.p))
			fragments.set_instance_color(count,bit.tint)
			count += 1
	fragments.visible_instance_count = count
	sparks.visible_instance_count = hot
	for p in ground_hits: burst(S.ASPHALT,p,UP,Vector3.DOWN)
	draw_marks()

func draw_marks():
	var count = 0
	for i in range(marks.size()-1,-1,-1):
		var m = marks[i]
		if clock>=m.end or (m.body!=null and not is_instance_valid(m.body)):
			marks.remove_at(i)
			continue
		if m.id>=0 and fade!=null and fade.get_pixel(m.id,0).r>0: continue
		var xf = m.xf
		if m.body!=null:
			if not m.body.is_visible_in_tree(): continue
			xf = m.body.global_transform*xf
		scars.set_instance_transform(count,xf)
		scars.set_instance_color(count,m.tint)
		count += 1
	scars.visible_instance_count = count
