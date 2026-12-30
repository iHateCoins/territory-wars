extends RefCounted

# Bind coordinates in metres, facing -Z. The indices also identify the
# control points used by the gait and by the six-body impact rig.
const NAMES = ["Hips","Chest","Head","LeftThigh","LeftShin","LeftFoot",
	"RightThigh","RightShin","RightFoot","LeftSleeve","LeftForearm","LeftHand",
	"RightSleeve","RightForearm","RightHand","Sidearm"]
const PARENT = [-1,0,1,0,3,4,0,6,7,1,9,10,1,12,13,1]
const REST = [Vector3(0,1.02,0),Vector3(0,1.13,0),Vector3(0,1.66,0),
	Vector3(-0.132,1.02,0),Vector3(-0.132,0.595,0),Vector3(-0.132,0.185,0),
	Vector3(0.132,1.02,0),Vector3(0.132,0.595,0),Vector3(0.132,0.185,0),
	Vector3(-0.276,1.51,0),Vector3(-0.276,1.19,0),Vector3(-0.276,0.91,0),
	Vector3(0.276,1.51,0),Vector3(0.276,1.19,0),Vector3(0.276,0.91,0),
	Vector3(0.075,1.45,-0.57)]
const INK = Color("19202b")
const RUBBER = Color("131920")
const STEEL = Color("43525d")
const SKINS = [Color("a96542"),Color("dd9969"),Color("714632"),Color("e6ae88"),Color("ba7855")]
const HAIR = [Color("302629"),Color("522f23"),Color("1c1a21"),Color("966239"),Color("523929")]
var st = SurfaceTool.new()

func weight(bone,other=-1,amount=0.0):
	st.set_bones(PackedInt32Array([bone,maxi(0,other),0,0]))
	st.set_weights(PackedFloat32Array([1.0-amount,amount,0.0,0.0]))

# Cross sections are [height, half width, half depth, forward offset].
# Blend only the sections crossing a joint so rigid details keep their shape.
func loft(bone,x,rows,color,n=10,blend=-1):
	var prev = []
	for j in rows.size():
		var r = rows[j]
		var ring = []
		var a = rows[maxi(0,j-1)]
		var b = rows[mini(rows.size()-1,j+1)]
		var dy = maxf(0.001,b[0]-a[0])
		for i in n:
			var angle = TAU*i/n
			var u = sin(angle)
			var v = -cos(angle)
			var normal = Vector3(u*r[2],0,v*r[1])
			normal.y = -normal.dot(Vector3((b[1]-a[1])*u,0,(b[2]-a[2])*v+b[3]-a[3]))/dy
			ring.append([Vector3(x+u*r[1],r[0],r[3]+v*r[2]),normal.normalized(),r[4] if r.size()>4 else 0.0])
		st.set_color(color)
		if j>0:
			for i in n:
				for vertex in [prev[i-1],prev[i],ring[i],ring[i],ring[i-1],prev[i-1]]:
					weight(bone,blend,vertex[2])
					st.set_normal(vertex[1])
					st.add_vertex(vertex[0])
		if j==0 or j==rows.size()-1:
			weight(bone,blend,ring[0][2])
			st.set_normal(Vector3.DOWN if j==0 else Vector3.UP)
			for i in range(1,n-1):
				st.add_vertex(ring[0][0])
				st.add_vertex(ring[i if j!=0 else i+1][0])
				st.add_vertex(ring[i+1 if j!=0 else i][0])
		prev = ring

func detail(bone,p,size,tint,angle=0.0):
	var rot = Basis(Vector3.BACK,angle)
	weight(bone)
	st.set_color(tint)
	for axis in 3:
		var u = Vector3.ZERO
		var v = Vector3.ZERO
		var z = Vector3.ZERO
		u[(axis+1)%3] = size[(axis+1)%3]*0.5
		v[(axis+2)%3] = size[(axis+2)%3]*0.5
		z[axis] = size[axis]*0.5
		for s in [-1,1]:
			st.set_normal(rot*z.normalized()*s)
			for off in [-u-v*s,-u+v*s,u+v*s,u+v*s,u-v*s,-u-v*s]:
				st.add_vertex(p+rot*(z*s+off))

