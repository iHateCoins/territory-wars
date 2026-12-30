extends RefCounted

# Local -Z is the nose. UV.x selects a finish. Wheel vertices store their
# axle in UV2 and rolling radius in UV.y so all parts use one draw surface.
const SEDAN = 0
const VAN = 1
const LUXURY = 2
const ARMORED = 3
const NAMES = ["Sedan","Van","Luxury","Armored"]
const PAINT = 1
const GLASS = 2
const ALLOY = 3
const HEAD = 4
const TAIL = 5
const MARKER = 6
const BLACK = Color("10151b")
const TRIM = Color("26313c")
const SILVER = Color("b4c1c9")
const ICE = Color("b5f5ff")
const RED = Color("ff2335")
const GOLD = Color("ffac31")
const X = Vector3.RIGHT
const Y = Vector3.UP
const Z = Vector3.BACK
const AXLE = 1.36
const RADII = [0.343,0.365,0.339,0.391]
var st = SurfaceTool.new()
var kind
var color
var belt
var radius
var axle = Vector2.ZERO

func face(a,b,c,d,outward,tint,finish=0):
	st.set_color(tint)
	st.set_uv(Vector2(finish,radius if axle!=Vector2.ZERO else 0.0))
	st.set_uv2(axle)
	for tri in [[a,b,c],[a,c,d]]:
		var n = (tri[2]-tri[0]).cross(tri[1]-tri[0])
		if n.length_squared()<0.000000000001: continue
		if n.dot(outward)<0:
			tri.reverse()
			n = -n
		st.set_normal(n.normalized())
		for p in tri:
			st.add_vertex(p)

func block(p,size,tint,finish=0,rot=Basis.IDENTITY):
	for i in 3:
		var u = rot[(i+1)%3]*size[(i+1)%3]*0.5
		var v = rot[(i+2)%3]*size[(i+2)%3]*0.5
		for s in [-1,1]:
			var normal = rot[i]*s
			var mid = p+normal*size[i]*0.5
			face(mid-u-v,mid+u-v,mid+u+v,mid-u+v,normal,tint,finish)

func build(model,paint):
	kind = model
	radius = RADII[kind]
	belt = [0.847,0.931,0.837,1.026][kind]
	color = paint.lerp(Color("29323b"),0.79) if kind==ARMORED else paint
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	shell()
	cabin()
	ends()
	extras()
	for s in [-1,1]:
		for e in [-1,1]:
			wheel(s,e)
	st.index()
	var mesh = st.commit()
	var mat = ShaderMaterial.new()
	mat.shader = preload("motor.gdshader")
	mesh.surface_set_material(0,mat)
	return mesh

