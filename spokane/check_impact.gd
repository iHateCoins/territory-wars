extends SceneTree

var failed := false
func verify(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func _initialize():
	run.call_deferred()

func run():
	var scene = load("res://spokane/downtown.tscn").instantiate()
	scene.war.save_path = ""
	root.add_child(scene)
	await physics_frame
	await physics_frame
	scene.set_physics_process(false)
	var life = scene.life
	var impact = scene.impact
	var src = life.cars[1]
	var dst = life.cars[3]
	var npc = life.walkers[2]
	var start = Vector3(406,0,385)
	src.body.position = start
	src.body.rotation = Vector3.ZERO
	dst.body.position = start+Vector3(0.45,0,-4.5)
	dst.body.rotation = Vector3.ZERO
	src.motion = Vector3.FORWARD*17
	await physics_frame
	life.integrate(src,0.03)
	verify(dst.motion.length()>5 and src.motion.length()>1 and dst.sliding,"Vehicle momentum transfer")
	verify(abs(dst.spin)>0.1,"Off-center spin")
	src.body.position = start
	dst.body.position = dst.home.origin
	npc.body.position = start+Vector3.FORWARD*1.9
	await physics_frame
	life.riding = dst
	impact.sweep(src,Vector3.FORWARD*13,0.016)
	verify(scene.war.respect==0,"Traffic death penalty excluded")
	life.riding = null
	verify(npc.down>0 and not npc.body.visible,"Vehicle triggers knockdown")
	if npc.down<=0:
		quit(1)
		return
	var torso = npc.torso
	var rig = torso.get_parent().get_children()
	verify(rig.filter(func(n):return n is RigidBody3D).size()==6 and rig.filter(func(n):return n is PinJoint3D).size()==5,"Six bodies and five joints")
	for j in 45:
		await physics_frame
	print("Torso ",torso.position,torso.global_position)
	verify(torso.global_position.distance_to(start)>2.5 and torso.global_position.y>0,"Ragdoll moves above pavement")
	impact.pause_motion(true)
	verify(torso.freeze,"Pause")
	impact.pause_motion(false)
	impact.update(3)
	verify(npc.body.visible and npc.down==0,"Civilian recovers")
	verify(npc.body.position.distance_to(torso.get_parent().position+torso.position.rotated(Vector3.UP,torso.get_parent().rotation.y))<2,"Recovery near landing")
	var neighbour = life.walkers[3]
	neighbour.body.position = npc.body.position
	impact.separate()
	verify(neighbour.body.position.distance_to(npc.body.position)>0.8,"Crowd separation")
	var player = scene.player
	player.position = npc.body.position+Vector3(0,0,1.5)
	await physics_frame
	var contact = player.move_and_collide(Vector3.FORWARD*1.4,true)
	verify(contact!=null and contact.get_collider()==npc.hit,"Player collides with pedestrians")
	var victim = scene.war.roster[0]
	scene.war.damage(victim,90,Vector3.RIGHT*2)
	verify(impact.dolls[0].root==torso.get_parent(),"Ragdoll reused")
	verify(impact.dolls.size()==1 and victim.role=="dead" and victim.title in scene.war.fallen,"Combat death and casualty")
	impact.update(9)
	verify(impact.dolls.is_empty() and not victim.body.visible,"Cleanup preserves death")
	impact.strike(null,Vector3.LEFT*8)
	verify(impact.stunned>0 and not scene.player.visible,"Player knocked down")
	impact.update(2)
	verify(scene.player.visible and scene.player.collision_mask==7,"Player recovered")
	verify(scene.radar.polygons.size()==28 and scene.radar.clip_contents,"Minimap")
	life.riding = src
	npc = life.walkers[8]
	npc.body.position = start+Vector3.FORWARD*1.9
	await physics_frame
	impact.sweep(src,Vector3.FORWARD*13,0.016)
	verify(scene.war.respect==-3 and life.pop.civilian_losses==1,"Player vehicle civilian death")
	quit(1 if failed else 0)
