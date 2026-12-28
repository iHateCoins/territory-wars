extends RefCounted

const INK = Color("0a131d")
const MUTED = Color("a5bbca")
const GOLD = Color("ffcd56")
const GREEN = Color("54e2ba")
const ALERT = Color("ff8370")
const SIZE = Vector2(1080,590)
const MINUS = Rect2(762,336,60,44)
const PLUS = Rect2(978,336,60,44)
const LOCK = Rect2(762,398,276,39)
var city
var chart
var d
var selected = -1
var active = false
var influence_view = false
var preview = -1
var preview_field = []
var rows = []
var message = ""
var origin
var factor
var areas = []
var pool = 0
var donors = {}
var mouse

func setup(world):
	city = world
	chart = world.chart
	d = city.war.deployment
	factor = minf(698.0/city.geo.size.x,434.0/city.geo.size.y)
	origin = Vector2(368,309)-city.geo.size*factor/2
	for shape in city.blocks:
		var line = PackedVector2Array()
		for p in shape:
			line.append(origin+p*factor)
		line.append(line[0])
		areas.append(line)

func open():
	influence_view = false
	active = true
	chart.show()
	city.release_trigger()
	var i = city.district
	if i<0 or city.gang(i)!=city.war.org.team:
		i = city.owners.find(city.war.org.team)
	select(i)

func select(i):
	selected = i
	rows = d.stats()
	message = ""
	pool = 0
	donors.clear()
	if i>=0:
		for opt in d.candidates(i,rows):
			pool += opt.spare
			donors[opt.chain[0]] = opt.spare
	chart.queue_redraw()

func layout():
	var k = minf(chart.size.x/SIZE.x,chart.size.y/SIZE.y)
	return Transform2D(0,(chart.size-SIZE*k)*0.5).scaled_local(Vector2.ONE*k)

func click(pixel,bulk):
	if influence_view:
		influence_click(pixel)
		return
	var p = layout().affine_inverse()*pixel
	if p.x<730:
		var i = city.geo.locate((p-origin)/factor)
		if i>=0 and city.gang(i)==city.war.org.team:
			select(i)
		return
	if selected<0:
		return
	if LOCK.has_point(p):
		d.toggle(selected)
		select(selected)
	elif PLUS.has_point(p) or MINUS.has_point(p):
		adjust((1 if PLUS.has_point(p) else -1)*(5 if bulk else 1))

func adjust(amount):
	if selected<0:
		return
	var count = d.order(selected,amount)
	select(selected)
	if count:
		message = "%d ordered %s" % [count,"in" if amount>0 else "out"]
	else:
		message = "No eligible route or spare patrol"

func label(x,y,words,pt=15,tint=Color.WHITE,width=-1,center=false):
	chart.draw_string(ThemeDB.fallback_font,Vector2(x,y),words,HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT,width,pt,tint)

func button(rect,words,enabled=true):
	var hit = enabled and rect.has_point(mouse)
	chart.draw_rect(rect,GOLD if hit else Color("263c4c") if enabled else Color("192731"))
	label(rect.position.x,rect.get_center().y+6,words,18,INK if hit else Color.WHITE if enabled else MUTED,rect.size.x,true)