# Each station defines length, half-width, shoulder height and hood crown.
func shell():
	var nose = [0.69,0.83,0.58,0.89][kind]
	var stations = [[-2.14,0.777,nose,0.026],[-1.97,0.906,nose+0.055,0.035],
		[-1.81,0.932,belt-0.048,0.039],[-1.0,0.932,belt,0.051],
		[0.91,0.932,belt,0.051],[1.81,0.932,belt+0.014,0.047],
		[2.01,0.893,belt-0.026,0.037],[2.14,0.779,belt-0.091,0.026]]
	var prev = []
	for row in stations:
		var z = row[0]
		var w = row[1]
		var h = row[2]
		var top = h+row[3]
		var ring = []
		for s in [-1,1]:
			var edge = [Vector3(s*w,0.19,z),Vector3(s*w,0.53,z),
				Vector3(s*w,h-0.068,z),Vector3(s*(w-0.074),h+0.009,z),Vector3(s*(w-0.22),top,z)]
			if s==-1: edge.reverse()
			ring.append_array(edge)
		# Bridge the hood and deck, leaving the wheel openings below.
		if not prev.is_empty():
			for j in [0,1,7,8]:
				var n = Y+X*(-1 if j<4 else 1)
				face(prev[j],prev[j+1],ring[j+1],ring[j],n,color,PAINT)
			face(prev[0],prev[9],ring[9],ring[0],Y,color,PAINT)
			if z>1.81 or z<=-1.81:
				for j in [2,3,5,6]:
					face(prev[j],prev[j+1],ring[j+1],ring[j],X*(-1 if j<4 else 1),color,PAINT)
		if absf(z)>2.13:
			for j in 4:
				face(ring[j],ring[j+1],ring[8-j],ring[9-j],Z*z,color if j<3 else TRIM,PAINT)
		prev = ring
	block(Vector3(0,0.429,0),Vector3(1.41,0.52,4.21),BLACK)
	for s in [-1,1]:
		var last = Vector3(s*0.932,0.19,-1.81)
		for e in [-1,1]:
			var arc = radius+0.021
			for j in 13:
				var angle = lerpf(-0.58,PI+0.58,j/12.0)
				var p = Vector3(s*0.932,radius+0.04+sin(angle)*arc,e*AXLE-cos(angle)*arc)
				var high = Vector3(p.x,belt-0.068+minf(p.z+1.0,0.0)*0.0593+maxf(p.z-0.91,0.0)*0.01556,p.z)
				var old = Vector3(last.x,belt-0.068+minf(last.z+1.0,0.0)*0.0593+maxf(last.z-0.91,0.0)*0.01556,last.z)
				face(last,p,high,old,X*s,color,PAINT)
				if j>0:
					if kind==ARMORED:
						var out = X*s*0.065
						var rise = Y*0.101
						face(last+out,p+out,p+out+rise,last+out+rise,X*s,TRIM)
						face(last+out+rise,p+out+rise,p+rise,last+rise,Y,Color("54616a"),ALLOY)
					var shift = X*s*0.016
					face(last+shift,p+shift,p+shift+Y*0.036,last+shift+Y*0.036,X*s,TRIM if kind!=LUXURY else SILVER,ALLOY)
					face(last,p,p-X*s*0.21,last-X*s*0.21,Y,BLACK)
				last = p
		face(last,Vector3(last.x,0.19,1.81),Vector3(last.x,belt-0.054,1.81),Vector3(last.x,belt-0.054,last.z),X*s,color,PAINT)
		block(Vector3(s*0.919,0.238,0),Vector3(0.079,0.127,1.86),TRIM)
		block(Vector3(s*0.939,0.334,0),Vector3(0.028,0.029,1.81),SILVER if kind==LUXURY else color,ALLOY)
		for z in [-0.88,0.078,0.89]:
			block(Vector3(s*0.932,0.58,z),Vector3(0.009,belt-0.33,0.014),BLACK)
		for z in [-0.07,0.736]:
			block(Vector3(s*0.944,belt-0.158,z),Vector3(0.024,0.04,0.163),SILVER if kind==LUXURY else TRIM,ALLOY)

