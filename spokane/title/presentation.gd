extends Control

# The art is composed in plate pixels. Draw UI in viewport coordinates.
const SKYLINE = preload("city.webp")
const TAGLINE = preload("tagline.png")
const MARK = preload("lettering.webp")
const LOGO = preload("novapic.webp")
const GOLD = Color("ffda8b")
const DARK = Color("061016")
const INTRO_END = 2.8
var elapsed := 0.0
var menu_open := false
var menu_edge := 0.0
var menu_scale := 1.0
var district := ""
var mist: Texture2D
var gradient: Texture2D

func _ready():
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var ramp = GradientTexture1D.new()
	ramp.gradient = Gradient.new()
	ramp.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	gradient = ramp
	mist = make_mist()
	visibility_changed.connect(func(): set_process(is_visible_in_tree()))

func make_mist():
	var noise = FastNoiseLite.new()
	noise.frequency = 0.044
	var img = Image.create(160,64,false,Image.FORMAT_RGBA8)
	for y in 64:
		for x in 160:
			var p = Vector2(x/80.0-1,y/32.0-1)
			var alpha = maxf(0,1-p.length_squared()) * clampf(0.42+noise.get_noise_2d(x,y),0,1)
			img.set_pixel(x,y,Color(1,1,1,alpha))
	return ImageTexture.create_from_image(img)

func _process(delta):
	elapsed += delta
	queue_redraw()

func advance():
	if elapsed < INTRO_END:
		elapsed = INTRO_END
	else:
		menu_open = true
	queue_redraw()

func plate_rect() -> Rect2:
	var original = SKYLINE.get_size()
	var scale_by = maxf(size.y/original.y,minf(size.x/original.x,1.19*size.y/original.y))
	var extent = original*scale_by
	return Rect2((size-extent)*Vector2(0.5,0.74),extent)

func wordmark_rect() -> Rect2:
	var available = size.x - menu_edge if menu_open else size.x
	var width = minf(available*0.87, size.y*(0.78 if menu_open else 1.00))
	var extent = MARK.get_size()*(width/MARK.get_width())
	var center = Vector2(size.x*0.5,size.y*0.266)
	if menu_open:
		center.x = maxf(menu_edge+width/2+8, size.x*0.5)
	return Rect2(center-extent*0.5,extent)

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color.BLACK)
	if elapsed < INTRO_END:
		var a = smoothstep(0.18,1.03,elapsed)*(1-smoothstep(1.94,INTRO_END,elapsed))
		var side = minf(size.x,size.y)*0.87
		draw_texture_rect(LOGO,Rect2((size-Vector2.ONE*side)/2,Vector2.ONE*side),false,Color(a,a,a))
		return
	var plate = plate_rect()
	draw_texture_rect(SKYLINE,plate,false)
	draw_set_transform(plate.position,0,plate.size/SKYLINE.get_size())
	atmosphere()
	draw_set_transform(Vector2.ZERO)
	# Protect the figures from vertical cropping on super-ultrawide screens.
	if plate.position.x > 0:
		draw_texture_rect(gradient,Rect2(plate.position.x,0,90,size.y),false,Color.BLACK)
		draw_texture_rect(gradient,Rect2(plate.end.x-90,0,-90,size.y),false,Color.BLACK)
	if menu_open:
		draw_rect(Rect2(0,0,menu_edge,size.y),Color("050d12ee"))
		draw_texture_rect(gradient,Rect2(menu_edge,0,size.y*0.24,size.y),false,Color("050d12ee"))
		draw_set_transform(Vector2.ZERO)
		var u = menu_scale
		var left = menu_edge - 365*u
		draw_set_transform(Vector2(left,size.y*0.5),0,Vector2.ONE*u)
		var font = ThemeDB.fallback_font
		draw_line(Vector2(0,-206),Vector2(45,-206),GOLD,3)
		draw_string(font,Vector2(0,-175),district,HORIZONTAL_ALIGNMENT_LEFT,-1,15,GOLD)
		draw_string(font,Vector2(0,-143),"MAIN MENU",HORIZONTAL_ALIGNMENT_LEFT,-1,25,Color.WHITE)
		draw_string(font,Vector2(0,331),"PRE-BETA    /    © OpenStreetMap contributors · ODbL",HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("98aebc"))
		draw_set_transform(Vector2.ZERO)
	var mark = wordmark_rect()
	if mark.size.x > 140:
		draw_texture_rect(MARK,Rect2(mark.position+Vector2(0,5),mark.size),false,Color(0,0,0,0.6))
		draw_texture_rect(MARK,mark,false)
	var unit = minf(size.x/780.0,size.y/720.0)
	if not menu_open:
		draw_set_transform(Vector2(0,size.y),-PI/2)
		draw_texture_rect(gradient,Rect2(0,0,size.y*0.16,size.x),false,Color(0,0,0,0.84))
		draw_set_transform(Vector2.ZERO)
		var prompt = Color(1,1,1,0.84+0.16*sin(3*elapsed))
		centered("P R E S S   A N Y   K E Y",size.x/2,size.y*0.91,roundi(17*unit),prompt)
	var x = (size.x+menu_edge)*0.5 if menu_open else size.x*0.5
	var room = size.x-menu_edge if menu_open else size.x
	if room > 240*unit:
		# Sample only the center band of the transparent sponsor artwork.
		var source = Rect2(0,288,TAGLINE.get_width(),144)
		var extent = source.size * (minf(room*0.92,460*unit)/source.size.x)
		var target = Rect2(Vector2(x,size.y*0.956)-extent/2,extent)
		draw_texture_rect_region(TAGLINE,Rect2(target.position+Vector2(0,2),extent),source,Color(0,0,0,0.85))
		draw_texture_rect_region(TAGLINE,target,source)
	var fade = 1-smoothstep(INTRO_END,INTRO_END+0.55,elapsed)
	if fade>0:
		draw_rect(Rect2(Vector2.ZERO,size),Color(0,0,0,fade))

