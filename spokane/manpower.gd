extends RefCounted

const INK = Color("0a131d")
const MUTED = Color("a5bbca")
const GOLD = Color("ffcd56")
const GREEN = Color("54e2ba")
const ALERT = Color("ff8370")
const SIZE = Vector2(1152,648)
const VIEW = Rect2(0,66,804,504)
const MINUS = Rect2(824,255,58,36)
const PLUS = Rect2(1074,255,58,36)
const ASSAULT = Rect2(824,299,308,40)
const LOCK = Rect2(824,298,308,30)
const PREVIOUS = Rect2(824,371,36,31)
const NEXT = Rect2(1096,371,36,31)
const BUILD_BUTTON = Rect2(824,533,308,39)
const RESET = Rect2(953,17,76,31)
const CLOSE = Rect2(1044,17,88,31)
const PREFS = "user://strategic_map.cfg"
const LAYERS = ["Territory","Manpower","Influence","Population","Buildings","Economy","Supply","Command"]
var layers = [true,false,false,false,false,false,false,false]
var report = false
var industrial = false
const PLANT = Rect2(982,533,150,39)
const CLUB = Rect2(824,533,150,39)
var zoom = 1.0
var fit
var drag_start
var drag_origin
var dragging = false
var alerts = []
var tags = []
var page = 0
var property_id = -1
var confirming = false
var city
var chart
var d
var selected = -1
var preview = -1
var preview_field = []
var rows = []
var message = ""
var origin
var factor
var pool = 0
var donors = {}
var mouse

func setup(world):
	city = world
	chart = world.chart
	d = city.war.deployment
	fit = minf(766.0/city.geo.size.x,466.0/city.geo.size.y)
	reset()
	var prefs = ConfigFile.new()
	if prefs.load(PREFS)==OK:
		for j in LAYERS.size():
			layers[j] = prefs.get_value("map",LAYERS[j],layers[j])

func reset():
	zoom = 1.0
	factor = fit
	origin = VIEW.get_center()-city.geo.size*factor/2

func center(i):
	var c = city.CITY.blocks[i].c
	return Vector2(c[0],c[1])

func clamp_view():
	origin = origin.clamp(VIEW.get_center()-city.geo.size*factor,VIEW.get_center())

func zoom_at(p,value):
	var anchor = (p-origin)/factor
	zoom = clampf(value,1.0,9.0)
	factor = fit*zoom
	origin = p-anchor*factor
	clamp_view()

func open(finances=false):
	report = finances
	chart.show()
	city.release_trigger()
	reset()
	select(city.district)
	page = 0

func close():
	report = false
	drag_start = null
	chart.hide()
	city.release_trigger()

func friendly(i):
	return i>=0 and city.gang(i)==city.war.org.team

func select(i,id=-1):
	selected = i
	industrial = false
	property_id = id
	preview = -1
	preview_field = []
	confirming = false
	var sites = city.war.projects.sites
	if id<0 and sites.has(i):
		property_id = sites[i].building
	refresh()

func refresh():
	rows = d.stats()
	message = ""
	pool = 0
	donors.clear()
	if friendly(selected):
		for opt in d.candidates(selected,rows):
			pool += opt.spare
			donors[opt.chain[0]] = opt.spare
	alerts.clear()
	for i in city.war.fronts.battles:
		alerts.append([i,"Battle on #%d" % (i+1)])
	for i in d.bases:
		if friendly(i) and d.shortage(i,rows)>0:
			alerts.append([i,"%s #%d short %d" % [d.bases[i],i+1,d.shortage(i,rows)]])
	alerts.append_array(city.war.projects.news)
	page = mini(page,maxi(0,(alerts.size()-1)/3))
	chart.queue_redraw()

func layout():
	var k = minf(chart.size.x/SIZE.x,chart.size.y/SIZE.y)
	return Transform2D(0,(chart.size-SIZE*k)*0.5).scaled_local(Vector2.ONE*k)