func cabin():
	# Front and rear glass slopes, roof height and taper distinguish the four classes.
	var spec = [[-1.01,-0.377,0.708,1.456,1.414,0.666],[-1.51,-0.998,1.877,2.073,1.924,0.789],
		[-1.16,-0.276,0.458,1.655,1.267,0.636],[-1.14,-0.647,1.485,1.896,1.667,0.726]][kind]
	var bottom = belt+0.013
	# Close the gap over the tapered hood and tail below the glass.
	block(Vector3(0,bottom-0.064,(spec[0]+spec[3])*0.5),Vector3(1.708,0.131,spec[3]-spec[0]),color,PAINT)
	var roof = spec[4]
	var width = spec[5]
	var glass = Color("244253") if kind!=ARMORED else Color("233036")
	for s in [-1,1]:
		var a = Vector3(s*0.856,bottom,spec[0])
		var b = Vector3(s*width,roof,spec[1])
		var c = Vector3(s*width,roof,spec[2])
		var d = Vector3(s*0.856,bottom,spec[3])
		var rear = 0.44 if kind==VAN else (0.78 if kind==ARMORED else 0.9)
		var front = 0.047
		var bl = a.lerp(d,front)
		var tl = b.lerp(c,front)
		var br = a.lerp(d,rear)
		var tr = b.lerp(c,rear)
		face(a,b,tl,bl,X*s,color,PAINT)
		face(br,tr,c,d,X*s,color,PAINT)
		var sill = 0.27 if kind==ARMORED else 0.1
		face(bl,bl.lerp(tl,sill),br.lerp(tr,sill),br,X*s,color,PAINT)
		face(bl.lerp(tl,sill),tl,tr,br.lerp(tr,sill),X*s,glass,GLASS)
		var center = 0.402 if kind==VAN else (0.59 if kind==LUXURY else 0.47)
		var shift = X*s*0.019
		face(a.lerp(d,center-0.025)+shift,b.lerp(c,center-0.032)+shift,b.lerp(c,center+0.032)+shift,a.lerp(d,center+0.025)+shift,X*s,TRIM)
		block(Vector3(s*0.904,bottom+0.119,spec[0]+0.25),Vector3(0.18,0.103,0.212),TRIM)
		block(Vector3(s*0.924,bottom+0.164,spec[0]+0.25),Vector3(0.151,0.049,0.201),color,PAINT)
		block(Vector3(s*0.855,bottom+0.012,(a.z+d.z)/2),Vector3(0.025,0.038,d.z-a.z),SILVER if kind==LUXURY else TRIM,ALLOY)
		face(b,c,c-X*s*0.075+Y*0.043,b-X*s*0.075+Y*0.043,Y,color,PAINT)
		if kind==VAN:
			for k in 3:
				block(Vector3(s*(0.849-k*0.007),1.107+k*0.108,1.38),Vector3(0.022,0.044,0.79),TRIM)
	for end in 2:
		var lower = Vector3(0,bottom,spec[0 if end==0 else 3])
		var upper = Vector3(0,roof,spec[1 if end==0 else 2])
		var n = Z*(end*2-1)+Y*0.52
		var u = X*0.856
		var v = X*width
		for s in [-1,1]:
			face(lower+u*s,upper+v*s,upper+(v-X*0.065)*s,lower+(u-X*0.062)*s,n,color,PAINT)
		u -= X*0.062
		v -= X*0.065
		var solid = end==1 and kind==VAN
		face(lower-u,upper-v,upper+v,lower+u,n,color if solid else glass,PAINT if solid else GLASS)
		var cap = X*(width-0.075)+Y*0.043
		face(upper-X*width,upper+X*width,upper+cap,upper+Y*0.043-X*(width-0.075),n,color,PAINT)
	var mid = Vector3(0,roof+0.043,(spec[1]+spec[2])*0.5)
	var length = spec[2]-spec[1]
	if kind==LUXURY:
		block(mid-Y*0.026,Vector3(width*2-0.15,0.052,length),Color("183143"),GLASS)
		for s in [-1,1]:
			block(mid+X*s*(width-0.081),Vector3(0.038,0.027,length),SILVER,ALLOY)
	else:
		block(mid-Y*0.026,Vector3(width*2-0.15,0.052,length),color,PAINT)
	if kind==SEDAN:
		block(mid+Y*0.008,Vector3(width*1.49,0.014,length*0.51),glass,GLASS)
	elif kind==VAN:
		for i in range(-3,4):
			block(mid+X*i*0.175+Y*0.009,Vector3(0.05,0.022,2.53),color,PAINT)
		for s in [-1,1]:
			block(mid+X*s*0.679+Y*0.046,Vector3(0.05,0.094,2.82),TRIM)
			block(mid+Z*s*0.936+Y*0.103,Vector3(1.44,0.056,0.074),SILVER,ALLOY)
	elif kind==ARMORED:
		block(mid+Y*0.04,Vector3(1.03,0.085,1.24),TRIM)
		for k in range(-3,4):
			block(mid+Y*0.094+Z*k*0.15,Vector3(0.924,0.062,0.074),color,PAINT)

func ends():
	var h = [0.61,0.737,0.516,0.792][kind]
	var tail = belt-0.161
	for s in [-1,1]:
		block(Vector3(0,0.251,s*2.083),Vector3(1.768,0.164,0.2),TRIM)
		block(Vector3(0,0.195,s*2.109),Vector3(1.781,0.064,0.15),BLACK)
		block(Vector3(0,0.386,s*2.15),Vector3(0.39,0.109,0.025),SILVER,ALLOY)
	block(Vector3(0,h,-2.143),Vector3(1.568,0.149,0.042),BLACK)
	block(Vector3(0,tail,2.14),Vector3(1.572,0.161,0.046),BLACK)
	if kind==LUXURY:
		for y in [-0.044,0.044]:
			block(Vector3(0,tail+y,2.169),Vector3(1.52,0.023,0.016),RED,TAIL)
	else:
		block(Vector3(0,tail+0.01,2.169),Vector3(1.477,0.028,0.016),RED,TAIL)
	for s in [-1,1]:
		var p = Vector3(s*0.57,h,-2.17)
		block(p,Vector3(0.407,0.047,0.023),ICE,HEAD)
		block(p+Vector3(s*0.147,-0.046,0),Vector3(0.109,0.033,0.019),GOLD,MARKER)
		if kind!=LUXURY:
			for i in 3:
				block(Vector3(s*(0.49+i*0.105),tail,2.18),Vector3(0.061,0.119,0.016),RED,TAIL)
		# Swept corner lenses remain visible from the overhead camera.
		for e in [-1,1]:
			var lens = Vector3(s*0.815,h if e<0 else tail,e*2.076)
			block(lens,Vector3(0.072,0.084,0.186),ICE if e<0 else RED,HEAD if e<0 else TAIL,Basis(Y,-s*e*0.65))
		if kind!=VAN:
			block(Vector3(s*0.65,0.248,2.166),Vector3(0.263,0.093,0.044),SILVER,ALLOY)
			block(Vector3(s*0.65,0.248,2.192),Vector3(0.213,0.053,0.012),BLACK)
	for k in 4:
		block(Vector3((k-1.5)*0.103,h,-2.172),Vector3(0.061,0.056,0.021),SILVER,ALLOY)