func make(paint,armed,style,hero):
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skin = SKINS[style%5]
	var pants = [Color("29364b"),Color("353944"),Color("454846"),Color("263246")][style%4]
	var jacket = paint.darkened(0.10)
	var accent = paint.lightened(0.2)
	var cap = Color("ffca42") if hero else paint
	var slim = style%2==1
	var width = 0.248 if slim else 0.277
	loft(0,0,[[0.92,0.185,0.133,0.02],[1.02,0.222,0.169,0.018],[1.14,0.192,0.144,0]],pants)
	loft(0,0,[[1.06,0.22,0.176,0],[1.13,0.217,0.169,0]],RUBBER)
	detail(0,Vector3(0,1.09,-0.169),Vector3(0.107,0.061,0.029),STEEL)
	loft(1,0,[[1.106,0.222,0.17,0,0.6],[1.17,0.231,0.179,0,0.24],[1.24,0.212,0.166,0],[1.43,width,0.201,-0.01],[1.53,width+0.01,0.175,0],[1.612,0.164,0.135,0]],jacket,12,0)
	loft(1,0,[[1.55,0.16,0.154,0.03],[1.655,0.18,0.169,0.044],[1.68,0.15,0.145,0.035]],paint.darkened(0.32))
	loft(2,0,[[1.59,0.084,0.095,0],[1.74,0.091,0.095,-0.012]],skin)
	loft(2,0,[[1.675,0.071,0.075,-0.064],[1.72,0.108,0.117,-0.035],[1.81,0.132,0.143,-0.022],[1.92,0.126,0.139,-0.01],[1.984,0.075,0.093,0]],skin,12)
	loft(2,0,[[1.78,0.027,0.03,-0.162],[1.841,0.012,0.016,-0.156]],skin,6)
	for s in [-1,1]:
		detail(2,Vector3(s*0.055,1.821,-0.156),Vector3(0.037,0.011,0.01),INK)
		loft(2,s*0.126,[[1.754,0.016,0.021,-0.005],[1.828,0.022,0.027,-0.005]],skin,6)
	if armed or style%4==0:
		loft(2,0,[[1.845,0.146,0.161,-0.013],[1.944,0.145,0.158,-0.01],[2.005,0.106,0.114,-0.01],[2.025,0.038,0.048,-0.01]],cap,12)
		loft(2,0,[[1.856,0.143,0.113,-0.163],[1.88,0.144,0.114,-0.163]],cap.darkened(0.1),12)
		detail(2,Vector3(0,2.024,-0.012),Vector3(0.035,0.01,0.08),accent)
		if armed:
			detail(2,Vector3(0,1.819,-0.171),Vector3(0.226,0.062,0.04),INK)
			detail(2,Vector3(0,1.832,-0.193),Vector3(0.19,0.014,0.008),accent)
			loft(2,0,[[1.66,0.096,0.128,-0.042],[1.76,0.13,0.151,-0.032],[1.79,0.129,0.145,-0.025]],INK)
	else:
		var hair = HAIR[style%5]
		detail(2,Vector3(0,1.728,-0.152),Vector3(0.054,0.008,0.009),skin.darkened(0.38))
		for side in [-1,1]:
			detail(2,Vector3(side*0.054,1.843,-0.156),Vector3(0.061,0.011,0.014),hair)
			loft(2,side*0.109,[[1.778,0.018,0.034,-0.054],[1.865,0.031,0.065,-0.041]],hair,6)
		loft(2,0,[[1.825,0.14,0.136,0.017],[1.92,0.156,0.169,0],[2.003,0.116,0.137,0.012],[2.026,0.044,0.068,0.01]],hair)
		if slim:
			loft(2,0,[[1.647,0.072,0.068,0.166],[1.85,0.098,0.102,0.149],[1.97,0.055,0.063,0.13]],hair)
	if armed:
		detail(1,Vector3(0,1.378,0.166),Vector3(0.355,0.34,0.097),INK)
		detail(1,Vector3(0,1.393,0.219),Vector3(0.261,0.054,0.014),accent)
		detail(1,Vector3(0,1.359,-0.179),Vector3(0.345,0.261,0.076),INK)
		for i in [-1,0,1]:
			detail(1,Vector3(i*0.109,1.323,-0.225),Vector3(0.093,0.137,0.045),STEEL)
		var grip = REST[15]
		detail(15,grip,Vector3(0.084,0.19,0.088),RUBBER)
		detail(15,grip+Vector3(0,0.103,-0.097),Vector3(0.088,0.087,0.345),INK)
		detail(15,grip+Vector3(0,0.15,-0.105),Vector3(0.061,0.012,0.268),STEEL)
		detail(15,grip+Vector3(0,0.16,-0.232),Vector3(0.03,0.015,0.033),cap)
	else:
		detail(1,Vector3(0,1.389,-0.175),Vector3(0.057,0.361,0.071),pants)
		for side in [-1,1]:
			detail(1,Vector3(side*0.118,1.281,-0.151),Vector3(0.101,0.04,0.04),paint.darkened(0.43),side*0.42)
			if style%3==0:
				detail(1,Vector3(side*0.169,1.452,-0.136),Vector3(0.048,0.312,0.052),INK,side*-0.21)
		if style%3==0:
			loft(1,0,[[1.16,0.128,0.089,0.173],[1.24,0.18,0.122,0.18],[1.48,0.164,0.113,0.18],[1.54,0.113,0.068,0.18]],pants)
	for side in 2:
		var s = side*2-1
		var leg = 3+3*side
		var arm = 9+3*side
		var x = REST[leg].x
		loft(leg,x,[[0.158,0.078,0.089,0,1],[0.29,0.095,0.105,0.02,1],[0.475,0.101,0.107,0.017,1],[0.595,0.094,0.104,-0.009,0.5],[0.709,0.116,0.127,0],[0.94,0.124,0.15,0.012],[1.053,0.099,0.124,0.01]],pants,9,leg+1)
		loft(leg+2,x,[[0.047,0.103,0.178,-0.049],[0.101,0.106,0.182,-0.049],[0.165,0.099,0.156,-0.04],[0.221,0.087,0.104,0.004]],RUBBER)
		loft(leg+2,x,[[0.049,0.106,0.181,-0.049],[0.081,0.108,0.184,-0.049]],STEEL)
		if armed:
			loft(leg+1,x,[[0.48,0.092,0.048,-0.068],[0.576,0.098,0.054,-0.076],[0.634,0.08,0.039,-0.082]],INK,8)
			detail(leg,Vector3(x+s*0.11,0.806,0),Vector3(0.055,0.169,0.157),INK)
			detail(1,Vector3(s*0.15,1.502,-0.143),Vector3(0.06,0.209,0.09),INK,s*-0.14)
		x = REST[arm].x
		loft(arm,x,[[0.913,0.063,0.069,0,1],[1.091,0.086,0.096,0,1],[1.19,0.084,0.092,0,0.5],[1.292,0.089,0.102,0],[1.496,0.114,0.128,0],[1.574,0.092,0.099,0],[1.603,0.042,0.055,0]],jacket,9,arm+1)
		loft(arm,x,[[1.374,0.107,0.121,0],[1.435,0.113,0.13,0]],accent,9)
		loft(arm+1,x,[[0.904,0.068,0.074,0],[0.979,0.079,0.083,0]],INK,8)
		loft(arm+2,x,[[0.754,0.042,0.04,-0.012],[0.813,0.062,0.073,0],[0.919,0.053,0.058,0]],INK if armed else skin,8)
	st.index()
	var mesh = st.commit()
	var mat = StandardMaterial3D.new()
	mat.vertex_color_is_srgb = true
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.79
	mesh.surface_set_material(0,mat)
	return mesh