func adjust(amount):
	if selected<0:
		return
	var count = d.order(selected,amount)
	refresh()
	if count:
		message = "%d ordered %s" % [count,"in" if amount>0 else "out"]
	else:
		message = "No eligible route or spare patrol"

func label(x,y,words,pt=15,tint=Color.WHITE,width=-1,center=false):
	chart.draw_string(ThemeDB.fallback_font,Vector2(x,y),words,HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT,width,pt,tint)

func button(rect,words,enabled=true):
	var hit = enabled and rect.has_point(mouse)
	chart.draw_rect(rect,GOLD if hit else Color("263c4c") if enabled else Color("192731"))
	label(rect.position.x,rect.get_center().y+6,words,15,INK if hit else Color.WHITE if enabled else MUTED,rect.size.x,true)

func estimate(i,field):
	if city.war.projects.building(i):
		return 0.0
	var total = city.life.pop.totals[i]
	if i==preview and property_id>=0 and is_same(field,preview_field):
		total = city.war.projects.new_total(i,property_id)
	return total*(0.15 if d.frontline(i) else 0.30)*field[i].percent/100.0

func layer_rect(j):
	return Rect2(133+j*102,17,97,31)

func alert_rect(j):
	return Rect2(12+j*242,581,235,35)

func pointer(e):
	if report:
		if e is InputEventMouseButton and e.pressed and CLOSE.has_point(layout().affine_inverse()*e.position):
			close()
		return
	var p = layout().affine_inverse()*e.position
	if e is InputEventMouseMotion:
		if drag_start!=null:
			dragging = dragging or p.distance_to(drag_start)>4
			if dragging:
				origin = drag_origin+p-drag_start
				clamp_view()
	elif e.button_index==MOUSE_BUTTON_LEFT:
		if e.pressed:
			if VIEW.has_point(p):
				drag_start = p
				drag_origin = origin
				dragging = false
			else:
				click(e.position,e.shift_pressed)
		elif drag_start!=null:
			if not dragging and VIEW.has_point(p):
				click(e.position,e.shift_pressed)
			drag_start = null
	elif e.pressed and e.button_index==MOUSE_BUTTON_RIGHT:
		drag_start = null
		select(-1)
	elif e.pressed and VIEW.has_point(p) and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		zoom_at(p,zoom*(1.28 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1/1.28))
	chart.queue_redraw()

func footprints(i):
	return layers[4] or zoom>=2.25 or preview==i or (property_id>=0 and selected==i)

