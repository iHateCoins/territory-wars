extends Node

const Gear = preload("inventory.gd")
const Pay = preload("payroll.gd")
const GOLD = Color("ffcf74")
const MINT = Color("61e4c0")
const DIM = Color("adc0d3")
var w
var s
var city
var shops = {}
var caches = []
var trunks = {}
var pins = {}
var menu = false
var freight = preload("freight.gd").new()

func setup(controller):
	w = controller
	city = w.city
	s = w.start
	w.add_child(self)
	add_child(freight)
	freight.setup(self)

func pin(point,title,color):
	var tag = Label3D.new()
	tag.text = title
	tag.modulate = color
	tag.font_size = 30
	tag.outline_size = 9
	tag.pixel_size = 0.032
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.position = point
	tag.visibility_range_end = 115
	city.add_child(tag)
	return tag

func open(i,initial=false):
	if shops.has(i):
		return
	var k = Gear.empty()
	if initial:
		for j in 4:
			k[Gear.ITEMS[j]] = Gear.STOCK[j]
	shops[i] = {"team":city.gang(i),"kit":k,"due":{},"cut":0,"supplier":0}
	label_site(i)
	w.dirty = true

func label_site(i):
	pins[i] = pin(s.door(i)+Vector3.UP*1.8,"TAB   /   QUARTERMASTER",GOLD)

func ready_site(i,g):
	return shops.has(i) and shops[i].team==g and city.gang(i)==g and not w.fronts.battles.has(i)

func nearest(g,p):
	var best = -1
	var distance = INF
	for i in shops:
		if ready_site(i,g):
			var d = p.distance_squared_to(s.door(i))
			if d<distance:
				best = i
				distance = d
	return best

func at_site(i,g,p):
	return ready_site(i,g) and s.close_to(p,s.door(i))

func purchase(i,index,qty,n=null):
	var g = w.org.team if n==null else n.team
	var p = city.player.position if n==null else n.body.position
	if index not in range(4) or qty<=0 or not at_site(i,g,p):
		return "Visit a friendly counter"
	if n==null and w.life.riding!=null:
		return "Exit vehicle first"
	var b = s.wallet if n==null else s.funds(n)
	var key = Gear.ITEMS[index]
	var store = shops[i]
	var price = Gear.PRICE[index]*qty
	if index!=1 and (qty!=1 or b.kit[key]>0):
		return "Already equipped"
	if store.kit[key]<qty:
		return "Insufficient stock"
	if b.wealth<price:
		return "Not enough personal cash"
	b.wealth -= price
	Gear.transfer(store.kit,b.kit,key,qty)
	store.cut += int(price/10)
	store.supplier += price-int(price/10)
	if b.kit.loaded==0:
		Gear.reload_weapon(b,s.elapsed)
	w.dirty = true
	return ""

func earmark(i,name_key,amount):
	if amount<=0:
		return
	var due = shops[i].due
	due[name_key] = due.get(name_key,0)+amount
	w.dirty = true

func collect_pay(i,n=null):
	var g = w.org.team if n==null else n.team
	var p = city.player.position if n==null else n.body.position
	if not at_site(i,g,p) or (n==null and w.life.riding!=null):
		return 0
	var key = "@player" if n==null else n.title
	var store = shops[i]
	var b = s.wallet if n==null else s.funds(n)
	var amount = store.due.get(key,0)
	store.due.erase(key)
	b.wealth += amount
	if w.deployment.bases.get(i)=="HQ" and b.get("recovered",0)>0:
		s.treasury[g] += b.recovered
		b.recovered = 0
		w.dirty = true
	if amount>0:
		w.dirty = true
	return amount

