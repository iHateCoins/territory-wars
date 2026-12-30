# Run after importing the project with godot --headless --script tests/g1_lighting.gd
# Repeat with --rendering-method gl_compatibility to check the fallback.
extends SceneTree

func _initialize():
	check.call_deferred()

func check():
	var city = preload("res://spokane/downtown.tscn").instantiate()
	city.war.save_path = ""
	city.war.fresh = true
	root.add_child(city)
	await process_frame
	var forward = RenderingServer.get_current_rendering_method() == "forward_plus"
	var env = city.camera.environment
	assert((root.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA) == forward)
	assert(env.ssao_enabled == forward and env.glow_enabled == forward)
	var toggle = InputEventKey.new()
	toggle.pressed = true
	toggle.keycode = KEY_F10
	city._input(toggle)
	assert(not env.ssao_enabled and not env.glow_enabled)
	city._input(toggle)
	assert(env.ssao_enabled == forward and env.glow_enabled == forward)
	var sun = city.get_node("AfternoonSun")
	assert(sun.shadow_enabled and sun.directional_shadow_max_distance > 100)
	assert(city.model.mesh.surface_get_material(0).shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL)
	var casters := 0
	for node in city.get_children():
		if node is MeshInstance3D and node.material_override == city.buildings_mat:
			var caster = node.get_node("StaticCaster")
			assert(caster.mesh == node.mesh)
			assert(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			assert(caster.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
			casters += 1
	assert(casters == 2)
	for paint in [Color.WHITE,Color.BLACK]:
		var mesh = city.life.car_mesh(paint)
		assert(mesh.surface_get_material(0).shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL)
		var arrays = mesh.surface_get_arrays(0)
		var vertices = arrays[Mesh.ARRAY_VERTEX]
		var normals = arrays[Mesh.ARRAY_NORMAL]
		assert(vertices.size() == normals.size())
		for i in range(0,vertices.size(),36):
			var center = Vector3.ZERO
			for j in 36:
				center += vertices[i+j]/36.0
			for j in range(i,i+36,3):
				var n = (vertices[j+2]-vertices[j]).cross(vertices[j+1]-vertices[j]).normalized()
				assert(n.dot(vertices[j]-center) > 0)
				assert(n.dot(normals[j]) > 0.999)
	print("G1 PASS ", RenderingServer.get_current_rendering_method())
	quit()