func click(pixel,bulk):
	var p = layout().affine_inverse()*pixel
	var projects = city.war.projects
	if CLOSE.has_point(p):
		close()
		return
	if RESET.has_point(p):
		reset()
		return
	for j in (8 if city.war.ground else 5):
		if layer_rect(j).has_point(p):
			layers[j] = not layers[j]
			var prefs = ConfigFile.new()
			for k in LAYERS.size():
				prefs.set_value("map",LAYERS[k],layers[k])
			prefs.save(PREFS)
			return
	if Rect2(740,581,52,35).has_point(p) and alerts.size()>3:
		page = (page+1)%ceili(alerts.size()/3.0)
		return
	for j in mini(3,alerts.size()-page*3):
		if alert_rect(j).has_point(p):
			var i = int(alerts[page*3+j][0])
			select(i)
			zoom_at(VIEW.get_center(),maxf(zoom,2.0))
			origin = VIEW.get_center()-center(i)*factor
			return
	if VIEW.has_point(p):
		for block in city.war.start.factories:
			if p.distance_to(factory_position(block))<=12:
				select(block,city.war.start.factories[block].id)
				return
		for base in d.bases:
			if p.distance_to(base_position(base))<=14:
				select(base)
				return
		var pos = (p-origin)/factor
		var i = city.geo.locate(pos)
		var id = -1
		if i>=0 and footprints(i):
			for k in city.geo.by_block[i]:
				if Geometry2D.is_point_in_polygon(pos,city.occlusion.footprints[k]):
					id = k
					break
		if preview>=0 and preview==i and id>=0:
			property_id = id
			confirming = false
		else:
			select(i,id)
		return
	if selected<0:
		return
	var ids = city.geo.by_block[selected]
	if not ids.is_empty() and (PREVIOUS.has_point(p) or NEXT.has_point(p)):
		var step = 1 if NEXT.has_point(p) else -1
		property_id = ids[posmod(ids.find(property_id)+step,ids.size())] if property_id>=0 else ids[0]
		confirming = false
		return
	if not friendly(selected):
		if ASSAULT.has_point(p):
			city.war.fronts.target_order(selected,true)
			refresh()
		return
	if city.war.ground and BUILD_BUTTON.has_point(p):
		if not city.war.start.may_order(selected,true):
			message = "Requires regional Captain or Boss"
			return
		if projects.building(selected) or city.war.start.factories.has(selected):
			if confirming:
				projects.abandon(selected)
				select(selected)
			else:
				confirming = true
			return
	if city.war.ground and layers[5] and (LOCK.has_point(p) or PLUS.has_point(p) or MINUS.has_point(p)):
		return
	if LOCK.has_point(p):
		d.toggle(selected)
		refresh()
	elif PLUS.has_point(p) or MINUS.has_point(p):
		adjust((1 if PLUS.has_point(p) else -1)*(5 if bulk else 1))
	elif BUILD_BUTTON.has_point(p) and not d.bases.has(selected) and not ids.is_empty():
		if city.war.live_caps and projects.reason(city.war.org.team,selected)!="":
			return
		if preview<0:
			preview = selected
			industrial = city.war.ground and PLANT.has_point(p)
			preview_field = city.war.influence.coverage(city.war.org.team).duplicate(true) if industrial else city.war.influence.forecast(city.war.org.team,selected)
			if property_id<0:
				property_id = ids[0]
			zoom_at(VIEW.get_center(),maxf(zoom,2.4))
			origin = VIEW.get_center()-center(selected)*factor
		elif not city.war.live_caps:
			select(selected,property_id)
		elif not confirming:
			confirming = true
		elif projects.begin(city.war.org.team,selected,property_id,industrial):
			select(selected,property_id)

func polygon(shape):
	var points = PackedVector2Array()
	for p in shape:
		points.append(origin+p*factor)
	return points

func outline(points,tint,width):
	var ring = points.duplicate()
	ring.append(ring[0])
	chart.draw_polyline(ring,tint,width,true)

func base_position(i):
	var at = origin+center(i)*factor
	if city.war.projects.sites.has(i):
		var id = city.war.projects.sites[i].building
		at = origin+city.occlusion.bounds[id].get_center()*factor
	return at

func factory_position(i):
	var id = city.war.start.factories[i].id
	var point = origin+city.occlusion.bounds[id].get_center()*factor
	var delta = point-base_position(i)
	if delta.length()<30:
		point = base_position(i)+(delta.normalized() if delta.length()>0 else Vector2.RIGHT)*30
	return point

func draw_base(i):
	var at = base_position(i)
	var tint = city.COLORS[city.gang(i)]
	chart.draw_circle(at,14,INK)
	chart.draw_arc(at,14,0,TAU,32,tint,2,true)
	match d.bases[i]:
		"HQ":
			var crown = PackedVector2Array()
			for v in [Vector2(-9,-5),Vector2(-4,0),Vector2(0,-8),Vector2(4,0),Vector2(9,-5),Vector2(7,5),Vector2(-7,5)]:
				crown.append(at+v)
			chart.draw_colored_polygon(crown,GOLD)
			chart.draw_line(at+Vector2(-6,8),at+Vector2(6,8),GOLD,2)
		"Clubhouse":
			chart.draw_rect(Rect2(at-Vector2(6,3),Vector2(12,10)),tint)
			chart.draw_colored_polygon(PackedVector2Array([at+Vector2(-9,-2),at+Vector2(0,-9),at+Vector2(9,-2)]),tint)
			chart.draw_rect(Rect2(at+Vector2(-2,1),Vector2(4,6)),INK)
		_:
			var projects = city.war.projects
			var pct = 1-projects.sites[i].left/projects.BUILD
			chart.draw_arc(at,10,-PI/2,TAU*pct-PI/2,36,GOLD,3,true)
			label(at.x-13,at.y+4,str(int(pct*100)),11,GOLD,26,true)

