extends SceneTree

var failed = false

func check(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func _initialize():
	run.call_deferred()

func run():
	var c = load("res://spokane/downtown.tscn").instantiate()
	c.war.save_path = ""
	root.add_child(c)
	c.set_physics_process(false)
	await physics_frame
	var s = c.ranks
	check(s.visible and s.mouse_filter==Control.MOUSE_FILTER_IGNORE,"Visible without intercepting input")
	var image = s.make_atlas()
	var grey = image.get_pixel(32,34)
	var soldier = image.get_pixel(96,34)
	var gold = image.get_pixel(160,34)
	check(grey.b>grey.r and soldier.b>soldier.r and gold.r>gold.b,"Grey and gold centers")
	check(image.get_pixel(96,15)==gold and image.get_pixel(32,15)==grey,"Only Soldier has gold rim on grey")
	check(s.FINISH==[0,1,2,2,2] and s.LAYOUT.map(func(row):return row.size())==[1,1,1,2,3],"All five rank patterns")
	var boss = s.LAYOUT[4]
	check(boss[0].x<0 and boss[1].x>0 and boss[0].y==boss[1].y and boss[2].x==0 and boss[2].y<0,"Boss triangle")
	for zoom in [32,44,90]:
		c.zoom = zoom
		c.camera.position = c.START+Vector3(0,zoom,zoom*0.34)
		c.camera.look_at(c.START)
		var marker = s.marker_rect(c.START,4,true)
		var health = c.camera.unproject_position(c.START+Vector3.UP*2).y-16
		check(marker.has_area() and marker.end.y<health and s.diameter()>=13 and s.diameter()<=18,"Health bar clearance at zoom %d" % zoom)
	var pos = Vector3(351,0,326)
	c.camera.position = pos+Vector3(0,44,14.96)
	c.camera.look_at(pos)
	check(not s.marker_rect(pos,0).has_area(),"Solid roof conceals rank")
	c.occlusion.update(pos,c.camera.position,0.3)
	check(s.marker_rect(pos,0).has_area(),"Faded roof reveals rank")
	var event = InputEventKey.new()
	event.keycode = KEY_F2
	event.pressed = true
	c._input(event)
	check(not s.visible,"F2 off")
	c._input(event)
	check(s.visible,"F2 on")
	c.free()
	quit(1 if failed else 0)
