extends Node

const RANK = ["Recruit","Soldier","Lieutenant","Captain","Boss"]
const SPLINTERS = ["Railyard","North Bank","Cinder"]
var war
var city
var team := 0
var home := -1
var events := []
var conflicts := 0
var grievances := []
var next_split := 0
var locals := []

func setup(controller):
	war = controller
	city = war.city
	for i in war.roster.size():
		var npc = war.roster[i]
		npc.rank = 0 if i%3==0 else 1
		npc.ambition = 25+(i*37+13)%75
		npc.loyalty = 30+(i*29+7)%66
		npc.leadership = 20+(i*43+17)%81
		npc.trust = 0
		npc.wins = 0
		npc.history = ["Joined "+city.GANGS[npc.team]+" on #%d." % (npc.block+1)]
		npc.friend = war.roster[i ^ 1].title
		npc.grudge = ""
	for g in 3:
		fill(g,false)

func record(line,npc=null):
	events.push_front(line)
	if npc!=null:
		npc.history.push_front(line)

func rank_name():
	if team!=0:
		return "Boss"
	return RANK[mini(3,int(war.respect/10.0))]

func active(npc):
	return npc.role!="dead" and npc.role!="retired"

func score(npc):
	return npc.rank*1000+npc.leadership*3+npc.loyalty+npc.ambition+npc.wins*15

func members(g):
	var list = []
	for npc in war.roster:
		if npc.team==g and active(npc):
			list.append(npc)
	list.sort_custom(func(a,b): return score(a)>score(b))
	return list

func fill(g,announce=true):
	var list = members(g)
	for rank in [4,3,2]:
		if g==team and team!=0 and rank==4:
			continue
		var slots = 2 if rank==2 and list.size()>=6 else 1
		for npc in list:
			if npc.rank==rank:
				slots -= 1
		for npc in list:
			if slots<=0:
				break
			if npc.rank<rank:
				npc.rank = rank
				var line = npc.title+" became "+RANK[rank]+" of "+city.GANGS[g]+"."
				if announce:
					record(line,npc)
				else:
					npc.history.push_front(line)
				slots -= 1

func recolor(npc):
	npc.body.mesh = war.life.appearance_mesh(false,city.COLORS[npc.team],true)

func bond(npc,reason):
	if npc.trust<3:
		npc.trust += 1
		npc.history.push_front(reason+"   Trust %d/3" % npc.trust)

func talk(npc):
	if npc.team==team:
		if not npc.met:
			bond(npc,"Met you on patrol.")
		return ("Back again. " if npc.met else "Good to meet you. ")+RANK[npc.rank]+"   •   Trust %d/3" % npc.trust
	if npc.grudge!="":
		return "I remember what happened to "+npc.grudge+"."
	return "You're on "+city.GANGS[npc.team]+" turf."

func recruited(npc):
	if not npc.get("served",false):
		npc.served = true
		bond(npc,"Joined your crew.")

func death(npc,block):
	var was_boss = npc.rank==4
	record(npc.title+" fell on #%d." % (block+1),npc)
	for other in members(npc.team):
		if other.friend==npc.title:
			other.grudge = npc.title
			other.history.push_front("Lost "+npc.title+" on #%d." % (block+1))
	fill(npc.team)
	if was_boss:
		for candidate in members(npc.team):
			if candidate.rank<4 and candidate.ambition>=65 and candidate.loyalty<65:
				candidate.loyalty = maxi(0,candidate.loyalty-20)
				grievances.append(candidate.title)
				record(candidate.title+" was passed over for boss.",candidate)
				break

# Convert a real civilian slot, preserving the size of the street population.
func local_recruit(i,restoring=false,g=-1):
	if i in locals:
		return
	var npc = war.life.walkers[i*6+5]
	locals.append(i)
	npc.member = true
	npc.title = war.life.NAMES[i]+" Reed"
	npc.team = team if g<0 else g
	npc.role = "patrol"
	npc.rank = 0
	npc.hp = 60.0
	npc.timer = 0.0
	npc.ambition = 25+(i*31)%75
	npc.leadership = 30+(i*19)%70
	npc.loyalty = 55+(i*11)%46
	npc.trust = 0
	npc.met = false
	npc.wins = 0
	npc.history = []
	npc.friend = "You" if npc.team==team else city.GANGS[npc.team]
	npc.grudge = ""
	war.roster.append(npc)
	recolor(npc)
	if not restoring:
		record(npc.title+" joined from block #%d." % (i+1),npc)
		fill(npc.team)

func won(i):
	for npc in war.squad:
		npc.wins += 1
		bond(npc,"Fought beside you on #%d." % (i+1))
		if npc.rank==0:
			npc.rank = 1
			record(npc.title+" earned Soldier.",npc)
	var old = rank_name()
	war.respect += 10
	if old!=rank_name():
		record("You earned "+rank_name()+" in "+city.GANGS[team]+".")