func draw_district(i,live,field):
	var points = polygon(city.blocks[i])
	var tint = city.COLORS[city.gang(i)]
	var gain = field[i].percent>live[i].percent
	var fill = tint.darkened(0.57) if layers[0] else Color("243342")
	if layers[2] or preview>=0:
		fill = fill.lerp(GREEN,field[i].percent*0.003)
	chart.draw_colored_polygon(points,fill)
	var projects = city.war.projects
	var site = projects.sites.get(i,{}).get("building",-1)
	for id in city.geo.by_block[i]:
		var factory = projects.war.start.factories.get(i,{}).get("id",-1)==id
		if id!=site and not factory and not footprints(i):
			continue
		var b = polygon(city.occlusion.footprints[id])
		var picked = id==property_id or (VIEW.has_point(mouse) and Geometry2D.is_point_in_polygon(mouse,b))
		var color = GOLD if picked else Color("9de4ff") if factory else tint if id==site else GREEN if preview==i else Color("96abba")
		chart.draw_colored_polygon(b,color.darkened(0.15 if picked or id==site else 0.55))
		outline(b,color,2 if picked or id==site else 0.7)
	var at = origin+center(i)*factor
	if rows.is_empty():
		return
	var r = rows[i]
	var shortfall = friendly(i) and d.shortage(i,rows)>0
	var detail = zoom>=1.5 and zoom<2.25
	var compact = zoom<1.9
	var parts = []
	if layers[1] or detail or shortfall:
		parts.append("%d%s" % [r.assigned,"!" if shortfall else ""])
	if layers[2] or detail or preview>=0:
		parts.append("%d%%" % field[i].percent)
	var lines = []
	if parts.is_empty() and not layers[3] and zoom<2.25:
		if zoom<2.25 and not d.bases.has(i):
			lines.append("#%d" % (i+1))
	else:
		if not compact:
			parts.push_front("#%d" % (i+1))
		if not parts.is_empty():
			lines.append("  ".join(parts))
		if layers[3] or zoom>=2.25:
			lines.append("%d pop" % city.life.pop.totals[i])
	if city.war.ground and friendly(i):
		var s = city.war.start
		if layers[5]:
			var local = s.district(i)
			lines.append("$%d · %d buyers" % [local.gross/100,local.buyers.size()])
		if layers[6] and s.factories.has(i):
			var f = s.factories[i]
			lines.append("%d/%d · %d%%" % [f.stock,s.storage(f.id),live[i].percent])
			if f.stock==0:
				lines.append("Shortage")
		elif layers[6] and zoom>1.6:
			var source = s.factory_for(city.gang(i),city.v(center(i)))
			lines.append("Supply #%d" % (source+1) if source>=0 else "No supply")
		if layers[7]:
			var base = s.region(city.gang(i),i)
			lines.append("Post #%d" % (base+1) if base>=0 else "Isolated")
	if lines.is_empty():
		return
	if d.bases.has(i):
		at = base_position(i)+Vector2(0,17+lines.size()*7)
	var font = 11 if compact else 13
	var width = 0.0
	for line in lines:
		width = maxf(width,ThemeDB.fallback_font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,font).x+8)
	var size = Vector2(width,lines.size()*14+4)
	var rect = Rect2(at-size/2,size)
	for tag in tags:
		if tag.rect.intersects(rect):
			return
	tags.append({"rect":rect,"lines":lines,"font":font,"donor":donors.has(i),"tint":ALERT if shortfall else GREEN if gain else Color.WHITE})

