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
	for position in [world.START,Vector3(351,0,326),Vector3(406,0,385)]:
		world.player.position = position
		world._physics_process(0.016)
		verify(world.buildings_mat.get_shader_parameter("focus")==position,"Cutaway follows player")
		verify(world.camera.position.is_equal_approx(position+Vector3(0,44,14.96)),"Camera offset")
	print(decor.crossings," crossings, ",decor.equipment," AC units, ",decor.lamps," lights")
	quit(1 if failed else 0)
