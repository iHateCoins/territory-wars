extends SceneTree

var failed := false

func verify(ok,label):
	print(label,"   ",ok)
	if not ok:
		failed = true

func _initialize():
	run.call_deferred()

func run():
	var world = load("res://spokane/downtown.tscn").instantiate()
	world.war.save_path = ""
	root.add_child(world)
	await physics_frame
	await physics_frame
	var decor = world.decor
	verify(decor.junctions.size()==63,"Street connectivity")
	verify(decor.crossings>180 and decor.lamps>300 and decor.equipment>250,"Street and roof details")
	verify(world.get_node("AfternoonSun").shadow_enabled,"Shadow light")
	verify(world.model.scale==Vector3.ONE and world.zoom==44 and world.camera.fov==49,"Original scale and field of view")
	verify(world.buildings_mat.get_shader_parameter("architecture")==true,"Building material enabled")
	world.set_physics_process(false)
	var oc = world.occlusion
	verify(oc.footprints.size()==world.CITY.buildings.size(),"Every footprint has a visibility channel")
	var batches = 0
	for child in world.get_children():
		if child is MeshInstance3D and child.material_override==world.buildings_mat:
			var uv = child.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
			var ids = {}
			var valid = true
			for i in range(0,uv.size(),3):
				var id = int(uv[i].x)
				valid = valid and id>=0 and id<oc.footprints.size() and uv[i].y==batches and uv[i]==uv[i+1] and uv[i]==uv[i+2]
				ids[id] = true
			verify(valid and ids.size()==oc.footprints.size(),"Consistent building IDs in batch %d" % batches)
			batches += 1
	verify(batches==2,"Two shared architecture batches")
	var behind = Vector3(351,0,326)
	var front = Vector3(351,0,375)
	world.player.position = behind
	world._physics_process(0.016)
	verify(world.camera.position.is_equal_approx(behind+Vector3(0,44,14.96)),"Camera offset")
	verify(oc.fading.size()==1 and oc.fading.get(33,0)>0 and oc.fading[33]<1,"Partial fade at entry")
	verify(world.buildings_mat.next_pass==oc.ghost and oc.ghost.get_shader_parameter("fade_map")==oc.mask,"Transparent pass uses shared mask")
	for height in [32,44,90]:
		var offset = Vector3(0,height,height*0.34)
		oc.update(behind,behind+offset,0.3)
		verify(oc.fading.size()==1 and oc.pixels.get_pixel(33,0).r==1,"One building obstructs at zoom %d" % height)
		verify(not world.war.clear_line(behind,front),"Faded walls still block shots")
		verify(world.war.clear_line(behind,behind+Vector3.LEFT*3),"Clear shot along near sidewalk")
		oc.update(front,front+offset,0.04)
		verify(oc.fading[33]>0 and oc.fading[33]<1,"Gradual restoration")
		oc.update(front,front+offset,0.3)
		verify(oc.fading.is_empty() and world.buildings_mat.next_pass==null,"No fade in front of wall at zoom %d" % height)
		var clear = Vector3(351,0,321)
		oc.update(clear,clear+offset,0.3)
		verify(oc.fading.is_empty(),"Camera sees over roof")
	print(decor.crossings," crossings, ",decor.equipment," AC units, ",decor.lamps," lights")
	quit(1 if failed else 0)
