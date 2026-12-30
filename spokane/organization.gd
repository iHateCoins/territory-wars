extends Node

const REP_PER_TEN = 0.5
const HIT_REP = 1
const KILL_REP = 3
const RIVAL_CAPTURE_REP = 25
const NEUTRAL_CAPTURE_REP = 5
const KILL_PENALTY = -KILL_REP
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
var player_rank := 0
var lottery = RandomNumberGenerator.new()

func setup(controller):
	war = controller
	city = war.city
	lottery.seed = city.profile.seed
	for i in war.roster.size():
		var npc = war.roster[i]
		npc.index = i
		npc.rank = 0
		npc.ambition = 25+(i*37+13)%75
		npc.loyalty = 30+(i*29+7)%66
		npc.leadership = 20+(i*43+17)%81
		npc.trust = 0
		npc.wins = 0
		start_reputation(npc)
		npc.history = ["Joined "+city.GANGS[npc.team]+" on #%d." % (npc.block+1)]
		npc.friend = war.roster[(i ^ 1)%war.roster.size()].title
		npc.grudge = ""
	for g in 3:
		fill(g,false)

const RECKLESS_PERCENT = 4

# A null actor denotes the player. Unattributed damage never calls this.
func award(actor,points):
	if actor==null:
		war.respect += points
	else:
		actor.reputation += points
	war.dirty = true

func score_hit(actor,friendly,fatal):
	var points = KILL_REP if fatal else HIT_REP
	award(actor,-points if friendly else points)

func start_reputation(npc):
	npc.reputation = 0.0
	npc.reckless = npc.title.hash()%100<RECKLESS_PERCENT
	npc.erase("sidestep")

func promotion_weight(n):
	var base = 0.5+(n.leadership*3+n.loyalty+n.ambition+n.wins*15)/180.0
	if war.ground:
		var bag = war.start.funds(n)
		base += minf(3,bag.jobs*0.05+bag.service*0.04)+n.trust*0.1
	return base*clampf(1.0+n.reputation/100.0,0.25,2.0)

func record(line,npc=null):
	events.push_front(line)
	if npc!=null:
		npc.history.push_front(line)

func rank_name():
	if team!=0:
		return "Boss"
	return RANK[player_rank]

func active(npc):
	return npc.role not in ["dead","retired","vacant"]

func score(npc):
	return npc.rank*1000+npc.leadership*3+npc.loyalty+npc.ambition+npc.wins*15

func members(g):
	var list = []
	for npc in war.roster:
		if npc.team==g and active(npc):
			list.append(npc)
	list.sort_custom(func(a,b): return score(a)>score(b))
	return list

func openings(rank,count):
	match rank:
		4: return 1
		3: return maxi(1,ceili(count/55.0))
		2: return maxi(1,ceili(count/14.0))
		1:
			if war.ground:
				return maxi(0,roundi((count-1-openings(3,count)-openings(2,count))/3.0))
			return floori(count*0.48)
	return 0

func player_weight():
	if war.ground:
		var bag = war.start.wallet
		return clampf(1.0+war.respect*0.5+minf(15,bag.jobs*0.4+bag.service*0.1)+loyal().size(),0.15,200)
	return clampf(2.0+war.respect*0.65,0.15,200.0)

func fill(g,announce=true,allocation=-1,roster=null):
	if g==war.start.NEUTRAL or g in war.projects.defeated:
		return
	var list = members(g) if roster==null else roster
	var count = allocation if allocation>=0 else list.size()
	if war.ground and g==team:
		count += 1
	if count==0:
		return
	for rank in [4,3,2,1]:
		var slots = openings(rank,count)
		if g==team and (player_rank==rank or (team!=0 and rank==4)):
			slots -= 1
		var eligible = []
		for n in list:
			if n.rank==rank:
				slots -= 1
			elif n.rank<rank and n.role!="training":
				eligible.append(n)
		while slots>0:
			var top = -1
			for n in eligible:
				top = maxi(top,n.rank)
			var can_apply = announce and g==team and team==0 and player_rank==rank-1
			if top<0 and not can_apply:
				break
			var winner = null
			var total = player_weight() if can_apply else 0.0
			for n in eligible:
				if n.rank!=top:
					continue
				var weight = promotion_weight(n)
				total += weight
				if not announce:
					winner = n
					break
				if lottery.randf()*total<weight:
					winner = n
			if winner==null:
				player_rank = rank
				record("You were selected as "+RANK[rank]+" of Foundry.")
				war.life.say("Promoted   •   "+RANK[rank])
			else:
				winner.rank = rank
				eligible.erase(winner)
				var line = winner.title+" became "+RANK[rank]+" of "+city.GANGS[g]+"."
				if announce:
					record(line,winner)
				else:
					winner.history.push_front(line)
			slots -= 1