func paint():
	chart.draw_rect(Rect2(Vector2.ZERO,chart.size),INK)
	var xf = layout()
	mouse = xf.affine_inverse()*chart.get_local_mouse_position()
	chart.draw_set_transform_matrix(xf)
	if influence_view:
		paint_influence()
		chart.draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	label(24,43,"MANPOWER",27)
	label(230,41,"Select a friendly block",16,MUTED)
	label(752,40,"TAB   Influence       M   Resume",16,GOLD)
	chart.draw_line(Vector2(24,63),Vector2(1056,63),Color("35475b"),2)
	var team = city.war.org.team
	var hover = city.geo.locate((mouse-origin)/factor)
	for i in areas.size():
		var own = city.gang(i)==team
		var tint = city.COLORS[city.gang(i)]
		var shade = 0.49 if own else 0.84
		if own and i==hover:
			shade = 0.30
		chart.draw_colored_polygon(areas[i].slice(0,-1),tint.darkened(shade))
		chart.draw_polyline(areas[i],INK,3,true)
		var c = city.CITY.blocks[i].c
		var at = origin+Vector2(c[0],c[1])*factor
		if not own:
			label(at.x-24,at.y+5,"#%d" % (i+1),13,MUTED,48,true)
			continue
		var low = rows[i].assigned<d.minimum(i)
		var base = d.bases.get(i,"")
		var name = base if base!="" else "#%d" % (i+1)
		label(at.x-30,at.y-3,name,12,GOLD if base!="" else Color.WHITE,60,true)
		label(at.x-30,at.y+16,str(rows[i].assigned),17,ALERT if low else Color.WHITE,60,true)
		if i in donors:
			chart.draw_circle(at+Vector2(18,10),3,GREEN)
		if city.war.fronts.battles.has(i) or low:
			chart.draw_polyline(areas[i],ALERT,2,true)
	if selected>=0:
		chart.draw_polyline(areas[selected],GOLD,3,true)
	label(24,550,"Assigned strength    •    Green dot   Available donor    •    Red   Battle or shortage",15,MUTED)
	label(24,575,"Orders move on foot when play resumes.    © OpenStreetMap contributors · ODbL",13,MUTED)
	chart.draw_rect(Rect2(740,83,320,482),Color("132331"))
	if selected<0:
		label(762,130,"No controlled blocks",18)
		chart.draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	var i = selected
	var r = rows[i]
	label(762,117,"#%02d   %s" % [i+1,city.CITY.blocks[i].name],18,Color.WHITE,275)
	label(762,144,("FRONTLINE" if d.frontline(i) else "INTERIOR")+"    /    MINIMUM %d" % d.minimum(i),14,GOLD)
	var info = [["Population",city.life.pop.totals[i]],["Local / cap","%d / %d" % [r.local,city.life.pop.quotas[i]]],["Present on block",r.present],["Incoming transfers",r.incoming],["Available within 2 blocks",pool]]
	for j in info.size():
		label(762,176+26*j,info[j][0],15,MUTED)
		label(987,176+26*j,str(info[j][1]),16,GREEN if j==4 else Color.WHITE,50,true)
	label(762,322,"ASSIGNED",14,MUTED,276,true)
	button(MINUS,"−",d.surplus(rows,i,true)>0)
	label(822,368,str(r.assigned),29,Color.WHITE,156,true)
	button(PLUS,"+",pool>0)
	button(LOCK,"Maintain strength   "+("•  %d" % d.targets[i] if i in d.targets else "Off"))
	label(762,470,"Shift + click to move up to five",15,MUTED)
	label(762,495,"Transfers reserve members now.",15,MUTED)
	label(762,534,message,15,GOLD,277)
	chart.draw_set_transform_matrix(Transform2D.IDENTITY)

# An uncommitted site is local to this view. No timers, troops or saves change.
func open_influence():
	open()
	influence_view = true
	preview = -1
	preview_field = []

func influence_click(pixel):
	var p = layout().affine_inverse()*pixel
	var i = city.geo.locate((p-origin)/factor)
	if i>=0 and city.gang(i)==city.war.org.team and not d.bases.has(i) and i!=preview:
		preview = i
		preview_field = city.war.influence.forecast(city.war.org.team,i)
	else:
		preview = -1
		preview_field = []
	chart.queue_redraw()

func estimate(i,field):
	return city.life.pop.totals[i]*(0.15 if d.frontline(i) else 0.30)*field[i].percent/100.0

