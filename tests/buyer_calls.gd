extends SceneTree

var failed = false

func _initialize():
	run.call_deferred()

func check(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func run():
	root.size = Vector2i(1280,720)
	var c = preload("res://spokane/downtown.tscn").instantiate()
	var w = c.war
	w.ground = true
	w.fresh = true
	w.save_path = ""
	root.add_child(c)
	c.set_physics_process(false)
	await physics_frame
	var s = w.start
	var home = s.homes[0]
	var buyers = c.life.pop.civilians[home].filter(func(n):return s.eligible_buyer(n,0))
	print("Home block eligible buyers   ",buyers.size())
	var recruit = w.org.members(0).filter(func(n):return n.rank==0 and not s.guards.has(n.title))[0]
	var bag = s.funds(recruit)
	bag.goods = 3
	s.wallet.goods = 3
	s.interact()
	var buyer = s.calls[s.PLAYER].person
	check(s.showing_buyer and s.reserved[buyer.title]==s.PLAYER,"Player gets one visible call")
	recruit.body.position = buyer.body.position
	var rival = s.customer(recruit.title,0,[home],recruit.body.position)
	check(rival!=null and rival.title!=buyer.title,"Closer seller gets a different buyer")
	check(not s.sell(buyer,bag,recruit.title) and bag.goods==3 and bag.cash==0,"Cannot steal another seller's sale")
	c.player.position = rival.body.position
	s.interact()
	check(s.calls[s.PLAYER].person.title==buyer.title,"Passing another buyer keeps the original marker")
	c.player.position = buyer.body.position
	s.interact()
	check(s.buyer_ready and s.local_action and buyer.wait>0,"Caller pauses and shows interaction")
	c.camera.position = c.player.position+Vector3(0,40,12)
	c.camera.look_at(c.player.position)
	await process_frame
	check(w.size.x>80 and w.size.y>140,"Buyer cue has a usable viewport")
	w.queue_redraw()
	await process_frame
	c.camera.position.x += 200
	w.queue_redraw()
	await process_frame
	var e = InputEventKey.new()
	e.keycode = KEY_E
	e.pressed = true
	c._input(e)
	s.next_orders = 1000
	s.tick(0.01)
	check(s.wallet.goods==2 and s.wallet.cash==1000 and not s.reserved.has(buyer.title) and not s.interested(buyer),"E sells exactly once and starts cooldown")
	s.interact()
	var pending_buyer = s.calls[s.PLAYER].name_key
	e.keycode = KEY_Q
	c._input(e)
	s.tick(0.01)
	check(not s.reserved.has(pending_buyer) and not s.showing_buyer,"Returning cash releases the call")
	s.elapsed += s.CALL_IDLE+0.1
	s.customer(recruit.title,0,[home],recruit.body.position)
	check(not s.reserved.has(rival.title),"Stalled seller loses exclusivity")
	var next = s.customer("other",0,[home],rival.body.position)
	check(next.title==rival.title,"Another seller can answer the expired call")
	next.down = 1
	s.customer("other",0,[home],next.body.position)
	check(not s.reserved.has(next.title),"Downed caller releases reservation")
	s.elapsed += 45
	check(s.interested(buyer) and s.ledger.discrepancy(s)==0,"Repeat demand and cash conservation")
	c.free()
	quit(1 if failed else 0)
