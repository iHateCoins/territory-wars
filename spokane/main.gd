extends Node

const CITY = preload("downtown.tscn")
const War = preload("war.gd")
const Geography = preload("geography.gd")
const GOLD = Color("ffcd56")
const INK = Color("0a131d")
const PALETTE = [Color("54e2ba"),Color("ff895b"),Color("b3a2ff")]
var profile = Geography.SPOKANE
var auto_path = War.SAVE
var manual_path = "user://territory_manual.json"
var city
var map
var screen = Control.new()
var panel = VBoxContainer.new()
var notice = Label.new()
var buttons = {}
var confirm = ""
var loading = false

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	map = Geography.new(profile)
	var layer = CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	layer.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.draw.connect(paint)
	screen.resized.connect(layout)
	screen.add_child(panel)
	panel.add_theme_constant_override("separation",7)
	screen.add_child(notice)
	notice.add_theme_color_override("font_color",Color("c1d2dc"))
	notice.add_theme_font_size_override("font_size",14)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu()

func layout():
	var scale_factor = minf(1.0,minf(screen.size.x/440.0,screen.size.y/590.0))
	var left = maxf(22.0,screen.size.x*0.075)
	panel.scale = Vector2.ONE*scale_factor
	panel.position = Vector2(left,screen.size.y/2-(102 if city else 80)*scale_factor)
	panel.size = Vector2(320,0)
	notice.scale = panel.scale
	notice.position = Vector2(left,panel.position.y+panel.get_combined_minimum_size().y*scale_factor+14*scale_factor)
	notice.size = Vector2(355,70)
	screen.queue_redraw()

func paint():
	var s = screen.size
	screen.draw_rect(Rect2(Vector2.ZERO,s),Color("07101bdd") if city else INK)
	if not city:
		var k = maxf(s.x*0.77/map.size.x,s.y*1.12/map.size.y)
		var origin = Vector2(s.x*0.76,s.y*0.51)
		var xf = Transform2D(-0.21,origin).scaled_local(Vector2.ONE*k)
		xf.origin -= xf.basis_xform(map.size/2)
		for i in map.blocks.size():
			var tint = PALETTE[map.owners[i]]
			var poly = xf*map.blocks[i]
			screen.draw_colored_polygon(poly,INK.lerp(tint,0.20))
			poly.append(poly[0])
			screen.draw_polyline(poly,INK.lerp(tint,0.62),2,true)
		for b in profile.data.buildings:
			var poly = xf*Geography.polygon(b)
			poly.append(poly[0])
			screen.draw_polyline(poly,Color("dff8ff4a"),1,true)
		for road in profile.data.roads:
			screen.draw_polyline(xf*Geography.polygon(road),Color("0c1622"),4,true)
		for i in map.blocks.size():
			var c = profile.data.blocks[i].c
			var p = xf*Vector2(c[0],c[1])
			screen.draw_circle(p,6,INK)
			screen.draw_circle(p,3,PALETTE[map.owners[i]])
		var pin = xf*Vector2(map.spawn.x,map.spawn.z)
		screen.draw_arc(pin,16,0,TAU,48,GOLD,2,true)
		screen.draw_circle(pin,6,GOLD)
		var edge = panel.position.x+340*panel.scale.x
		screen.draw_rect(Rect2(0,0,edge,s.y),INK)
		for i in 100:
			var shade = INK
			shade.a = 1-i/100.0
			screen.draw_rect(Rect2(edge+2*i,0,2,s.y),shade)
	var font = ThemeDB.fallback_font
	var u = panel.scale.x
	screen.draw_set_transform(panel.position,0,Vector2.ONE*u)
	screen.draw_rect(Rect2(0,-146,36,3),GOLD)
	screen.draw_string(font,Vector2(0,-119),profile.name.to_upper()+"    /    "+str(map.blocks.size())+" BLOCKS",0,-1,14,PALETTE[0])
	var title = "PAUSED" if city else "TERRITORY"
	screen.draw_string(font,Vector2(-3,-62),title,0,-1,55,Color.WHITE)
	screen.draw_string(font,Vector2(-2,-19),city.war.org.rank_name().to_upper()+"   /   "+city.GANGS[city.war.org.team].to_upper() if city else "WARS",0,-1,20 if city else 42,GOLD)
	screen.draw_set_transform(Vector2.ZERO)
	screen.draw_string(font,Vector2(panel.position.x,s.y-16),"PRE-BETA    /    © OpenStreetMap contributors · ODbL",0,-1,11,Color("98aebc"))

func style(color):
	var box = StyleBoxFlat.new()
	box.bg_color = color
	box.content_margin_left = 16
	box.border_width_left = 3
	box.border_color = GOLD if color==GOLD else Color("425367")
	return box

