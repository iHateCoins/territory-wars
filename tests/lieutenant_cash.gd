extends SceneTree

var failed = false
var city
var s
var home

func _initialize():
	run.call_deferred()

func check(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func key(code):
	var event = InputEventKey.new()
	event.keycode = code
	event.pressed = true
	city._input(event)
	s.tick(0.01)

func bring(soldier,gross):
	var bag = s.funds(soldier)
	bag.batches[1] = gross
	bag.origin = home
	bag.drops = 10
	s.ledger.seed += roundi(gross*0.88)
	soldier.body.position = city.player.position
	s.staff()
	s.work()
	check(s.incoming.has(soldier.title),"Loaded Soldier brings receipts to Lieutenant")
	key(KEY_E)

func run():
	city = preload("res://spokane/downtown.tscn").instantiate()
	var w = city.war
	w.fresh = true
	w.ground = true
	w.save_path = ""
	root.add_child(city)
	city.set_physics_process(false)
	await physics_frame
	s = w.start
	s.next_orders = 100
	home = s.homes[0]
	w.org.player_rank = 2
	var crew = w.org.members(0)
	var soldiers = crew.filter(func(n):return n.rank==1)
	crew[2].role = "crew"
	var captain = crew[1]
	city.player.position = s.door(home)
	w.respect = -5
	check(s.lieutenant_limit()==780,"Low reputation allows one sale")
	w.respect = 250
	check(s.lieutenant_limit()==100000 and s.lieutenant_room()==128200,"Cash ceiling stays at $1000")
	w.respect = 100
	check(s.lieutenant_limit()==50000,"100 reputation allows $500")
	bring(soldiers[0],20000)
	bring(soldiers[1],20000)
	check(s.Payroll.carried(s.wallet)==31200 and s.wallet.earned==0,"Two Soldiers pay into one load without early wages")
	key(KEY_Q)
	check(not s.player_available(0,2,home) and s.wallet.turn_in,"Early delivery pauses collection")
	key(KEY_Q)
	check(s.player_available(0,2,home),"Resume collection")
	bring(soldiers[0],30000)
	var b = s.funds(soldiers[0])
	check(s.Payroll.carried(s.wallet)==49998 and s.lieutenant_room()==0,"Partial handoff respects physical cash cap")
	check(b.batches[1]==5900 and b.earned==4410 and s.ledger.discrepancy(s)==0,"Soldier keeps remainder and earns only the delivered cut")
	captain.body.position = city.player.position
	key(KEY_E)
	check(s.wallet.batches[2]==0 and s.wallet.earned==5128 and s.funds(captain).batches[3]==64100,"Full load delivered once to Captain")
	s.route_cash(0,s.funds(captain),city.player.position,home,captain)
	s.work()
	key(KEY_E)
	check(b.batches[1]==0 and b.earned==5000 and s.wallet.batches[2]==5900,"Remaining funds can be collected once")
	key(KEY_Q)
	key(KEY_E)
	check(s.wallet.batches[2]==0 and not s.wallet.has("turn_in") and s.wallet.earned==5600 and w.respect==135,"Early delivery resets and total pay and reputation match")
	s.route_cash(0,s.funds(captain),city.player.position,home,captain)
	check(s.ledger.discrepancy(s)==0,"Ledger balances after both deliveries")
	city.free()
	quit(1 if failed else 0)