# Draw after all fills. Shared edges get independent status lines on
# either side of the street, with room for the white selection outline.
func border_color(i,live,field):
	if city.war.fronts.battles.has(i):
		return ALERT
	if field[i].percent>live[i].percent:
		return GREEN
	return GOLD if city.war.border(i) else INK

func status_rings(points):
	var rings = Geometry2D.offset_polygon(points,-3.5,Geometry2D.JOIN_MITER)
	if rings.is_empty():
		rings.append(points)
	return rings

func draw_borders(live,field):
	for shape in city.blocks:
		outline(polygon(shape),INK,1.6)
	if selected>=0:
		outline(polygon(city.blocks[selected]),Color.WHITE,2.2)
	for i in city.blocks.size():
		var color = border_color(i,live,field)
		if color==INK:
			continue
		for ring in status_rings(polygon(city.blocks[i])):
			outline(ring,color,2.6)
		var fight = city.war.fronts.battles.get(i)
		if fight:
			var at = origin+center(i)*factor
			chart.draw_rect(Rect2(at-Vector2(24,23),Vector2(48,5)),INK)
			chart.draw_rect(Rect2(at-Vector2(24,23),Vector2(48*fight.held/city.war.fronts.hold_time,5)),city.COLORS[fight.attack])

func draw_tags():
	for tag in tags:
		var box = tag.rect
		chart.draw_rect(box,Color("08121bf5"))
		for j in tag.lines.size():
			label(box.position.x,box.position.y+13+j*14,tag.lines[j],tag.font,tag.tint,box.size.x,true)
		if tag.donor:
			chart.draw_circle(box.end,3,GREEN)

func info(y,caption,value,tint=Color.WHITE):
	label(824,y,caption,14,MUTED)
	chart.draw_string(ThemeDB.fallback_font,Vector2(960,y),str(value),HORIZONTAL_ALIGNMENT_RIGHT,172,14,tint)

