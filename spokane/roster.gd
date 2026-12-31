extends ColorRect

var city
var org
var gang := OptionButton.new()
var list := ItemList.new()
var profile := RichTextLabel.new()
var ledger := RichTextLabel.new()
var summary := Label.new()
var guide := Label.new()
var name_field := LineEdit.new()
var found := Button.new()
var shown := []
var confirming := false

func heading(text):
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",14)
	label.add_theme_color_override("font_color",Color("9eb6ca"))
	return label

func setup(world):
	city = world
	org = city.war.org
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color("0c121bfa")
	var frame = MarginContainer.new()
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left","right","top","bottom"]:
		frame.add_theme_constant_override("margin_"+edge,22)
	var column = VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	frame.add_child(column)
	var top = HBoxContainer.new()
	column.add_child(top)
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.add_theme_font_size_override("font_size",21)
	top.add_child(summary)
	var close = Button.new()
	close.text = "  Resume   Esc  "
	close.pressed.connect(hide)
	top.add_child(close)
	column.add_child(HSeparator.new())
	var row = HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation",20)
	column.add_child(row)
	for j in 3:
		var section = VBoxContainer.new()
		section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(section)
		if j==0:
			section.add_child(gang)
			gang.item_selected.connect(select_team)
			section.add_child(list)
			list.size_flags_vertical = Control.SIZE_EXPAND_FILL
			list.item_selected.connect(show_member)
		else:
			section.add_child(heading("PERSONNEL FILE" if j==1 else "CITY HISTORY   /   NEWEST FIRST"))
			var scroll = profile if j==1 else ledger
			scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
			section.add_child(scroll)
	column.add_child(HSeparator.new())
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide.custom_minimum_size.y = 48
	column.add_child(guide)
	var actions = HBoxContainer.new()
	column.add_child(actions)
	name_field.placeholder_text = "New gang name"
	name_field.max_length = 16
	name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_field.text_changed.connect(func(_v): cancel_confirmation())
	actions.add_child(name_field)
	found.pressed.connect(attempt)
	actions.add_child(found)
	hide()

func open():
	city.release_trigger()
	city.life.request = 0
	org.war.recruit = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	show()
	refresh()

func refresh():
	summary.text = "%s   /   %s     •     %.1f reputation     •     %d blocks" % [city.GANGS[org.team],org.rank_name(),org.war.respect,city.owners.count(org.team)]
	summary.add_theme_color_override("font_color",city.COLORS[org.team])
	gang.clear()
	for g in city.GANGS.size():
		if city.GANGS[g]!="" and g!=org.war.start.NEUTRAL:
			gang.add_item("%s   •   %d active   •   %d%% stable" % [city.GANGS[g],org.members(g).size()+int(org.war.ground and g==org.team),org.war.fronts.stability(g)],g)
	gang.select(gang.get_item_index(org.team))
	select_team(gang.selected)
	ledger.text = "\n\n".join(org.events) if org.events.size() else "No changes yet. Promotions, losses and new gangs will appear here."
	ledger.scroll_to_line(0)
	name_field.visible = org.team==0
	found.visible = org.team==0
	found.disabled = org.reason(city.district)!=""
	cancel_confirmation()

func cancel_confirmation():
	confirming = false
	found.text = "   Break away here   "
	var group = org.loyal().slice(0,2)
	var names = []
	for npc in group:
		names.append(npc.title)
	var status = org.reason(city.district)
	if org.team==0:
		guide.text = "Independence    •    %.1f reputation    •    %d/2 followers    %s\n%s" % [org.war.respect,group.size(),", ".join(names),status if status!="" else "Name your gang to claim only block #%d." % (city.district+1)]
	else:
		guide.text = "You lead "+city.GANGS[org.team]+". Use M to find your borders."

func attempt():
	var label = name_field.text.strip_edges()
	if label.is_empty():
		guide.text = "Enter a gang name first."
		return
	for existing in city.GANGS+org.SPLINTERS:
		if label.to_lower()==existing.to_lower():
			guide.text = "Choose a different gang name."
			return
	if not confirming:
		confirming = true
		found.text = "   Confirm split   "
		guide.text += "\nFoundry will become a rival. Confirm to save permanently."
		return
	if org.found(label,city.district):
		name_field.release_focus()
		refresh()
		city.life.say("Founded "+label+" on #%d." % (city.district+1))