func shop_task(n,b):
	var p = n.body.position
	var i = nearest(n.team,p)
	var pay_site = -1
	for j in shops:
		if ready_site(j,n.team) and shops[j].due.has(n.title):
			pay_site = j
			if j==i:
				break
	if b.get("recovered",0)>0:
		pay_site = s.base_for(n.team)
	if pay_site>=0 and ready_site(pay_site,n.team):
		if not at_site(pay_site,n.team,p):
			n.errand = s.door(pay_site)
			return true
		collect_pay(pay_site,n)
	if i<0:
		return false
	var k = b.kit
	var rounds = k.loaded+k.ammo
	var goal = 15 if n.rank==0 or n.reckless else 30
	var index = -1
	var qty = 1
	if k.pistol==0:
		index = 0
	elif rounds<goal and (rounds<6 or b.wealth>=1500):
		index = 1
	elif n.rank==0 and k.pack==0:
		index = 2
	elif k.vest==0:
		index = 3
	if index<0 or b.wealth<Gear.PRICE[index]:
		return false
	if n.rank==0 and k.pistol==0 and n.ambition>=80 and k.pack==0:
		index = 2
		if b.wealth<Gear.PRICE[index]:
			return false
	var key = Gear.ITEMS[index]
	if shops[i].kit[key]<=0:
		return false
	if index==1:
		qty = mini(goal-rounds,mini(int(b.wealth/100),shops[i].kit.ammo))
	if not at_site(i,n.team,p):
		n.errand = s.door(i)
		return true
	purchase(i,index,qty,n)
	return false

func bundle():
	return {"kit":Gear.empty(),"money":0,"goods":0,"receipts":0,"team":-1}

func nonempty(box):
	if box.money+box.goods+box.receipts>0:
		return true
	for key in Gear.ITEMS:
		if box.kit[key]>0:
			return true
	return false

func place(box,p):
	if not nonempty(box):
		return
	box.x = p.x
	box.z = p.z
	caches.append(box)
	box_marker(box)
	w.dirty = true

var markers = []
func box_marker(box):
	var p = Vector3(box.x,0,box.z)
	var label = pin(p+Vector3.UP*0.75,"◆  LOOT",MINT)
	label.visibility_range_end = 64
	var case_mesh = MeshInstance3D.new()
	case_mesh.mesh = BoxMesh.new()
	case_mesh.mesh.size = Vector3(0.86,0.41,0.57)
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color("307b72")
	mat.metallic = 0.45
	case_mesh.material_override = mat
	case_mesh.position = p+Vector3.UP*0.21
	city.add_child(case_mesh)
	markers.append([label,case_mesh])

func unload_bag(b,g,box):
	Gear.unload(b.kit)
	for key in Gear.ITEMS:
		Gear.transfer(b.kit,box.kit,key,b.kit[key])
	box.money += b.wealth
	box.goods += b.goods
	box.receipts += Pay.carried(b)+b.get("recovered",0)
	box.team = g
	b.wealth = 0
	b.goods = 0
	b.cash = 0
	b.regional = 0
	b.recovered = 0
	b.batches.fill(0)
	Pay.clear_drops(b)

func drop(b,g,p):
	var box = bundle()
	unload_bag(b,g,box)
	place(box,p)

func leave_team(b,g,p):
	var box = bundle()
	box.receipts = Pay.carried(b)+b.get("recovered",0)
	box.team = g
	b.cash = 0
	b.regional = 0
	b.recovered = 0
	b.batches.fill(0)
	Pay.clear_drops(b)
	place(box,p)

func take(box,b,g):
	for key in Gear.ITEMS:
		var count = box.kit[key] if key=="ammo" else maxi(0,1-b.kit[key])
		Gear.transfer(box.kit,b.kit,key,count)
	var goods = mini(box.goods,maxi(0,Gear.capacity(b)-b.goods))
	b.goods += goods
	box.goods -= goods
	b.wealth += box.money
	box.money = 0
	if box.team==g:
		b.recovered = b.get("recovered",0)+box.receipts
	else:
		b.wealth += box.receipts
	box.receipts = 0
	if b.kit.loaded==0:
		Gear.reload_weapon(b,s.elapsed)
	w.dirty = true

func loot(p,n=null,preview=false):
	for j in range(caches.size()-1,-1,-1):
		var box = caches[j]
		var point = Vector3(box.x,0,box.z)
		# A passenger's belongings can land inside a car. Walls still block pickup.
		if p.distance_to(point)>5 or not w.clear_line(p,point,false,1):
			continue
		var b = s.wallet if n==null else s.funds(n)
		if n!=null and (b.kit.pistol>0 or box.kit.pistol==0) and box.kit.ammo==0:
			continue
		if box.money+box.receipts+box.kit.ammo==0 and (box.goods==0 or b.goods>=Gear.capacity(b)):
			if not ["pistol","vest","pack"].any(func(item):return box.kit[item]>0 and b.kit[item]==0):
				continue
		if preview:
			return true
		take(box,b,w.org.team if n==null else n.team)
		if not nonempty(box):
			for node in markers[j]:
				node.queue_free()
			markers.remove_at(j)
			caches.remove_at(j)
		return true
	return false

