extends SceneTree

const Geography = preload("geography.gd")
var failed = false

func verify(value,label):
	print(label,"   ",value)
	failed = failed or not value

func _initialize():
	run.call_deferred()

func run():
	var geo = Geography.new()
	var other = Geography.new()
	verify(geo.buildings==other.buildings and geo.owners==other.owners,"Repeatable geography")
	var eligible = 0
	var id = -1
	for i in geo.buildings.size():
		if geo.buildings[i].block>=0:
			eligible += 1
			if geo.buildings[i].capacity>0:
				id = i
	print("Inside playable blocks: ",eligible)
	var b = geo.buildings[id]
	var original = geo.housing(b.block)
	verify(geo.convert(id,"clubhouse")==b.capacity and geo.housing(b.block)==original-b.capacity,"Individual displacement")
	verify(other.housing(b.block)==original and geo.convert(id,"")==-b.capacity,"Independent reversible conversion")
	var data = {"blocks":[],"roads":[],"buildings":[],"attributes":{}}
	for i in 30:
		var x = i%10*80
		var z = floori(i/10.0)*90
		var links = []
		for step in [-1,1,-10,10]:
			if i+step>=0 and i+step<30 and absi((i+step)%10-i%10)<=1:
				links.append(i+step)
		data.blocks.append({"poly":[[x,z],[x+80,z],[x+80,z+90],[x,z+90]],"c":[x+40,z+45],"name":"Sample","adj":links})
		data.roads.append([[x,z],[x+80,z]])
		data.buildings.append([[x+20,z+20],[x+60,z+20],[x+60,z+70],[x+20,z+70]])
		data.attributes[str(i)] = {"building:levels":3,"building:flats":12,"id":"site-"+str(i)}
	var profile = {"id":"grid","version":1,"name":"Test","seed":31,"size":Vector2(800,270),"data":data}
	var city = preload("downtown.tscn").instantiate()
	city.profile = profile
	city.war.save_path = ""
	root.add_child(city)
	await physics_frame
	verify(city.blocks.size()==30 and city.war.fronts.nav.grid.region.size==Vector2i(401,136),"Independent dimensions and route grid")
	verify(city.geo.buildings[0].floor_area==6000 and city.life.pop.totals[0]==30 and city.geo.buildings[0].id=="site-0","Mapped floor count, flats and ID")
	var names = {}
	for n in city.life.walkers:
		names[n.title] = true
	verify(names.size()==city.life.walkers.size(),"Unique street identities beyond 28 blocks")
	verify(city.owners.has(0) and city.owners.has(1) and city.owners.has(2) and city.gang(city.geo.start_block)==0,"Geographical starts")
	city.chart.show()
	await process_frame
	await process_frame
	city.free()
	quit(1 if failed else 0)
