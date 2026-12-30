extends RefCounted

const PERIOD = 120
var history = {}
var books = {}
var due = PERIOD
var clubs = {}
var seed = 0
var losses = 0
var spent = 0
var expenses = 0

static func purse():
	return {"kit":preload("inventory.gd").empty(),"goods":0,"cash":0,"earned":0,"batches":[0,0,0,0],"regional":0,"wealth":0,"period":0,"last":0,"jobs":0,"hardship":0,"service":0,"direct":[0,0,0,0]}

func book(g):
	if not books.has(g):
		books[g] = {"gross":0,"sales":0,"made":0,"sold":0,"recruit":0,"soldier":0,"credit":0.0,"welfare":0,"bonus":0,"hired":[]}
		history[g] = []
	return books[g]

static func carried(b):
	return b.cash+roundi(b.batches[1]*0.88+b.batches[2]*0.78+b.batches[3]*0.70+b.regional*0.62)

static func pending(b):
	return roundi(b.cash*0.12+b.batches[1]*0.10+b.batches[2]*0.08+(b.batches[3]+b.regional)*0.07)

static func pay(b,amount,rank=-1):
	b.wealth += amount
	b.earned += amount
	b.period += amount
	if rank>=0:
		b.jobs += 1
		b.direct[rank] += amount

static func clear_drops(b):
	b.erase("drops")
	b.erase("last_drop")
	b.erase("turn_in")

func drop(b):
	clear_drops(b)
	losses += carried(b)
	b.cash = 0
	b.goods = 0
	b.batches.fill(0)
	b.regional = 0

# Wage accrual counts toward the pay period. Cash stays at the counter.
func envelope(s,i,person,b,amount):
	if amount<=0:
		return
	b.earned += amount
	b.period += amount
	s.q.earmark(i,person,amount)

func guard_pay(s,i,amount):
	var names = s.guards.keys().filter(func(id):return s.guards[id]==i)
	if names.is_empty():
		return 0
	for j in names.size():
		envelope(s,i,names[j],s.accounts[names[j]],floori(float(amount)/names.size())+int(j<int(amount)%names.size()))
	return amount

func deposit(s,g,i,gross):
	var unused = roundi(gross*0.08)-guard_pay(s,i,roundi(gross*0.08))
	s.q.shops[i].cut += unused
	clubs[i] = clubs.get(i,0)+gross

func settle(s,g,i,local,regional):
	var gross = local+regional
	var paid = guard_pay(s,i,roundi(gross*0.10))
	var welfare = roundi(gross*0.15)
	s.reserves[g] = s.reserves.get(g,0)+welfare
	s.treasury[g] += roundi(local*0.63+regional*0.55)-welfare-paid

static func condition(b):
	return "Wealthy" if b.wealth>=10000 else "Comfortable" if b.wealth>=1000 else "Struggling" if b.wealth>0 else "Broke"

func distribute(s,hq,pool,needs):
	var total = 0
	for entry in needs:
		total += entry[1]
	var left = mini(pool,total)
	var cost = left
	for entry in needs:
		if total<=0:
			break
		var share = floori(float(left)*entry[1]/total)
		envelope(s,hq,entry[2],entry[0],share)
		left -= share
		total -= entry[1]
	return cost-left

func close_period(s,g):
	var hq = -1
	for i in s.q.shops:
		if s.q.shops[i].team==g and s.war.deployment.bases.get(i)=="HQ":
			hq = i
			break
	if hq<0:
		return
	var row = book(g)
	var people = []
	var totals = [0,0]
	var counts = [0,0]
	var bases = s.war.deployment.bases
	for n in s.war.org.members(g):
		if n.role!="training":
			people.append([s.funds(n),n.rank,bases.get(s.guards.get(n.title,-1),""),n])
	if g==s.war.org.team and g not in s.war.projects.defeated:
		people.append([s.wallet,s.war.org.player_rank,"",null])
	for entry in people:
		for j in 2:
			var wage = entry[0].direct[j]
			if wage>0:
				totals[j] += wage
				counts[j] += 1
	for j in 2:
		if counts[j]:
			row[["recruit","soldier"][j]] = roundi(float(totals[j])/counts[j])
	var pool = int(s.reserves.get(g,0))
	var guards = []
	var idle = []
	for entry in people:
		var b = entry[0]
		if entry[2] in ["HQ","Clubhouse"]:
			var goal = roundi(row.soldier*1.25 if entry[2]=="HQ" else row.recruit*1.10)
			guards.append([b,maxi(0,goal-b.period),entry[3].title])
	row.bonus = distribute(s,hq,floori(pool*0.8),guards)
	for entry in people:
		if entry[1]!=4 and entry[0].period==0:
			idle.append([entry[0],floori(row.recruit*0.6),entry[3].title if entry[3]!=null else "@player"])
	row.welfare = distribute(s,hq,pool-row.bonus,idle)
	s.treasury[g] += pool-row.bonus-row.welfare
	s.reserves[g] = 0
	var poor = 0
	var wealth = 0
	for entry in people:
		var b = entry[0]
		var n = entry[3]
		if n!=null and n.rank!=4:
			var cost = mini(b.wealth,100) if s.q.at_site(hq,g,n.body.position) else 0
			expenses += cost
			b.wealth -= cost
			b.hardship = mini(10,b.hardship+1) if b.wealth==0 else maxi(0,b.hardship-2)
			if b.hardship>=4 and int(b.service)%4==0:
				n.loyalty = maxi(0,n.loyalty-1)
				n.ambition = mini(100,n.ambition+1)
			elif b.wealth>=1000 and int(b.service)%4==0:
				n.loyalty = mini(100,n.loyalty+1)
		poor += int(b.hardship>=4)
		wealth += b.wealth
		b.last = b.period
		b.period = 0
		b.service += 1
		b.direct.fill(0)
	history[g].append([s.treasury[g]/100.0,row.sales/100.0,people.size(),wealth/100.0/maxi(1,people.size()),row.made,row.sold,poor,s.city.owners.count(g)])
	if history[g].size()>120:
		history[g].pop_front()
	row.sales = 0
	row.made = 0
	row.sold = 0
	s.war.dirty = true

func discrepancy(s):
	var delta = seed-losses-spent-expenses
	for row in books.values():
		delta += row.gross
	for amount in s.treasury.values()+s.reserves.values():
		delta -= amount
	for gross in clubs.values():
		delta -= roundi(gross*0.62)
	for b in s.accounts.values()+[s.wallet]:
		delta -= carried(b)+b.wealth+b.get("recovered",0)
	delta -= s.q.held_cash()
	return delta

func pack():
	return {"books":books,"history":history,"due":due,"clubs":clubs,"seed":seed,"losses":losses,"spent":spent,"expenses":expenses}

func restore(data):
	for field in ["books","history","clubs"]:
		get(field).clear()
		for key in data[field]:
			get(field)[int(key)] = data[field][key]
	for field in ["due","seed","losses","spent","expenses"]:
		set(field,int(data[field]))