func centered(label_text,x,y,px,color):
	var font = ThemeDB.fallback_font
	px = maxi(10,px)
	var width = font.get_string_size(label_text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var origin = Vector2(x-width/2,y).round()
	for offset in [Vector2(-1,0),Vector2(1,0),Vector2(0,-1),Vector2(0,2)]:
		draw_string(font,origin+offset,label_text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color.BLACK)
	draw_string(font,origin,label_text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)
	return width

func atmosphere():
	# Brief local dips on the TokenTrust and MeatSpace panels.
	var pulse = fmod(elapsed,7.8)
	if pulse<0.09 or (pulse>0.15 and pulse<0.22):
		draw_colored_polygon(PackedVector2Array([Vector2(165,236),Vector2(355,243),Vector2(355,318),Vector2(165,315)]),Color(0,0,0,0.43))
	if fmod(elapsed+1.7,5.3)<0.11:
		draw_colored_polygon(PackedVector2Array([Vector2(1535,431),Vector2(1754,378),Vector2(1754,471),Vector2(1535,508)]),Color(0,0,0,0.38))
	for i in 9:
		var t = fposmod(elapsed*0.094+i*0.381,1.0)
		var center = Vector2(210+(i%3)*168 if i<5 else 1300+(i%3)*148,680)
		center += Vector2(120*t+22*sin(i+4*t),-86*t)
		var extent = Vector2(330,112)*(0.52+t)
		draw_texture_rect(mist,Rect2(center-extent/2,extent),false,Color(0.81,0.94,1,0.26*sin(PI*t)))
	for i in 2:
		var progress = fposmod(elapsed/(33.0+i*14)+0.19+i*0.54,1.0)
		var pos = Vector2(1960*progress-70,105+i*265+sin(1.25*elapsed+i)*5)
		if i==1:
			pos.x = SKYLINE.get_width()-pos.x
		var plate = plate_rect()
		var ratio = plate.size/SKYLINE.get_size()
		draw_set_transform(plate.position+pos*ratio,0.045*sin(elapsed),ratio*(0.72+0.36*i))
		drone()
	draw_set_transform(Vector2.ZERO)

func drone():
	for side in [-1,1]:
		draw_line(Vector2(0,1),Vector2(20*side,-3),DARK,3)
		draw_rect(Rect2(side*20-6,-5,12,5),DARK)
		draw_line(Vector2(side*20-10,-6),Vector2(side*20+10,-6),Color("06101699"),1.5)
		if fmod(elapsed,1.5)<0.23:
			draw_circle(Vector2(side*21,-2),3,Color("ff143455"))
			draw_circle(Vector2(side*21,-2),1.35,Color("ff5444"))
	draw_rect(Rect2(-9,-4,18,9),DARK)
	draw_circle(Vector2(0,5),4,DARK)
	draw_circle(Vector2(0,6),1.8,Color("70eaff"))