func panel(live,field):
	var i = selected
	if i<0 or rows.is_empty():
		label(824,114,"Select a block",22)
		label(824,150,"Gold border   •   in reach",15,GOLD)
		label(824,178,"Red border   •   fighting",15,ALERT)
		label(824,206,"Green dot   •   available patrols",15,GREEN)
		label(824,234,"Crown   •   HQ       House   •   Clubhouse",14,MUTED)
		return
	var w = city.war
	var projects = w.projects
	var r = rows[i]
	var own = friendly(i)
	var tint = city.COLORS[city.gang(i)]
	label(824,95,"#%02d   %s" % [i+1,city.CITY.blocks[i].name],20,Color.WHITE,308)
	label(824,119,"%s   /   %s   %s" % [city.GANGS[city.gang(i)],"Frontline" if d.frontline(i) else "Interior",d.bases.get(i,"")],14,tint,308)
	info(146,"Residents   /   recruits","%d    /    %d of %d" % [city.life.pop.totals[i],r.local,city.life.pop.quotas[i]])
	info(168,"Your influence","%d%%" % live[i].percent if preview<0 else "%d%%  →  %d%%" % [live[i].percent,field[i].percent],GREEN)
	info(190,"Present   /   incoming","%d   /   %d" % [r.present,r.incoming])
	info(212,"Minimum garrison",d.minimum(i))
	if own and w.ground and layers[5]:
		label(824,234,"Economy   /   Toggle off for orders",14,GOLD)
		economy_info(i)
	elif own and (not w.ground or w.start.may_order(i)):
		info(234,"Within two blocks",pool,GREEN)
		button(MINUS,"−",d.surplus(rows,i,true)>0)
		button(PLUS,"+",pool>0)
		label(884,279,"%d assigned" % r.assigned,17,Color.WHITE,188,true)
		button(LOCK,"Maintain strength   ·   "+(str(d.targets[i]) if i in d.targets else "Off"))
		label(824,350,message if message!="" else "Shift + click to move up to five",14,GOLD if message!="" else MUTED,308)
	elif own:
		label(824,234,"Orders restricted   /   "+w.org.rank_name(),14,GOLD)
		economy_info(i)
	else:
		label(824,249,"NEUTRAL" if city.gang(i)==w.start.NEUTRAL else "RIVAL TERRITORY",15,tint)
		var reason = w.fronts.target_order(i)
		var price = "Targeting fee   $%d    ·    HQ   $%.2f" % [w.fronts.TARGET_FEE/100,w.start.treasury.get(w.org.team,0)/100.0] if w.ground else "Dispatch nearby recruits and soldiers"
		label(824,278,price,14,GOLD)
		button(ASSAULT,"Order assault on #%d" % (i+1) if reason=="" else reason,reason=="")
	chart.draw_line(Vector2(824,360),Vector2(1132,360),Color("314553"))
	var ids = city.geo.by_block[i]
	button(PREVIOUS,"‹",not ids.is_empty())
	button(NEXT,"›",not ids.is_empty())
	var id = property_id
	label(862,393,"Building %03d" % (id+1) if id>=0 else "%d buildings" % ids.size(),16,Color.WHITE,232,true)
	if id>=0:
		var b = city.geo.buildings[id]
		var use = d.bases.get(i,"") if projects.sites.get(i,{}).get("building")==id else "Housing"
		if w.start.factories.get(i,{}).get("id",-1)==id:
			use = "Factory"
		label(824,424,"%s   ·   %d m²   ·   %d floors" % [use,roundi(b.area),b.floors],14,GOLD,308)
		label(824,445,"%d m² total   ·   %d housing slots" % [roundi(b.floor_area),0 if city.geo.conversions.has(b.id) else b.capacity],14,MUTED)
	else:
		label(824,427,"Select a footprint or use the arrows.",14,MUTED)
	if preview>=0:
		var change = 0.0
		var gains = 0
		for k in city.blocks.size():
			if friendly(k):
				change += estimate(k,field)-estimate(k,live)
				gains += int(field[k].percent>live[k].percent)
		info(472,"Residents displaced",city.life.pop.totals[i]-projects.new_total(i,id),ALERT)
		if industrial:
			info(494,"Output   /   storage","%.1f per min   /   %d" % [w.start.rate(id)*live[i].percent*0.6,w.start.storage(id)],GREEN)
		else:
			info(494,"Recruit potential","%+.1f   ·   %d blocks gain" % [change,gains],GREEN)
		if w.ground:
			var price = projects.cost(id,industrial)
			var afford = w.start.treasury[w.org.team]>=price
			label(824,517,"%s   $%d    ·    180s    ·    HQ $%d" % ["Factory" if industrial else "Clubhouse",price/100,w.start.treasury[w.org.team]/100],14,GREEN if afford else ALERT)
			if not afford:
				button(BUILD_BUTTON,"Insufficient funds",false)
				return
		else:
			label(824,517,"180s build   ·   Recruitment pauses",13,MUTED)
		var action = "Confirm conversion" if confirming else "Convert building %03d" % (id+1)
		button(BUILD_BUTTON,action if w.live_caps else "Forecast only   ·   Clear preview")
	else:
		var sources = []
		for src in live[i].sources:
			sources.append("#%d +%d%%" % [src.block+1,src.value])
		label(824,472,"Sources   "+"   ".join(sources.slice(0,3)) if sources else "No friendly influence",13,MUTED,308)
		if sources.size()>3:
			label(824,490,"   ".join(sources.slice(3,7)),12,MUTED,308)
		if projects.building(i):
			info(507,"Factory" if projects.sites[i].get("factory",false) else "Clubhouse",projects.clock(projects.sites[i].left),GOLD)
			if w.ground and own and w.start.may_order(i,true):
				button(BUILD_BUTTON,"Confirm  ·  No refund" if confirming else "Cancel construction")
		elif own:
			var reason = projects.reason(w.org.team,i)
			if d.bases.has(i):
				info(505,"Operational",d.bases[i],GREEN)
			elif w.ground and reason=="":
				if w.start.may_order(i,true):
					button(CLUB,"Clubhouse")
					button(PLANT,"Factory")
				else:
					button(BUILD_BUTTON,"Requires regional Captain or Boss",false)
			elif not w.live_caps and not ids.is_empty():
				button(BUILD_BUTTON,"Preview clubhouse")
			else:
				button(BUILD_BUTTON,"Build clubhouse" if reason=="" else reason,reason=="")
	if own and w.ground:
		var start = w.start
		if start.factories.has(i):
			var f = start.factories[i]
			info(506,"Stock   /   capacity","%d / %d" % [f.stock,start.storage(f.id)],GREEN)
			if start.may_order(i,true) and start.factories.values().filter(func(x):return x.team==w.org.team).size()>1:
				button(BUILD_BUTTON,"Confirm  ·  No refund" if confirming else "Restore housing")
			else:
				button(BUILD_BUTTON,"Factory   ·   %d%% efficiency" % live[i].percent,false)
		var base = start.region(w.org.team,i)
		label(824,601,"HQ  $%.2f     ·     %s" % [start.treasury[w.org.team]/100.0,"Command #%d" % (base+1) if base>=0 else "Isolated"],14,GOLD)
		label(824,626,"J   Finances     /     F4   Override "+("ON" if start.override_rank else "off"),13,MUTED)
	else:
		label(824,603,"Right-click to clear selection",14,MUTED)