func extras():
	if kind==SEDAN:
		block(Vector3(0,belt+0.043,1.981),Vector3(1.615,0.065,0.121),BLACK)
		for s in [-1,1]:
			block(Vector3(s*0.544,belt+0.042,-1.41),Vector3(0.076,0.033,0.52),TRIM,0,Basis(X,-0.058))
	elif kind==VAN:
		block(Vector3(0,1.339,2.008),Vector3(0.034,1.123,0.029),TRIM,0,Basis(X,-0.177))
		for s in [-1,1]:
			block(Vector3(s*0.685,1.272,2.015),Vector3(0.113,0.5,0.048),BLACK,0,Basis(X,-0.19))
			block(Vector3(s*0.685,1.267,2.043),Vector3(0.065,0.422,0.027),RED,TAIL,Basis(X,-0.19))
			block(Vector3(s*0.945,0.574,0.426),Vector3(0.039,0.071,1.372),TRIM)
	elif kind==LUXURY:
		for s in [-1,1]:
			block(Vector3(s*0.884,0.57,-1.967),Vector3(0.047,0.037,0.284),ICE,HEAD,Basis(Y,s*0.22))
			block(Vector3(s*0.635,0.576,2.165),Vector3(0.4,0.029,0.022),RED,TAIL)
		block(Vector3(0,belt+0.058,1.933),Vector3(1.651,0.046,0.142),color,PAINT)
		block(Vector3(0,belt+0.044,2.008),Vector3(1.22,0.022,0.017),RED,TAIL)
		for s in [-1,1]:
			for j in 4:
				block(Vector3(s*0.575,belt+0.036,-1.261-j*0.087),Vector3(0.195,0.033,0.041),BLACK)
	else:
		for s in [-1,1]:
			for j in 2:
				block(Vector3(s*0.945,0.676,-0.423+j*0.867),Vector3(0.075,0.512,0.792),color.darkened(0.21),PAINT)
				block(Vector3(s*0.987,0.677,-0.423+j*0.867),Vector3(0.023,0.063,0.763),TRIM)
			block(Vector3(s*0.293,0.53,-2.177),Vector3(0.096,0.633,0.076),TRIM)
		for s in [-1,1]:
			for z in [-0.65,0.38]:
				block(Vector3(s*0.99,0.777,z),Vector3(0.024,0.048,0.184),GOLD,MARKER)
		block(Vector3(0,0.518,-2.196),Vector3(1.732,0.107,0.07),TRIM)
		for j in 5:
			block(Vector3(0,belt+0.039,-1.26-j*0.105),Vector3(0.917,0.062,0.072),TRIM)
		block(Vector3(0,1.667,-0.674),Vector3(1.24,0.082,0.106),BLACK)
		for j in range(-4,5):
			block(Vector3(j*0.123,1.675,-0.734),Vector3(0.085,0.045,0.036),GOLD,MARKER)

func wheel(s,e):
	var center = Vector3(s*0.853,radius+0.04,e*AXLE)
	axle = Vector2(center.x,center.z)
	var side = X*s
	var rim = radius*(0.56 if kind==ARMORED else 0.685)
	var chrome = SILVER if kind!=ARMORED else Color("667282")
	var hub = center+side*0.121
	for j in 20:
		var a = Y.rotated(X,TAU*j/20)
		var b = Y.rotated(X,TAU*(j+1)/20)
		var u = center+a*radius
		var v = center+b*radius
		face(u-side*0.12,u+side*0.106,v+side*0.106,v-side*0.12,a+b,BLACK)
		face(u+side*0.106,v+side*0.106,hub+b*rim,hub+a*rim,side,Color("202126"))
		face(hub+a*rim,hub+b*rim,hub+b*(rim-0.024),hub+a*(rim-0.024),side,chrome,ALLOY)
		face(hub,hub+a*(rim-0.024),hub+b*(rim-0.024),hub,side,TRIM)
		if j%4==0 or (kind==LUXURY and j%4==1):
			var tip = hub+side*0.007
			face(tip+a*0.043,tip+a*rim,tip+b*rim,tip+b*0.043,side,chrome,ALLOY)
	block(hub+side*0.006,Vector3(0.019,0.104,0.104),color,PAINT)
	axle = Vector2.ZERO
