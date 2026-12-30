extends SceneTree

const PATH = "user://vehicle_damage_test.json"
var failed = false

func verify(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func _initialize():
	run.call_deferred()

func run():
	var city = preload("res://spokane/downtown.tscn").instantiate()
	var war = city.war
	war.fresh = true
	war.save_path = ""
	root.add_child(city)
	city.set_physics_process(false)
	await physics_frame
	var life = city.life
	life.request = KEY_E
	life.tick(0.016,0,0)
	var car = life.riding
	var body = car.body
	var side = body.basis.x
	var origin = body.position+side*1.6
	var expected = RandomNumberGenerator.new()
	expected.seed = 531
	life.damage_rng.seed = expected.seed
	var initial = expected.state
	war.launch(origin,side,10,Color.WHITE,1)
	war.advance_shots(0.005)
	war.shots.clear()
	verify(life.damage_rng.state==initial,"Miss does not roll")
	for i in 100:
		var disable = expected.randf()<0.13
		war.launch(origin,-side,10,Color.WHITE,1)
		war.advance_shots(0.03)
		if life.damage_rng.state!=expected.state or car.disabled!=disable or not war.shots.is_empty():
			verify(false,"Exactly one independent roll on contact")
			break
		if disable:
			break
	verify(car.disabled and war.hp==100,"Enemy projectile disables occupied car and protects driver")
	var state = life.damage_rng.state
	life.vehicle_hit(body)
	verify(state==life.damage_rng.state,"Disabled car cannot reroll")
	car.motion = -body.basis.z*4
	life.drive(0.05,0,1,false)
	verify(life.speed>0 and life.speed<4,"Engine cuts out without instant stop")
	for i in 15:
		life.drive(0.02,0,1,true)
	life.drive(0.05,0,-1,false)
	verify(is_zero_approx(life.speed),"Braking works and reverse is disabled")
	war.save_path = PATH
	war.save_state()
	war.save_path = ""
	life.exit_car()
	verify(life.riding==null,"Driver can exit")
	life.request = KEY_E
	life.tick(0.016,0,0)
	verify(life.riding!=car,"Cannot restart disabled vehicle")
	var traffic = life.cars[0]
	for i in 100:
		life.vehicle_hit(traffic.body)
		if traffic.disabled:
			break
	for i in 180:
		life.traffic(0.02)
	verify(traffic.disabled and traffic.motion.is_zero_approx() and not traffic.sliding,"Traffic coasts and stays stopped")
	var rows = JSON.parse_string(JSON.stringify(war.snapshot().disabled_cars))
	car.disabled = false
	traffic.disabled = false
	life.restore_disabled(rows)
	verify(car.disabled and traffic.disabled,"Damage survives save serialization")
	var disabled = 0
	for trial in 20000:
		car.disabled = false
		for i in 5:
			life.vehicle_hit(body)
			if car.disabled:
				disabled += 1
				break
	print("Disabled within five impacts: ",disabled," / 20000")
	verify(absf(disabled/20000.0-(1.0-pow(0.87,5)))<0.015,"Five-hit probability")
	city.free()
	city = preload("res://spokane/downtown.tscn").instantiate()
	city.war.save_path = PATH
	root.add_child(city)
	city.set_physics_process(false)
	await physics_frame
	verify(city.war.restored and city.life.riding!=null and city.life.riding.disabled,"Occupied disabled car survives reload")
	city.free()
	DirAccess.remove_absolute(PATH)
	quit(1 if failed else 0)
