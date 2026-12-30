extends "res://spokane/downtown.gd"

# Run this scene directly. Never load or write the campaign.
const HOME = 15
const RIVAL = 14
static var defending = false
var target_block = HOME if defending else RIVAL
var started = false
var report = Label.new()
var original_owner
var refresh = 0.0

func _ready():
	war.save_path = ""
	seed(5815)
	super()
	var ai = war.fronts
	ai.planning = false
	original_owner = gang(target_block)
	player.position = Vector3(513,0,349.73)
	zoom = 66
	if not defending:
		war.org.player_rank = 4
	else:
		ai.start(RIVAL,HOME,false)
		started = true
	war.get_parent().add_child(report)
	report.mouse_filter = Control.MOUSE_FILTER_IGNORE
	report.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	report.add_theme_font_size_override("font_size",13)
	var background = StyleBoxFlat.new()
	background.bg_color = Color("101a25ed")
	background.border_color = Color("54e2ba")
	background.border_width_bottom = 2
	background.set_content_margin_all(6)
	report.add_theme_stylebox_override("normal",background)
	update_report()

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo and not directory.visible:
		if event.keycode in [KEY_1,KEY_2]:
			defending = event.keycode==KEY_2
			get_tree().reload_current_scene()
			return
	super(event)

func _physics_process(delta):
	super(delta)
	if not started and war.fronts.inside(player.position,RIVAL):
		started = war.fronts.start(HOME,RIVAL,true)==""
	refresh -= delta
	if refresh<=0:
		refresh = 0.15
		update_report()

func update_report():
	report.visible = not (directory.visible or chart.visible or hud.visible)
	var ai = war.fronts
	var state = "Move right across the road to start"
	if ai.battles.has(target_block):
		started = true
		var fight = ai.battles[target_block]
		var inbound = 0
		var inside = 0
		for n in fight.units:
			if n.team!=fight.attack or not ai.standing(n):
				continue
			if ai.inside(n.body.position,target_block):
				inside += 1
			else:
				inbound += 1
		state = "Attackers   %d inbound   /   %d inside" % [inbound,inside]
	elif started:
		state = ("Block changed hands" if gang(target_block)!=original_owner else "Attack repelled") + "   •   %s holds #%d" % [GANGS[gang(target_block)],target_block+1]
	report.text = "DRILL   /   NO SAVE      1  Attack      2  Defend\n"+state
	report.reset_size()
	report.position = Vector2(round((war.size.x-report.size.x)*0.5),68 if war.size.x>=800 else 134)