func trunk(stow):
	var p = city.player.position
	var nearest_car = -1
	var dist = 4.5
	for j in w.life.cars.size():
		var car = w.life.cars[j]
		var d = car.body.position.distance_to(p)
		if (car.parked or car.disabled) and car.motion.length()<0.8 and d<dist:
			var edge = car.body.position.move_toward(p,minf(d,2.3))
			if w.clear_line(p,edge):
				dist = d
				nearest_car = j
	if nearest_car<0:
		return "Stand beside a stopped car"
	var box = trunks.get(nearest_car,bundle())
	if stow:
		if box.receipts>0 and box.team!=w.org.team:
			return "Empty this trunk first"
		unload_bag(s.wallet,w.org.team,box)
	else:
		take(box,s.wallet,w.org.team)
	trunks[nearest_car] = box
	w.dirty = true
	return "Trunk   •   $%.2f   /   %d guns   /   %d rounds   /   %d goods" % [box.money/100.0,box.kit.pistol,box.kit.ammo,box.goods]

func release_pay(name_key):
	for shop in shops.values():
		shop.cut += shop.due.get(name_key,0)
		shop.due.erase(name_key)

func captured(i,was_hq):
	if not shops.has(i):
		return
	var store = shops[i]
	var box = bundle()
	box.kit = store.kit
	box.money = store.cut+store.supplier
	for amount in store.due.values():
		box.money += amount
	var g = store.team
	if was_hq:
		box.money += s.treasury.get(g,0)+s.reserves.get(g,0)
		s.treasury[g] = 0
		s.reserves[g] = 0
	box.receipts = roundi(s.ledger.clubs.get(i,0)*0.62)
	box.team = g
	s.ledger.clubs.erase(i)
	place(box,s.door(i))
	shops.erase(i)
	pins[i].queue_free()
	pins.erase(i)

func held_cash():
	var total = freight.held_cash()
	for store in shops.values():
		total += store.cut+store.supplier
		for amount in store.due.values():
			total += amount
	for box in caches+trunks.values():
		total += box.money+box.receipts
	return total

func pack():
	return {"shops":shops,"trunks":trunks,"caches":caches,"freight":freight.pack()}

func restore(data):
	for field in ["shops","trunks"]:
		for key in data[field]:
			get(field)[int(key)] = data[field][key]
	for i in shops:
		label_site(i)
	caches = data.caches
	for box in caches:
		box_marker(box)
	freight.restore(data.freight)

const PANEL = Rect2(16,206,344,331)
const BUY_KEYS = [KEY_1,KEY_2,KEY_3,KEY_4,KEY_5]

func panel_key(point):
	var offset = point-PANEL.position
	if offset.y>=79 and offset.y<194:
		return BUY_KEYS[int((offset.y-79)/23)]
	if offset.y>=246 and offset.y<269:
		if offset.x>=201:
			return KEY_7
		if offset.x>=76:
			return KEY_6
	return 0

func click(pixel):
	var point = w.get_global_transform_with_canvas().affine_inverse()*pixel
	if not menu or not PANEL.has_point(point):
		return false
	var code = panel_key(point)
	if code:
		key(code)
	return true

func key(code):
	if code==KEY_ESCAPE and menu:
		menu = false
		w.queue_redraw()
		return true
	if code not in [KEY_TAB,KEY_I,KEY_R,KEY_6,KEY_7,KEY_1,KEY_2,KEY_3,KEY_4,KEY_5]:
		return false
	if w.life.riding!=null or city.impact.stunned>0:
		return false
	var p = city.player.position
	var i = nearest(w.org.team,p)
	if code==KEY_R:
		if Gear.reload_weapon(s.wallet,s.elapsed):
			w.dirty = true
	elif code in [KEY_6,KEY_7]:
		if not menu:
			return false
		w.life.say(trunk(code==KEY_6))
	elif code in [KEY_TAB,KEY_I]:
		city.release_trigger()
		menu = not menu
		if menu and i>=0:
			var paid = collect_pay(i)
			if paid>0:
				w.life.say("Collected $%.2f wages" % (paid/100.0))
	elif menu:
		var j = BUY_KEYS.find(code)
		var index = [0,1,1,2,3][j]
		var qty = 15 if j==2 else 1
		var issue = purchase(i,index,qty)
		w.life.say(issue if issue!="" else "Bought %d × %s" % [qty,Gear.NAMES[index]])
	else:
		return false
	w.queue_redraw()
	return true