func select_team(index):
	var g = gang.get_item_id(index)
	shown = org.members(g)
	for npc in org.war.roster+city.life.pop.archive:
		if npc.team==g and npc.role!="vacant" and not org.active(npc):
			shown.append(npc)
	list.clear()
	if g==org.team:
		list.add_item("You   /   "+org.rank_name())
		list.set_item_custom_fg_color(0,city.COLORS[g])
	for npc in shown:
		var rank = org.RANK[npc.rank] if org.active(npc) else npc.role.capitalize()
		list.add_item(npc.title+"   /   "+rank)
		if not org.active(npc):
			list.set_item_custom_fg_color(list.item_count-1,Color("8b959f"))
		elif npc.role=="crew":
			list.set_item_custom_fg_color(list.item_count-1,city.COLORS[g])
	if list.item_count:
		list.select(0)
		show_member(0)
	else:
		profile.text = "No personnel."

func show_member(index):
	var g = gang.get_selected_id()
	if g==org.team:
		index -= 1
	profile.scroll_to_line(0)
	if index<0:
		profile.text = "You   /   "+org.rank_name()+"\n\n"
		if city.war.ground:
			profile.text += city.war.start.reporting_line(g,org.player_rank,city.war.start.PLAYER)
			profile.text += finances(city.war.start.wallet)+"\nDeliveries, service and trust improve promotion odds.\n\n"
		profile.text += "Reputation per action\nEnemy hit / kill   +%d / +%d\nRival / neutral capture on site   +%d / +%d\nCivilian or ally hit / kill   %d / %d\n" % [org.HIT_REP,org.KILL_REP,org.RIVAL_CAPTURE_REP,org.NEUTRAL_CAPTURE_REP,-org.HIT_REP,org.KILL_PENALTY]
		if city.war.ground:
			profile.text += "Cash delivered   +%.1f per $10\n" % org.REP_PER_TEN
		profile.text += "\n"
		if org.team==0:
			profile.text += "Promotions require an opening one rank above yours. Higher reputation improves your odds.\n\nReach Lieutenant to break away.\n\nUse E to meet a member and G to recruit. Each earns one trust the first time. Winning together also builds trust.\n\nTwo trust earns personal loyalty. Current crew get first choice when you leave."
		else:
			profile.text += "Home block #%d\n\nYour captain and lieutenant are chosen from your followers." % (org.home+1)
		return
	var npc = shown[index]
	profile.text = "%s   /   %s\n%s   •   Home #%d\nAssigned #%d   •   Now %s\n\nLeadership    %d\nAmbition    %d\nGang loyalty    %d\nTrust in you    %d/3\nWins together    %d\n\nFriend    %s\n" % [npc.title,org.RANK[npc.rank],npc.role.capitalize(),npc.home_id+1,npc.block+1,city.war.deployment.location_name(npc),npc.leadership,npc.ambition,npc.loyalty,npc.trust,npc.wins,npc.friend]
	profile.text += "Reputation    %.1f\nFire discipline    %s\n" % [npc.get("reputation",0),"Reckless" if npc.get("reckless",false) else "Cautious"]
	if city.war.ground:
		var start = city.war.start
		var duty = city.war.deployment.bases.get(start.guards[npc.title],"Post")+" guard" if start.guards.has(npc.title) else npc.role.capitalize()
		profile.text += "Duty    "+duty+"\n"
		if org.active(npc):
			profile.text += start.reporting_line(g,npc.rank,npc.title)
		if start.accounts.has(npc.title):
			profile.text += finances(start.accounts[npc.title])
	if npc.grudge!="":
		profile.text += "Remembers losing "+npc.grudge+"\n"
	profile.text += "\n"+"\n\n".join(npc.history)


func finances(b):
	var ledger = city.war.start.ledger
	return "%s   •   Personal $%.2f\nCarrying $%.2f   •   Pending $%.2f\nLast pay $%.2f   •   Lifetime $%.2f\n%d deliveries\n" % [ledger.condition(b),b.wealth/100.0,ledger.carried(b)/100.0,ledger.pending(b)/100.0,b.last/100.0,b.earned/100.0,b.jobs]
