extends SceneTree

const PATH = "user://vehicle_damage_test.json"
var failed = false

func verify(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func _initialize():
	run.call_deferred()

func check_odds(war):
	war.penetration_rng.seed = 732
	verify(war.hit_seat(0)==-1,"Empty car")
	for count in range(1,5):
		var hits = [0,0,0,0]
		var misses = 0
		var trials = 100000
		for i in trials:
			var seat = war.hit_seat(count)
			if seat==-1:
				misses += 1
			else:
				hits[seat] += 1
		var expected = [0.70,0.64,0.44,0.35][count-1]
		print(count," occupants, misses ",misses," seats ",hits)
		verify(absf(float(misses)/trials-expected)<0.006,"Miss rate")
		for i in count:
			verify(absf(float(hits[i])/trials-(1.0-expected)/count)<0.006,"Equal seat odds")

func run():
	var city = preload("res://spokane/downtown.tscn").instantiate()
	var war = city.war
	war.fresh = true
	war.save_path = ""
	root.add_child(city)
	city.set_physics_process(false)
	await physics_frame
	var life = city.life
	check_odds(war)
	war.penetration_rng.seed = 912
	var cabin = RandomNumberGenerator.new()
	cabin.seed = 912
	var health = 100
	life.request = KEY_F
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
		if cabin.randi_range(0,99)>=70:
			cabin.randi_range(0,0)
			health -= 10
		war.launch(origin,-side,10,Color.WHITE,1)
		war.advance_shots(0.03)
		if life.damage_rng.state!=expected.state or car.disabled!=disable or not war.shots.is_empty():
			verify(false,"Exactly one independent roll on contact")
			break
		if disable:
			break
	verify(car.disabled and war.hp==health,"Independent engine and driver rolls")
	war.hp = 100
	war.org.player_rank = 4
	for n in war.roster:
		if war.squad.size()==3:
			break
		if war.can_enlist(n):
			war.enlist(n)
	war.follow(0.016)
	verify(war.squad.size()==3,"Four occupants including driver")
	var touched = {}
	for i in 50:
		var before = [war.hp]+war.squad.map(func(n):return n.hp)
		war.launch(origin,-side,1,Color.WHITE,1)
		war.advance_shots(0.03)
		var after = [war.hp]+war.squad.map(func(n):return n.hp)
		var loss = 0
		for j in before.size():
			if before[j]!=after[j]:
				touched[j] = true
				loss += before[j]-after[j]
		if loss>1:
			verify(false,"Only one victim per projectile")
	verify(touched.size()==4,"Disabled car remains vulnerable in every seat")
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
	life.request = KEY_F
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
	war = city.war
	war.follow(0.016)
	verify(war.squad.size()==3,"Three passengers restored")
	var round_data = {"team":war.org.team,"damage":1,"dir":Vector3.RIGHT}
	var state_before = war.penetration_rng.state
	war.hit_vehicle(city.life.riding.body,round_data)
	verify(state_before!=war.penetration_rng.state,"Friendly rounds roll for penetration")
	round_data.damage = 100
	war.penetration_rng.seed = 42
	for i in 100:
		var before_roll = war.penetration_rng.state
		if war.hit_seat(4)>0:
			war.penetration_rng.state = before_roll
			break
	war.hit_vehicle(city.life.riding.body,round_data)
	verify(war.squad.size()==2 and war.hp>0,"Fatal friendly passenger hit frees one seat")
	city.free()
	DirAccess.remove_absolute(PATH)
	quit(1 if failed else 0)