func economy_info(i):
	var s = city.war.start
	var area = s.district(i)
	info(258,"Buyers   /   sales","%d   /   $%d" % [area.buyers.size(),area.gross/100],GREEN)
	var guard = 0
	var cash = 0
	for n in city.war.roster:
		if n.block==i and city.war.org.active(n) and s.accounts.has(n.title):
			cash += s.Payroll.carried(s.accounts[n.title])
			if s.guards.has(n.title):
				guard += s.accounts[n.title].last
	info(280,"In transit","$%.2f" % (cash/100.0))
	info(302,"Guard posts   /   last pay","%d   /   $%.2f" % [s.guards.values().count(i),guard/100.0])
	info(324,"Clubhouse cash","$%.2f" % (s.ledger.clubs.get(i,0)*0.0062))
	var base = s.region(city.gang(i),i)
	var officer = s.nearest_member(city.gang(i),2,city.v(center(i)),INF)
	label(824,347,"Post #%d   /   Lt. %s" % [base+1,officer.title if officer!=null else "unavailable"] if base>=0 else "Isolated",13,MUTED,308)

func paint():
	mouse = layout().affine_inverse()*chart.get_local_mouse_position()
	chart.draw_rect(Rect2(Vector2.ZERO,chart.size),INK)
	chart.draw_set_transform_matrix(layout())
	if report:
		finances()
		chart.draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	var live = city.war.influence.coverage(city.war.org.team)
	var field = preview_field if preview>=0 else live
	tags.clear()
	for i in city.blocks.size():
		draw_district(i,live,field)
	draw_borders(live,field)
	draw_tags()
	for i in d.bases:
		draw_base(i)
	for i in city.war.start.factories:
		var point = factory_position(i)
		chart.draw_circle(point,12,INK)
		chart.draw_arc(point,12,0,TAU,28,Color("9de4ff"),2,true)
		label(point.x-12,point.y+5,"F",14,Color("9de4ff"),24,true)
	var at = origin+Vector2(city.player.position.x,city.player.position.z)*factor
	chart.draw_circle(at,6,INK)
	chart.draw_circle(at,4,GOLD)
	var side = Color("12212e")
	chart.draw_rect(Rect2(-2000,-2000,5000,2066),INK)
	chart.draw_rect(Rect2(-2000,570,5000,1500),INK)
	chart.draw_rect(Rect2(-2000,66,2000,504),INK)
	chart.draw_rect(Rect2(804,66,2000,504),INK)
	chart.draw_rect(Rect2(804,66,348,582),side)
	label(16,38,"CITY   /   PAUSED",15,GOLD)
	for j in (8 if city.war.ground else 5):
		button(layer_rect(j),LAYERS[j])
		if layers[j]:
			chart.draw_rect(Rect2(layer_rect(j).position+Vector2(0,30),Vector2(97,3)),GREEN)
	button(RESET,"Fit")
	if not city.war.ground:
		label(706,38,"BLOCK DETAILS",15,MUTED)
	button(CLOSE,"Close   M")
	for j in mini(3,alerts.size()-page*3):
		button(alert_rect(j),alerts[page*3+j][1])
	if alerts.size()>3:
		button(Rect2(740,581,52,35),"›")
	if alerts.is_empty():
		label(15,604,"No active alerts",15,MUTED)
	label(14,637,"Wheel  Zoom     Drag  Pan     Gold  In reach     Red  Fight / shortage     Green  Donor / gain     © OpenStreetMap contributors",12,MUTED)
	panel(live,field)
	chart.draw_set_transform_matrix(Transform2D.IDENTITY)
