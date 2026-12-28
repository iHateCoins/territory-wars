extends RefCounted

const STRENGTH = [100,100,80,40,20,10,5]
var city
var last_owners = []
var last_bases = {}
var fields = {}

# One breadth-first walk per source. Enemy lots receive a projection only
# for the first hostile step, and can never carry influence onwards.
static func calculate(blocks,owners,bases,team,preview=-1):
	var points = []
	for i in owners.size():
		points.append({"percent":0,"sources":[]})
	var origins = bases.duplicate()
	if preview>=0 and not origins.has(preview):
		origins[preview] = "Preview"
	for start in origins:
		if owners[start]!=team or origins[start] not in ["HQ","Clubhouse","Preview"]:
			continue
		var distance = {start:0}
		var queue = [start]
		var index = 0
		while index<queue.size():
			var i = queue[index]
			index += 1
			var steps = distance[i]
			var value = STRENGTH[steps]
			var point = points[i]
			point.percent = mini(100,point.percent+value)
			point.sources.append({"block":start,"steps":steps,"value":value})
			if owners[i]!=team or steps+1>=STRENGTH.size():
				continue
			for j in blocks[i].adj:
				if not distance.has(j):
					distance[j] = steps+1
					queue.append(j)
	return points

func coverage(team):
	var bases = city.war.deployment.bases
	if last_owners!=city.owners or last_bases!=bases:
		last_owners = city.owners.duplicate()
		last_bases = bases.duplicate()
		fields.clear()
	if not fields.has(team):
		fields[team] = calculate(city.CITY.blocks,city.owners,bases,team)
	return fields[team]

func reaches(team,i):
	return coverage(team)[i].percent>=5

func forecast(team,preview):
	return calculate(city.CITY.blocks,city.owners,city.war.deployment.bases,team,preview)