func paint_influence():
	var team = city.war.org.team
	var live = city.war.influence.coverage(team)
	var field = preview_field if preview>=0 else live
	var hover = city.geo.locate((mouse-origin)/factor)
	var focus = hover if hover>=0 else (preview if preview>=0 else selected)
	var before = 0.0
	var after = 0.0
	var affected = 0
	label(24,43,"INFLUENCE",27)
	label(237,41,"Click a friendly block to preview a clubhouse",16,MUTED)
	label(752,40,"TAB   Territory map       M   Resume",16,GOLD)
	chart.draw_line(Vector2(24,63),Vector2(1056,63),Color("35475b"),2)
	for i in areas.size():
		var own = city.gang(i)==team
		var percent = field[i].percent
		var tint = INK.lerp(city.COLORS[team],0.12+0.5*percent/100.0) if own else city.COLORS[city.gang(i)].darkened(0.83)
		if own:
			before += estimate(i,live)
			after += estimate(i,field)
			affected += int(percent>live[i].percent)
			if percent==0:
				tint = Color("663038")
		chart.draw_colored_polygon(areas[i].slice(0,-1),tint)
		chart.draw_polyline(areas[i],INK,3,true)
		var c = city.CITY.blocks[i].c
		var at = origin+Vector2(c[0],c[1])*factor
		var name = "SITE" if i==preview else d.bases.get(i,"#%d" % (i+1))
		label(at.x-32,at.y-3,name,12,GOLD if i==preview or d.bases.has(i) else MUTED,64,true)
		if own or percent>0:
			label(at.x-30,at.y+15,"%d%%" % percent,15,Color.WHITE if own else GOLD,60,true)
		if percent>live[i].percent:
			chart.draw_polyline(areas[i],GREEN,2,true)
	if focus>=0:
		chart.draw_polyline(areas[focus],GOLD,3,true)
	label(24,550,"White   Controlled     •     Gold   Reach into rival territory     •     Green edge   Gain",15,MUTED)
	label(24,575,"Click the site again to clear. Preview never starts construction.    © OpenStreetMap contributors",13,MUTED)
	chart.draw_rect(Rect2(740,83,320,482),Color("132331"))
	label(762,119,"LIVE COVERAGE" if preview<0 else "PREVIEW    /    #%d" % (preview+1),19,GOLD)
	label(762,150,"Potential recruits   %.1f → %.1f" % [before,after],16)
	label(762,174,("Live caps" if city.war.live_caps else "Forecast only")+"   •   %d blocks gain" % affected,14,MUTED)
	chart.draw_line(Vector2(762,196),Vector2(1035,196),Color("35475b"),1)
	if focus<0:
		return
	label(762,229,"#%d   %s" % [focus+1,city.CITY.blocks[focus].name],18,Color.WHITE,275)
	var own = city.gang(focus)==team
	label(762,258,"Influence" if own else "Projected reach",16,MUTED)
	label(918,258,"%d%% → %d%%" % [live[focus].percent,field[focus].percent],16,GOLD)
	label(762,286,"Source                Steps          Share",15,MUTED)
	for j in mini(5,field[focus].sources.size()):
		var src = field[focus].sources[j]
		label(762,313+23*j,"#%d   %s" % [src.block+1,d.bases.get(src.block,"Site")],14)
		label(902,313+23*j,str(src.steps),14)
		label(983,313+23*j,"%d%%" % src.value,14,GREEN)
	if field[focus].sources.is_empty():
		label(762,316,"Outside the six-block radius",15,ALERT)
	if own:
		label(762,446,"Frontline   /   15%" if d.frontline(focus) else "Interior   /   30%",16)
		label(762,472,"Potential recruits   %.2f" % estimate(focus,field),15,MUTED)
	else:
		label(762,446,"Within reach" if field[focus].percent>0 else "Out of reach",16)
	label(762,514,"Stacks up to 100%. The preview",14,MUTED)
	label(762,536,"excludes property displacement.",14,MUTED)