func loyal():
	var list = []
	for npc in members(team):
		if npc.trust>=2 and npc.role in ["crew","patrol"] and npc.down<=0:
			list.append(npc)
	list.sort_custom(func(a,b):
		var sa = (10 if a.role=="crew" else 0)+a.trust
		var sb = (10 if b.role=="crew" else 0)+b.trust
		return sa>sb)
	return list

func reason(i):
	if team!=0:
		return "You lead "+city.GANGS[team]+"."
	if war.fronts.local_fight():
		return "Resolve the current conflict first."
	if war.respect<20:
		return "Reach Lieutenant at 20 respect."
	if loyal().size()<2:
		return "Earn 2 trust with two members. Talk, recruit or win together."
	if war.life.riding!=null or i<0 or city.gang(i)!=0:
		return "Stand on a Foundry block on foot."
	if city.owners.count(0)<2:
		return "Foundry must retain a block."
	return ""

func transfer(npc,g,i):
	npc.team = g
	npc.rank = 1
	npc.loyalty = 80
	npc.anchor = false
	recolor(npc)
	war.patrol(npc,i)
	record(npc.title+" joined "+city.GANGS[g]+".",npc)

func clear_post(i,old):
	for npc in war.roster:
		if npc.role=="patrol" and npc.block==i and npc.team==old:
			war.relocate(npc)
	fill(old)

func found(label,i):
	label = label.strip_edges().left(16)
	if reason(i)!="" or label.is_empty() or i!=city.district:
		return false
	for existing in city.GANGS+SPLINTERS:
		if label.to_lower()==existing.to_lower():
			return false
	var group = loyal().slice(0,2)
	for npc in war.squad:
		war.patrol(npc,npc.block)
	war.squad.clear()
	team = 3
	home = i
	city.GANGS[team] = label
	city.owners[i] = team
	for npc in group:
		transfer(npc,team,i)
		npc.role = "crew"
		npc.body.position = city.player.position+Vector3(2+war.squad.size(),0,0)
		war.squad.append(npc)
	clear_post(i,0)
	fill(team)
	war.trail.clear()
	apply_colors()
	record("You founded "+label+" on #%d." % (i+1))
	war.save_state()
	return true

func apply_colors():
	city.model.get_child(0).mesh.material.albedo_color = city.COLORS[team]
	for npc in war.roster:
		recolor(npc)

func split():
	if next_split>=SPLINTERS.size():
		return
	for npc in war.roster:
		if npc.title not in grievances or npc.role!="patrol" or npc.rank==4 or npc.team==team:
			continue
		var old = npc.team
		var i = npc.block
		if city.gang(i)!=old or city.owners.count(old)<3 or members(old).size()<4:
			continue
		var g = 4+next_split
		next_split += 1
		city.GANGS[g] = SPLINTERS[g-4]
		city.owners[i] = g
		transfer(npc,g,i)
		grievances.erase(npc.title)
		for ally in members(old):
			if ally.title==npc.friend and ally.rank<4 and ally.role=="patrol":
				transfer(ally,g,i)
				break
		clear_post(i,old)
		fill(g)
		record(npc.title+" broke away from "+city.GANGS[old]+" with #%d." % (i+1),npc)
		return

func completed():
	for g in city.GANGS.size():
		if city.GANGS[g]!="":
			fill(g)
	conflicts += 1
	split()
	if team!=0 and (home<0 or city.gang(home)!=team):
		home = city.owners.find(team)

func pack():
	var people = {}
	for npc in war.roster:
		people[npc.title] = {"team":npc.team,"rank":npc.rank,"trust":npc.trust,"wins":npc.wins,
			"loyalty":npc.loyalty,"history":npc.history,"grudge":npc.grudge,"met":npc.met,"served":npc.get("served",false)}
	return {"locals":locals,"team":team,"home":home,"names":city.GANGS,"people":people,"events":events,
		"conflicts":conflicts,"grievances":grievances,"next_split":next_split}

func unpack(data):
	if data.is_empty():
		return
	team = int(data.team)
	home = int(data.home)
	city.GANGS = data.names
	events = data.events
	conflicts = int(data.conflicts)
	grievances = data.grievances
	next_split = int(data.next_split)
	for i in data.get("locals",[]):
		local_recruit(int(i),true)
	for npc in war.roster:
		var saved = data.people[npc.title]
		for key in ["team","rank","trust","wins","loyalty"]:
			npc[key] = int(saved[key])
		for key in ["history","grudge","met","served"]:
			npc[key] = saved[key]
	apply_colors()