func recolor(npc):
	npc.body.dress(war.life.models,city.COLORS[npc.team],true,npc.slot)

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
	var survivors = members(npc.team)
	for other in survivors:
		if other.friend==npc.title:
			other.grudge = npc.title
			other.history.push_front("Lost "+npc.title+" on #%d." % (block+1))
	fill(npc.team,true,survivors.size()+1,survivors)
	if was_boss:
		for candidate in survivors:
			if candidate.rank<4 and candidate.ambition>=65 and candidate.loyalty<65:
				candidate.loyalty = maxi(0,candidate.loyalty-20)
				grievances.append(candidate.title)
				record(candidate.title+" was passed over for boss.",candidate)
				break

func won(i):
	for npc in war.squad:
		npc.wins += 1
		bond(npc,"Fought beside you on #%d." % (i+1))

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
	if player_rank<2:
		return "Earn a Lieutenant vacancy. Reputation improves selection odds."
	if loyal().size()<2:
		return "Earn 2 trust with two members. Talk, recruit or win together."
	if war.life.riding!=null or i<0 or city.gang(i)!=0:
		return "Stand on a Foundry block on foot."
	if war.ground and (city.geo.by_block[i].size()<2 or war.deployment.bases.has(i)):
		return "Choose a free block with two buildings."
	if city.owners.count(0)<2:
		return "Foundry must retain a block."
	return ""

func transfer(npc,g,i):
	if war.ground:
		war.start.q.leave_team(war.start.funds(npc),npc.team,npc.body.position)
		war.start.q.release_pay(npc.title)
	npc.team = g
	npc.rank = 1
	npc.loyalty = 80
	npc.anchor = false
	recolor(npc)
	war.patrol(npc,i)
	record(npc.title+" joined "+city.GANGS[g]+".",npc)

func clear_post(i,old):
	var was_hq = war.deployment.bases.get(i)=="HQ"
	war.deployment.changed(i)
	war.projects.captured(i,was_hq)
	if was_hq and war.live_caps:
		war.projects.succeed(old,i)
	if war.live_caps:
		war.life.pop.update_capacity()
	for npc in war.roster:
		if npc.role in ["patrol","training"] and npc.block==i and npc.team==old:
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
	if war.ground:
		war.start.q.leave_team(war.start.wallet,team,city.player.position)
		war.start.q.release_pay("@player")
	team = 3
	player_rank = 4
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
	war.projects.headquarters(i)
	if war.ground:
		war.start.q.open(i)
	apply_colors()
	record("You founded "+label+" on #%d." % (i+1))
	war.save_state()
	return true

func apply_colors():
	city.model.dress(war.life.models,city.COLORS[team],true,0,true)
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
		if war.ground and (city.geo.by_block[i].size()<2 or war.deployment.bases.has(i)):
			continue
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
		war.projects.headquarters(i)
		if war.ground:
			war.start.q.open(i)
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
		people[npc.title] = {"reputation":npc.reputation,"reckless":npc.reckless,"team":npc.team,"rank":npc.rank,"leadership":npc.leadership,"ambition":npc.ambition,"trust":npc.trust,"wins":npc.wins,
			"loyalty":npc.loyalty,"history":npc.history,"grudge":npc.grudge,"met":npc.met,"served":npc.get("served",false)}
	return {"rank":player_rank,"team":team,"home":home,"names":city.GANGS,"people":people,"events":events,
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
	player_rank = int(data.rank)
	for npc in war.roster:
		if not data.people.has(npc.title):
			npc.team = city.gang(npc.block)
			npc.rank = 0
			continue
		var saved = data.people[npc.title]
		npc.reputation = float(saved.get("reputation",0))
		npc.reckless = saved.get("reckless",npc.title.hash()%100<RECKLESS_PERCENT)
		npc.leadership = int(saved.get("leadership",npc.leadership))
		npc.ambition = int(saved.get("ambition",npc.ambition))
		for key in ["team","rank","trust","wins","loyalty"]:
			npc[key] = int(saved[key])
		for key in ["history","grudge","met","served"]:
			npc[key] = saved[key]
	apply_colors()