func action(id,title,enabled=true):
	var button = Button.new()
	button.text = title
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(320,42)
	button.disabled = not enabled
	button.add_theme_font_size_override("font_size",16)
	for state in ["normal","hover","pressed","disabled","focus"]:
		button.add_theme_stylebox_override(state,style(GOLD if state in ["hover","pressed","focus"] else Color("182837")))
	button.add_theme_color_override("font_focus_color",INK)
	button.add_theme_color_override("font_hover_color",INK)
	button.add_theme_color_override("font_pressed_color",INK)
	button.pressed.connect(choose.bind(id))
	button.mouse_entered.connect(func():
		if not button.disabled:
			button.grab_focus())
	panel.add_child(button)
	buttons[id] = button

func slot_text(label,data):
	if data==null or not data.has("saved"):
		return label
	var local = int(data.saved)+int(Time.get_time_zone_from_system().bias)*60
	var stamp = Time.get_datetime_string_from_unix_time(local,true)
	return label+"    ·    "+stamp.substr(5,11)

func menu(message=""):
	screen.show()
	get_tree().paused = city!=null
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	for b in panel.get_children():
		panel.remove_child(b)
		b.queue_free()
	buttons.clear()
	notice.text = message
	if confirm:
		action("cancel","Cancel")
		action("accept",{"ground":"Start Ground Up","influence":"Start influence campaign","new":"Start new game","load":"Load saved game","quit":"Exit game","save":"Replace manual save"}[confirm])
	elif city:
		city.release_trigger()
		city.war.finish_write()
		action("resume","Resume")
		action("save","Save game")
		var manual = War.read_slot(manual_path,profile)
		action("load",slot_text("Load game",manual),manual!=null)
		action("main","Main menu")
		action("quit","Exit game")
		if not message:
			notice.text = "%s   •   Main menu and Exit update only the autosave." % ("Ground Up" if city.war.ground else "Influence" if city.war.live_caps else "Standard")
	else:
		var automatic = War.read_slot(auto_path,profile)
		var manual = War.read_slot(manual_path,profile)
		action("continue",slot_text("Continue",automatic),automatic!=null)
		action("new","New game   /   Standard")
		action("ground","New game   /   Ground Up",not preload("ground_up.gd").starts(map).is_empty())
		action("influence","New game   /   Influence")
		action("load",slot_text("Load game",manual),manual!=null)
		action("quit","Exit game")
		if not message:
			notice.text = "Ground Up   •   Start as a Recruit with eight allies, one block and a factory."
			if (not automatic and FileAccess.file_exists(auto_path)) or (not manual and FileAccess.file_exists(manual_path)):
				notice.text = "An incompatible or damaged save was skipped."
	for b in panel.get_children():
		if not b.disabled:
			b.grab_focus()
			break
	layout()

func choose(id):
	if loading:
		return
	var accepted = id=="accept"
	if accepted:
		id = confirm
	confirm = ""
	if not accepted:
		var warning = ""
		if id in ["new","ground","influence"] and FileAccess.file_exists(auto_path):
			warning = "Replace the current autosave? Your manual save will be kept."
		if id=="load":
			warning = "Restore the manual save and replace current autosave progress?"
		if id=="save" and FileAccess.file_exists(manual_path):
			warning = "Replace your previous manual save?"
		if id=="quit" and city:
			warning = "Autosave this campaign and exit?"
		if warning:
			confirm = id
			menu(warning)
			return
	match id:
		"cancel":
			menu()
		"resume":
			screen.hide()
			get_tree().paused = false
		"save":
			var ok = War.write_snapshot(manual_path,city.war.snapshot())
			menu("Manual save complete." if ok else "Save failed. Check available space.")
		"new","ground","influence","continue","load","main","quit":
			loading = true
			notice.text = "Loading…" if id in ["new","ground","influence","continue","load"] else "Closing…"
			transition.call_deferred(id)

func transition(id):
	var data = null
	if id in ["continue","load"]:
		data = War.read_slot(auto_path if id=="continue" else manual_path,profile)
		if data==null or data.population.slots.size()!=map.street_slots():
			loading = false
			menu("Save unavailable. The current campaign was kept.")
			return
	if city:
		if id in ["main","quit"]:
			city.war.save_state()
			if city.war.save_error:
				loading = false
				menu("Autosave failed. Campaign still open.")
				return
		city.war.finish_write()
		city.war.save_path = ""
		city.free()
		city = null
	loading = false
	get_tree().paused = false
	if id=="quit":
		get_tree().quit()
	elif id=="main":
		menu()
	else:
		city = CITY.instantiate()
		city.process_mode = Node.PROCESS_MODE_PAUSABLE
		city.profile = profile
		city.war.save_path = auto_path
		city.war.initial = data
		city.war.fresh = id in ["new","ground","influence"]
		city.war.ground = id=="ground" or (data!=null and data.has("ground") and data.ground!=null)
		city.war.live_caps = id=="influence" or city.war.ground
		add_child(city)
		screen.hide()
		if id!="continue":
			city.war.save_state()
			if city.war.save_error:
				menu("Unable to write the autosave.")

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		if loading or (city and not screen.visible and city.directory.visible):
			return
		get_viewport().set_input_as_handled()
		if confirm:
			choose("cancel")
		elif city:
			if screen.visible:
				choose("resume")
			else:
				menu()

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST and not loading:
		loading = true
		transition.call_deferred("quit")