func draw():
	var b = s.wallet
	var k = b.kit
	var ammo = "UNARMED" if k.pistol==0 else "9 mm    %d / %d" % [k.loaded,k.ammo]
	if k.reload_at>0:
		ammo = "RELOAD    %.1fs" % maxf(0,k.reload_at-s.elapsed)
	w.plate(Vector2(16,166),226,31,MINT if Gear.armed(b) else GOLD)
	w.caption(Vector2(28,187),ammo,Color.WHITE,14)
	w.caption(Vector2(166,187),"Tab  Kit",GOLD,14)
	if not menu or w.life.riding!=null:
		return
	var i = nearest(w.org.team,city.player.position)
	var local = at_site(i,w.org.team,city.player.position)
	w.plate(PANEL.position,PANEL.size.x,PANEL.size.y,GOLD)
	var pos = PANEL.position+Vector2(15,25)
	var mouse = w.get_local_mouse_position()
	var hover = panel_key(mouse) if PANEL.has_point(mouse) else 0
	if hover in BUY_KEYS:
		w.draw_rect(Rect2(PANEL.position+Vector2(6,79+23*BUY_KEYS.find(hover)),Vector2(332,23)),Color(1,1,1,0.12))
	w.caption(pos,"QUARTERMASTER    /    "+("OPEN" if local else "FIELD KIT"),GOLD,17)
	var line = "No counter in service"
	if i>=0:
		var d = city.player.position.distance_to(s.door(i))
		line = "%s #%d   ·   %d m   ·   Pay $%.2f" % [w.deployment.bases[i],i+1,roundi(d),shops[i].due.get("@player",0)/100.0]
		if not local:
			var target = city.camera.unproject_position(s.door(i))
			w.draw_arc(target.clamp(Vector2(24,35),w.size-Vector2(24,40)),14,0,TAU,24,GOLD,3)
	w.caption(pos+Vector2(0,23),line,MINT,14)
	w.caption(pos+Vector2(0,49),"ITEM                                     PRICE      STOCK",DIM,12)
	for j in 5:
		var index = [0,1,1,2,3][j]
		var item = Gear.ITEMS[index]
		var qty = 15 if j==2 else 1
		var stock = shops[i].kit[item] if i>=0 else 0
		var price = Gear.PRICE[index]*qty
		var owned = index!=1 and k[item]>0
		var tint = MINT if owned else Color.WHITE if local and b.wealth>=price and stock>=qty else DIM
		var at = pos+Vector2(0,72+j*23)
		w.caption(at,"[%d]  " % (j+1)+Gear.NAMES[index]+(" ×15" if qty==15 else ""),tint,14)
		w.caption(at+Vector2(189,0),"Owned" if owned else "$%d" % (price/100),tint,14)
		w.caption(at+Vector2(272,0),str(int(stock)),tint,14)
	w.caption(pos+Vector2(0,192),"Personal $%.2f    /    Recovered $%.2f" % [b.wealth/100.0,b.get("recovered",0)/100.0],MINT,14)
	w.caption(pos+Vector2(0,215),"Pack  +5 goods     •     Vest  −25% gun damage",DIM,13)
	w.caption(pos+Vector2(0,237),"Trunk",DIM,13)
	w.caption(pos+Vector2(65,237),"[6]  Stow all",GOLD if hover==KEY_6 else Color.WHITE,13)
	w.caption(pos+Vector2(190,237),"[7]  Retrieve",GOLD if hover==KEY_7 else Color.WHITE,13)
	w.caption(pos+Vector2(0,259),"At HQ, reopen to return syndicate receipts.",DIM,13)
	w.caption(pos+Vector2(0,286),"Click or 1–5 to buy    •    Tab  Close    /    Live",GOLD,14)
