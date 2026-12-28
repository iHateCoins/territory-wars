extends SceneTree
var failed = false

func check(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func _initialize():
	run.call_deferred()

func run():
	change_scene_to_file("res://spokane/drill.tscn")
	await scene_changed
	for key in [KEY_2,KEY_1,0]:
		var city = current_scene
		var ai = city.war.fronts
		check(city.war.save_path.is_empty() and not ai.planning,"Isolated session")
		if not city.defending:
			check(ai.battles.is_empty(),"Fresh start")
			city.player.position = Vector3(530,0,349)
		for frame in 180:
			await physics_frame
		var goal = city.target_block
		check(ai.battles.has(goal) and city.started,"Fight on #%d" % (goal+1))
		if ai.battles.has(goal):
			var f = ai.battles[goal]
			check((f.owner==city.war.org.team)==city.defending,"Correct side")
			check(city.report.text.contains("inbound"),"Live report")
		if key:
			var event = InputEventKey.new()
			event.keycode = key
			event.pressed = true
			root.push_input(event)
			await scene_changed
	quit(1 if failed else 0)