func finances():
	var s = city.war.start
	var g = city.war.org.team
	var row = s.ledger.book(g)
	var data = s.ledger.history[g]
	label(28,43,city.GANGS[g].to_upper()+"   /   FINANCES",23,GOLD)
	label(438,40,"PAUSED     •     2 min intervals     •     Next payroll in "+city.war.projects.clock(s.ledger.due-s.elapsed),15,MUTED)
	button(CLOSE,"Close   J")
	label(28,88,"HQ   $%.2f      /      Reserve   $%.2f      /      Lifetime sales   $%.2f      /      Your balance   $%.2f" % [s.treasury[g]/100.0,s.reserves.get(g,0)/100.0,row.gross/100.0,s.wallet.wealth/100.0],18)
	var names = ["Treasury","Gross sales","Active members","Mean wealth","Produced","Sold","Prolonged hardship","Territory"]
	for j in 8:
		var pos = Vector2(28+276*(j%4),116+190*(j/4))
		var color = [GOLD,GREEN,Color("9de4ff"),GOLD,GREEN,Color("9de4ff"),ALERT,GREEN][j]
		chart.draw_rect(Rect2(pos,Vector2(266,178)),Color("132533"))
		label(pos.x+16,pos.y+28,names[j],15,MUTED)
		if data.is_empty():
			label(pos.x+16,pos.y+90,"Awaiting first payroll",15,MUTED)
			continue
		var value = data.back()[j]
		label(pos.x+16,pos.y+62,"$%.2f" % value if j in [0,1,3] else str(int(value)),22,color)
		var high = 1.0
		for sample in data:
			high = maxf(high,sample[j])
		var last = null
		for k in data.size():
			var point = pos+Vector2(16+234.0*k/maxi(1,data.size()-1),159-80*data[k][j]/high)
			if last!=null:
				chart.draw_line(last,point,color,2,true)
			last = point
		chart.draw_circle(last,3,color)
	label(28,528,"LAST PAYROLL     /     Guard supplements  $%.2f      •      Welfare  $%.2f      •      Your pay  $%.2f" % [row.bonus/100.0,row.welfare/100.0,s.wallet.last/100.0],16,GREEN)
	label(28,568,"Delivery averages     /     Recruit  $%.2f      •      Soldier  $%.2f      •      Your completed deliveries  %d" % [row.recruit/100.0,row.soldier/100.0,s.wallet.jobs],16)
	label(28,616,"History shows up to four hours of completed payroll periods. Each chart starts at zero and scales to its own peak.",14,MUTED)
