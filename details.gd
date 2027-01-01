extends RefCounted
# Decorative geometry is parented to its destructible host wherever possible.
var g
const IVORY="eddfbf"
const DARK="242b30"
const BLACK="161c21"
const BRASS="deaa54"
const TEAL="317473"
const RED="bc3a27"
const PALE="b0cac6"
const STEEL="838b90"
const AMBER="ffc341"
const BLUE="345463"
const WOOD="8c5231"
const GLASS="89ccdb"
var pines=[]
var grass_mesh
var glb_cache={}

func rigid_model(asset_name:String):
	if not glb_cache.has(asset_name):
		var path="res://assets/ship_draw/"+asset_name+".scn"
		if not ResourceLoader.exists(path):path="res://assets/"+asset_name+".glb"
		glb_cache[asset_name]=load(path) if ResourceLoader.exists(path) else null
	return glb_cache[asset_name]

func glb_host(asset_name:String,x:float,y:float,z:float,w:float,h:float,d:float,rot_y:float=0.,scale_v:Vector3=Vector3.ONE,kind:int=1)->Node3D:
	var b=part(x,y+h*.5,z,w,h,d,WOOD,kind)
	b.rotation.y=rot_y
	b.set_meta("glb_furniture",true)
	b.set_meta("hp",20)
	if b.get_child_count()>0 and b.get_child(0) is MeshInstance3D:
		b.get_child(0).hide()
	# These models detach as one prop. Keep the GLB as the authoring
	# source and fallback, with separate LOD chains and transparent pieces.
	var scene=rigid_model(asset_name)
	if scene:
		var inst=scene.instantiate()
		inst.position=Vector3(0.,-h*.5,0.)
		inst.scale=scale_v
		b.add_child(inst)
	return b

func attach_glb(parent:Node3D,asset_name:String,local_pos:Vector3,rot_y:float=0.,scale_v:Vector3=Vector3.ONE):
	var scene=rigid_model(asset_name)
	if not scene: return null
	var inst=scene.instantiate()
	inst.position=local_pos
	inst.rotation.y=rot_y
	inst.scale=scale_v
	parent.add_child(inst)
	return inst

func _init(game):
	g=game

func box(b,x,y,z,w,h,d,c,k=0):
	var mesh=g.mesh(b,Vector3(x,y,z),Vector3(w,h,d),c,k)
	if b.has_meta("vehicle"):
		var zone="door"
		if c==GLASS or c=="27424c": zone="glass"
		elif y<.49: zone="wheel"
		elif z < -1.18: zone="front"
		elif z > 1.22: zone="rear"
		elif y>1.48: zone="roof"
		elif abs(x)>.76: zone="side"
		mesh.set_meta("vehicle_zone",zone)
	return mesh

func round_part(b,x,y,z,w,h,c,axis=0,k=0):
	var n=g.mesh(b,Vector3(x,y,z),Vector3(w,h,w),c,k,1)
	if b.has_meta("vehicle"):
		var zone="door"
		if c==GLASS or c=="27424c": zone="glass"
		elif y<.49: zone="wheel"
		elif z < -1.18: zone="front"
		elif z > 1.22: zone="rear"
		elif y>1.48: zone="roof"
		elif abs(x)>.76: zone="side"
		n.set_meta("vehicle_zone",zone)
	if axis==1: n.rotation.x=PI/2
	if axis==2: n.rotation.z=PI/2
	return n

func part(x,y,z,w,h,d,c,k=0,load_bearing=false):
	return g.block(Vector3(x,y,z),Vector3(w,h,d),c,k,load_bearing)

func sign_text(b,x,y,z,msg,sz,c=IVORY):
	var l=g.label3(Vector3(x,y,z),msg,sz,c)
	l.reparent(b,false)
	l.outline_size=4
	l.visibility_range_end=55.
	return l

func pipe(b,p,q,r,c):
	var n=g.mesh(b,(p+q)*.5,Vector3(r,p.distance_to(q),r),c,0,1)
	n.quaternion=Quaternion(Vector3.UP,p.direction_to(q))
	return n

func lamp(b,x,y,z):
	box(b,x,y,z,.39,.12,.34,BLACK)
	round_part(b,x,y-.18,z,.2,.27,"ffdd9b",0,5)
	round_part(b,x,y-.34,z,.26,.05,DARK)
	for i in [-1,1]:
		box(b,x+.093*i,y-.18,z,.026,.27,.034,DARK)
	g.light(b.to_global(Vector3(x,y-.24,z+.14)),"ffcb87",3.95,1.4).reparent(b)

func yard_door():
	var at=Vector3(0,0,5.04)
	var leaf=part(0,1.24,5.04,1.69,2.46,.118,WOOD,1)
	leaf.set_meta("hinge",true)
	leaf.set_meta("mount",at+Vector3(-.925,1.18,.02))
	leaf.get_child(0).material_override=g.surface("rough_pine_door",2.42,"f3dabd",1.5,.56,.51)
	for s in [-1,1]:
		for x in [-.77,.77]:
			box(leaf,x,0,.068*s,.14,2.45,.066,"593729")
		for y in [-1.13,-.1,1.12]:
			box(leaf,0,y,.069*s,1.56,.15,.06,"603527")
		for y in [-.61,.52]:
			box(leaf,0,y,.09*s,1.29,.78,.05,"94552d",1)
			for dy in [-.42,.42]: box(leaf,0,y+dy,.119*s,1.37,.045,.045,"c0895c")
		round_part(leaf,.68,-.12,.137*s,.118,.095,BRASS,1)
		box(leaf,.60,-.12,.19*s,.22,.046,.05,BRASS)
		var post=part(.935*s,1.49,5.08,.13,2.99,.28,TEAL,1,true)
		box(post,0,0,.17,.045,2.97,.055,IVORY)
	var top=part(0,2.75,5.1,1.74,.5,.23,TEAL,1,true)
	for j in range(-3,4):
		box(top,j*.22,0,.125,.145,.145,.045,IVORY).rotation.z=PI/4
	g.doors.append({"leaves":[leaf],"at":at,"width":1.41,"garage":false,"open":false,"moving":false})
	var eave=part(0,3.28,5.74,3.4,.14,1.62,BLUE,0,true)
	eave.rotation.x=.17
	for x in [-1.4,1.4]:
		part(x,1.58,6.27,.13,3.16,.13,TEAL,1,true)
		pipe(eave,Vector3(x,-.67,.6),Vector3(x,-.08,-.17),.092,IVORY)
	lamp(eave,0,-.06,.36)
	var plate=part(1.84,2.36,5.19,.81,.52,.12,BLUE)
	sign_text(plate,0,0,.068,"17",.39)
	for x in [-5.,5.]:
		for side in [-1,1]:
			var shutter=part(x+side*1.4,2,5.21,.68,2.19,.13,TEAL,1,true)
			for j in 5: box(shutter,j*.125-.25,0,.074,.085,2.1,.04,"46847d")
			for y in [-.74,.74]:
				box(shutter,0,y,.104,.67,.13,.04,IVORY)
			var trim=part(x+1.03*side,2,5.23,.112,2.08,.22,IVORY,1,true)
			for y in range(-3,4):
				box(trim,0,y*.28,.12,.095,.091,.03,TEAL).rotation.z=PI/4
		var lintel=part(x,3.21,5.24,2.34,.27,.25,TEAL,1,true)
		box(lintel,0,.18,0,2.56,.1,.35,IVORY)
		for j in range(-5,6):
			box(lintel,j*.193,0,.146,.128,.128,.052,IVORY).rotation.z=PI/4
		var sill=part(x,.95,5.25,2.44,.12,.41,IVORY,1,true)
		for j in range(-4,5):
			box(sill,j*.23,-.115,.09,.13,.15,.078,TEAL)
	for ix in range(-7,8,2):
		var roof=part(ix,4.04,5.86,2,.28,.19,"573e2c",1,true)
		box(roof,0,-.115,.08,2,.08,.12,IVORY)
		for j in range(8):
			box(roof,j*.25-.875,-.21,0,.125,.22,.087,IVORY).rotation.z=PI/4

func garage():
	var leaves=[]
	for s in [-1,1]:
		var gate=part(12+s,1.47,4.19,1.985,2.92,.14,TEAL)
		gate.set_meta("hinge",true)
		gate.set_meta("mount",Vector3(12+s,3.12,4.16))
		gate.get_child(0).material_override=g.surface("green_metal_rust",2.67,"9dcbe3",2.,.5,.6)
		for x in [-.936,.936]:
			box(gate,x,0,.083,.09,2.91,.07,STEEL)
		for j in range(-5,6):
			box(gate,.159*j,0,.072,.044,2.8,.045,"405953")
		for y in [-1.39,0.,1.39]:
			box(gate,0,y,.105,1.98,.093,.09,"63756f")
		for y in [-.7,.7]:
			box(gate,0,y,.119,2.27,.08,.053,"8c9986").rotation.z=s*.58
		for y in [-.36,-.10]:
			round_part(gate,-.77*s,y,.19,.055,.15,DARK,1)
		round_part(gate,-.77*s,-.23,.266,.052,.31,STEEL)
		leaves.append(gate)
	g.doors.append({"leaves":leaves,"at":Vector3(12,0,4),"width":2.53,"garage":true,"open":false,"moving":false})
	var rail=part(12,3.13,4.19,8.3,.17,.29,STEEL)
	box(rail,0,-.08,.16,8.22,.074,.07,DARK)
	var board=part(12,3.56,4.18,3.42,.65,.12,BLUE)
	sign_text(board,0,0,.08,"МАСТЕРСКАЯ",.36)
	for s in [-1,1]:
		lamp(rail,s*2.58,-.05,.33)
		var edge=part(12+3*s,2,4.1,.18,4,.25,"54453e",0,true)
		box(edge,0,.01,.17,.06,3.96,.07,STEEL)
	box(g.world,12,.003,1,6,.028,10,"818274",4)
	for z in [-2.4,.5,2.76]:
		var beam=part(12,3.81,z,6,.18,.18,STEEL,0,true)
		box(beam,0,-.17,0,2.2,.15,.39,DARK)
		box(beam,0,-.25,0,2.13,.067,.32,"fff6ce",5)
		g.light(Vector3(12,3.24,z),"ffeabc",5.7,1.42)
	var desk=part(11.7,.49,-3.36,4.34,.92,1.03,"3e5a56")
	box(desk,0,.52,0,4.54,.16,1.17,WOOD,1)
	for x in [-1.55,1.55]:
		for y in [-.28,0,.28]:
			box(desk,x,y,.53,1.07,.245,.065,RED)
			box(desk,x,y+.035,.58,.56,.04,.055,STEEL)
	var peg=part(11.7,1.98,-3.75,4.26,1.51,.12,"98673d",1)
	for x in range(-9,10):
		for y in range(-3,4):
			box(peg,x*.211,y*.181,.062,.022,.025,.011,DARK)
	for i in 8:
		var x=i*.23-1.73
		var length=.61-i*.038
		round_part(peg,x,.34,.12,.098,.04,STEEL,1)
		box(peg,x,.34-length*.5,.12,.055,length,.045,STEEL)
		for a in [-1,1]: box(peg,x+a*.045,.35-length,.12,.033,.12,.04,STEEL).rotation.z=a*.31
	for j in 4:
		round_part(peg,.47+j*.22,.16,.112,.039,.59,STEEL)
		round_part(peg,.47+j*.22,-.14,.119,.101,.29,RED if j%2 else AMBER)
	var vice=part(10,1.25,-3.16,.34,.34,.36,BLUE)
	for s in [-1,1]: box(vice,.155*s,.19,0,.12,.18,.37,STEEL)
	round_part(vice,0,0,0,.08,.83,STEEL,2)
	for y in [.18,.49,.80,1.11]:
		var tyre=part(14.16,y,-2.94,1.,.31,1.,BLACK)
		tyre.get_child(0).hide()
		for j in range(3):
			round_part(tyre,0,j*.1-.1,0,1.05,.092,"23272c")
		round_part(tyre,0,.154,0,.56,.023,STEEL)
		round_part(tyre,0,.165,0,.37,.03,BLACK)
	for z in [-1.5,.32,2.14]:
		var cab=part(14.57,1.21,z,.56,2.39,1.69,BLUE)
		for y in range(4):
			box(cab,0,.61*y-1.15,0,.82,.07,1.76,STEEL)
			for j in range(4):
				round_part(cab,-.23,.61*y-.91,.36*j-.54,.29,.4,[RED,BRASS,PALE,TEAL][(y+j)%4])
				round_part(cab,-.23,.61*y-.74,.36*j-.54,.30,.04,IVORY)
				box(cab,-.39,.61*y-.9,.36*j-.54,.01,.1,.14,IVORY)
	var case1=part(9.63,.55,.4,.83,1.1,1.93,RED)
	for y in range(5):
		box(case1,.43,y*.19-.35,0,.04,.16,1.85,"992c24")
		box(case1,.47,y*.19-.3,0,.05,.035,1.78,STEEL)
	var radio=part(9.63,1.31,.23,.37,.4,.76,DARK)
	for z in [-.22,.22]: round_part(radio,.19,0,z,.27,.04,STEEL,2)
	box(radio,.21,.08,0,.02,.09,.14,AMBER,5)
	for x in [10.54,13.46]:
		box(g.world,x,.021,1,.074,.012,8.,AMBER)

func cottage():
	yard_door()
	garage()
	box(g.world,0,.008,0,13.89,.032,9.97,"d3b393",1).material_override=g.surface("wood_floor_worn",3.6,"f0cfa3",.98)
	for x in [-3.7,3.9]:
		var r=part(x,3.88,.1,.24,.21,.24,BRASS)
		round_part(r,0,-.36,0,.037,.69,BRASS)
		round_part(r,0,-.73,0,.68,.27,"f0b976",0,5)
		round_part(r,0,-.864,0,.7,.045,BRASS)
		g.light(r.position-Vector3.UP,"ffddae",5.7,1.42)
	# Front wall, on the solid section to the right of the window. Doors face into the room.
	glb_host("wardrobe",-2.56,0.0,4.46,1.72,2.20,.68,0.0)
	# KITCHEN ROOM (back-left: x=-7..-1, z=-5..0): full Blender kitchen suite + dining table!
	glb_host("kitchen_suite",-3.85,0.0,-4.45,4.10,2.20,.78,PI,Vector3(0.95,1.0,1.0))
	glb_host("dining_set",-3.85,0.0,-2.05,1.85,.95,1.75,0.0)
	# LIVING ROOM / ЗАЛ (right: x=1..7, z=-5..5): bookcases, china cabinet (сервант), armchairs & floor lamp!
	glb_host("sideboard",6.52,0.0,0.45,2.00,2.15,.58,PI*.5)
	glb_host("bookcase",6.55,0.0,3.30,1.60,2.30,.44,PI*.5)
	glb_host("bookcase",1.55,0.0,3.30,1.60,2.30,.44,-PI*.5)
	glb_host("armchair",2.45,0.0,0.65,.90,.92,.86,-PI*.72)
	glb_host("armchair",4.95,0.0,2.55,.90,.92,.86,PI*.22)
	glb_host("floor_lamp",6.20,0.0,-3.95,.46,1.75,.46,0.0)
	var living_rug=box(g.world,3.75,.022,1.65,3.20,.03,2.90,"6e332d",3)
	box(living_rug,0,.018,0,2.85,.01,2.55,"c99a54",3)
	box(living_rug,0,.024,0,2.40,.01,2.10,"462228",3)
	var c_table=part(3.75,.24,1.65,1.25,.44,.75,WOOD,1)
	box(c_table,0,.23,0,1.32,.05,.82,"a87246",1)
	round_part(c_table,-.22,.28,-.06,.18,.03,IVORY)
	round_part(c_table,.24,.30,.08,.11,.09,TEAL)
	# Wall shelf + painting frames in the living room & bedroom (clear of windows)
	for fp in [[6.86,2.10,-0.35,PI*.5,TEAL],[6.86,2.10,2.55,PI*.5,RED],[1.14,2.05,-1.95,-PI*.5,BRASS]]:
		var pic=part(fp[0],fp[1],fp[2],.85,.62,.05,WOOD,1)
		pic.rotation.y=fp[3]
		box(pic,0,0,.032,.72,.50,.02,fp[4])
	# Exterior cottage trim: porch awning over entrance, window flower boxes & firewood rack
	var porch=part(0.0,3.15,5.68,2.75,.18,1.28,"6c4a32",1,true)
	for sx in [-1.15,1.15]:
		box(porch,sx,-.38,-.25,.12,.72,.12,WOOD)
	lamp(porch,0,-.12,.15)
	for wx in [-4.5,4.5]:
		var fbox=part(wx,1.02,5.32,1.62,.24,.30,WOOD,1,true)
		box(fbox,0,.14,0,1.48,.12,.22,"355f38")
		for fl in [-.48,-.16,.16,.48]:
			round_part(fbox,fl,.22,0,.14,.10,RED if fl<0 else AMBER)
	var woodrack=part(-7.52,.65,-2.2,.68,1.25,2.45,"6d482d",1,true)
	for ly in range(4):
		for lz in range(5):
			round_part(woodrack,0,-.42+ly*.26,-.92+lz*.46,.22,.62,"8d603b",2)
	var clock=part(.84,2.33,3.76,.14,.72,.74,WOOD,1)
	round_part(clock,-.09,0,0,.66,.061,IVORY,2)
	for j in 12:
		box(clock,-.13,cos(j*PI/6)*.27,sin(j*PI/6)*.27,.022,.044,.03,DARK)
	for angle in [-1.1,1.7]:
		box(clock,-.15,.112*cos(angle),.112*sin(angle),.026,.235,.022,DARK).rotation.x=angle
	for i in range(10):
		var rail=part(-7.95,1.95,i*4.-20.,.11,3.9,.11,"503e2e",1,true)
		box(rail,0,0,0,.19,.14,.19,IVORY)
		if i<9: pipe(rail,Vector3(0,1.91,0),Vector3(0,1.91,4),.036,DARK)
	vegetation()


# Branch fans use one shared vertex-coloured mesh per tree variant.
func triangle(st,a,b,c,col):
	st.set_color(col.darkened(.21))
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col.lightened(.025))
	st.add_vertex(c)

func plant_mesh(seed_value,grass=false):
	var rng=RandomNumberGenerator.new()
	rng.seed=seed_value
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if grass:
		for j in 16:
			var root=Vector3(rng.randf_range(-.31,.31),0,rng.randf_range(-.31,.31))
			var top=root+Vector3(rng.randf_range(-.13,.13),rng.randf_range(.14,.48),rng.randf_range(-.17,.17))
			var span=Vector3(.035,0,0).rotated(Vector3.UP,j*2.57)
			triangle(st,root-span,root+span,top,Color("81873a").lerp(Color("dec16c"),rng.randf()*.72))
	else:
		for layer in range(15):
			var y=.136+layer*.059
			var radius=(1.-y)*rng.randf_range(.19,.29)
			var core=Vector3(0,y+.078,0)
			for j in 10:
				var angle=TAU*j/10.+layer*2.54
				var d=Vector3(cos(angle),0,sin(angle))
				var across=Vector3(-d.z,0,d.x)*radius
				var tip=core+d*radius*rng.randf_range(.73,1.2)-Vector3.UP*radius*rng.randf_range(.62,1.11)
				var col=Color("102f25").lerp(Color("58824a"),rng.randf_range(.04,.49)+y*.45)
				triangle(st,core,tip-across*.18,tip+across*.18,col)
				triangle(st,core,tip+across*.25,core-across*.4,col.darkened(.16))
				for s in [-1,1]:
					triangle(st,core,core.lerp(tip,.62)+across*s*.48,tip+across*s*.08,col)
					triangle(st,core.lerp(tip,.4),tip+across*s*.31+Vector3.UP*radius*.16,tip+d*radius*.14,col.lightened(.023))
	st.generate_normals()
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.roughness=1.
	mat.backlight_enabled=true
	mat.backlight=Color("182615")
	st.set_material(mat)
	return st.commit()

func pine(b,h,index):
	if not pines:
		for i in 4: pines.append(plant_mesh(i+92))
	var n=MeshInstance3D.new()
	b.add_child(n)
	n.mesh=pines[abs(index)%4]
	n.scale=Vector3.ONE*h
	n.position.y=-h*.5
	n.rotation.y=float(index%628)*.01
	if not g.meshes.has("trunk"):
		var m=CylinderMesh.new()
		m.radial_segments=9
		m.top_radius=.05
		m.bottom_radius=.315
		m.height=1.
		g.meshes["trunk"]=m
		
	b.get_child(0).mesh=g.meshes["trunk"]
	b.get_child(0).scale.y=.94*h
	b.get_child(0).position.y=-.03*h

func vegetation():
	var rng=RandomNumberGenerator.new()
	rng.seed=823
	if not grass_mesh: grass_mesh=plant_mesh(749,true)
	var spots=[]
	for i in 5000:
		var x=rng.randf_range(-27.,28.)
		var z=rng.randf_range(-23.,28.)
		if abs(x+12)<3.7 or (x>-7.6 and x<7.6 and abs(z)<5.6) or (x>8.93 and x<15.1 and z>-4.1 and z<14.) or (abs(x)<1.1 and z>5 and z<16): continue
		spots.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.37,1.4)),Vector3(x,-.023,z)))
	var n=MultiMeshInstance3D.new()
	var m=MultiMesh.new()
	m.transform_format=MultiMesh.TRANSFORM_3D
	m.mesh=grass_mesh
	m.instance_count=spots.size()
	for i in spots.size(): m.set_instance_transform(i,spots[i])
	m.visible_instance_count=int(spots.size()*[.25,.62,1.][g.quality])
	n.multimesh=m
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.world.add_child(n)
	for i in 54:
		var x=([1,-1][i%2])*rng.randf_range(1.25,8.)
		var z=rng.randf_range(6.3,19.8)
		var b=box(g.world,x,.005,z,.1,.1,.1,TEAL)
		b.mesh=pines[i%4]
		b.material_override=null
		b.scale=Vector3(2.6,.92,2.6)*rng.randf_range(.45,1.16)
		b.position.y=-.056


func district():
	# Road furniture and pedestrian crossing.
	for i in range(-3,4):
		box(g.world,i*.92,.023,1.5,.48,.028,3.25,IVORY)
	for x in [-4.12,4.12]:
		var post=part(x,1.85,3.71,.13,3.7,.13,STEEL,0,true)
		box(post,0,1.21,0,.97,.98,.09,IVORY)
		box(post,0,1.21,.05,.85,.86,.03,BLUE)
		for i in range(4):
			box(post,i*.13-.2,.99,.077,.08,.045,.028,IVORY)
		round_part(post,0,1.47,.084,.128,.045,IVORY,1)
		for s in [-1,1]:
			box(post,s*.076,1.14,.092,.054,.257,.032,IVORY).rotation.z=s*.64
			box(post,s*.071,1.32,.092,.054,.21,.032,IVORY).rotation.z=s*.92
		box(post,0,1.319,.092,.075,.23,.035,IVORY)
	for x in [-18,6]:
		for z in [-30,-12]:
			apartments(x,z)
	for x in [-3.65,3.65]:
		for i in range(-10,8):
			box(g.world,x,.036,i*4.4,.24,.13,4.37,"90918c" if i%2 else "c2bba9",4)
	for z in range(-34,25,10):
		var anchor=part(-4.7,5.84,z,.29,.27,.27,DARK,0,true)
		for side in [-1,1]:
			pipe(anchor,Vector3(0,-.05,side*.165),Vector3(4.72,-.49,side*.165),.037,DARK)
			pipe(anchor,Vector3(4.72,-.49,side*.165),Vector3(9.4,-.05,side*.165),.037,DARK)
	bus_stop()
	service()
	for z in [-39.95,-46.06]:
		for i in range(-7,8):
			var rail=part(i*2,7.12,z,2,.16,.21,STEEL,0,true)
			g.fracture.deck[rail]=true
			for dx in [-.93,.93]: box(rail,dx,-.18,0,.084,.46,.19,STEEL)
			if i%3==0:
				round_part(rail,0,.84,0,.091,1.72,STEEL)
				round_part(rail,0,1.75,0,.32,.35,IVORY,0,5)
	for z in [-34,-16,16,28]:
		for x in [-34,37]:
			var tree=part(x,4,z,.43,8,.43,WOOD,8)
			tree.set_meta("tree_id",Vector2i(x,z))
			pine(tree,8,x+z)
	for i in range(-4,6):
		var x=8.+i*.84
		box(g.world,x,.008,12,.083,.02,5.1,IVORY)
	for x in [7,13]:
		g.car(Vector3(x,.03,10.91),["ab633d","d1c182"][int(x>9)],0)
	grocery_store()
	city_park()
	city_greenery()
	# Every single building in the city is 100% REAL: openable entrance door,
	# full furnished apartments on every floor, stairwells with ladders, and
	# full voxel destructibility! ZERO solid decorative boxes!
	var real_blocks=[
		[-46.,-34.,2,"b06b51"],[-46.,-12.,2,"ce9770"],[-46.,10.,4,"8f8884"],
		[40.,-34.,2,"aa694f"],[40.,-12.,4,"8f8884"],[40.,10.,2,"ce9770"],
		[-18.,-58.,2,"ce9770"],[6.,-58.,2,"b06b51"],
		[-18.,28.,4,"969490"],[-18.,50.,2,"b06b51"],
	]
	for rb in real_blocks:
		var first_idx=g.world.get_child_count()
		build_enterable_apartment(rb[0],rb[1],rb[2],rb[3])
		g.batch_structures(first_idx)
	# Outer greenbelt of lush northern pines & undergrowth framing the entire town.
	var frng=RandomNumberGenerator.new()
	frng.seed=8841
	for fi in 150:
		var side_x=-1. if fi%2==0 else 1.
		var tx=side_x*frng.randf_range(56.,125.)
		var tz=frng.randf_range(-125.,120.)
		if in_city_building(tx,tz,2.2): continue
		var th=frng.randf_range(6.5,15.5)
		var tp=part(tx,th*.5,tz,.44,th,.44,"5a3d2b",8)
		pine(tp,th,fi+101)
	for fi in 56:
		var tz=(-frng.randf_range(64.,125.) if fi%2==0 else frng.randf_range(64.,125.))
		var tx=frng.randf_range(-56.,56.)
		if absf(tx)<8.5 or in_city_building(tx,tz,2.2): continue
		var th=frng.randf_range(7.,14.5)
		var tp=part(tx,th*.5,tz,.42,th,.42,"5a3d2b",8)
		pine(tp,th,fi+202)

func build_enterable_apartment(x:float,z:float,mat_kind:int,wall_col:String):
	# Real destructible 3-storey apartment block (identical quality to original apartments()).
	# Features: real openable entrance door, breakable glass windows, 3 furnished floors,
	# slab stairwell openings with climbable ladder, balconies, gutters, ACs, roof vents & antenna.
	g.room(Vector3(x,0.,z),12,10,12,mat_kind,wall_col,5)
	for i in 3:
		g.slab(Vector3(x,i*4+3.8,z),12,10,4,g.ROCK,false,Vector2i(8,4))
		g.wall(Vector3(x+6,i*4,z),6,4,true,4,IVORY,3,false)
	# Internal climbable ladder going all the way from floor 1 to roof.
	g.ladder(Vector3(x+9.0,0.,z+5.8),12.5,0.,Vector3.BACK)
	# Also external fire escape ladder on the side.
	g.ladder(Vector3(x+12.08,0.,z+4.2),12.5,PI/2.)
	# Populate all 3 furnished interiors, balconies, gutters, ACs, entrance door, canopy & roof!
	apartments(x,z)

func mm_add(store:Dictionary,mat,p:Vector3,s:Vector3,basis:Basis=Basis.IDENTITY,round_shape:bool=false):
	var key=[mat,round_shape]
	if not store.has(key): store[key]=[]
	store[key].append(Transform3D(basis.scaled_local(s),p))

func bake_city_mm(store:Dictionary):
	var cube=BoxMesh.new()
	var tube=CylinderMesh.new()
	tube.height=1.
	tube.radial_segments=10
	tube.rings=0
	for key in store:
		var list=store[key]
		if list.is_empty(): continue
		var batch=MultiMeshInstance3D.new()
		var mm=MultiMesh.new()
		mm.mesh=tube if key[1] else cube
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.instance_count=list.size()
		for i in list.size(): mm.set_instance_transform(i,list[i])
		batch.multimesh=mm
		batch.material_override=key[0]
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.world.add_child(batch)
	store.clear()

func lowrise_trim(x:float,z:float,idx:int):
	# Authentic trim matching art.apartments(), aligned to wall() openings (door=3 -> x+3.5 at z+10).
	var facing=1. if x<0. else -1.
	# Front entrance canopy, lamp, door frame and number plate on z+10.
	var e_x=x+3.5
	var awning=part(e_x,3.26,z+10.65,2.55,.18,1.18,BLUE,0,true)
	box(awning,0,.04,.55,2.59,.08,.09,IVORY)
	sign_text(awning,0,0,.64,"ПОДЪЕЗД",.19)
	lamp(awning,0,-.06,.22)
	var plate_n=part(e_x-1.65,2.22,z+10.17,.68,.52,.11,BLUE)
	sign_text(plate_n,0,0,.065,str(2+idx*2),.36)
	# Corner rain gutters with dark brackets.
	for cx in [x+.08,x+7.92]:
		var pipe_h=part(cx,4.0,z+10.2,.15,8.,.15,STEEL,0,true)
		pipe_h.get_child(0).hide()
		round_part(pipe_h,0,0,0,.155,8.,STEEL)
		for yy in [-3.4,-1.2,1.2,3.4]:
			round_part(pipe_h,0,yy,0,.19,.10,DARK)
	# Proper AC unit mounted cleanly on the solid wall pier (no overlap with gutters or windows).
	var ac_x=x+5.45 if facing>0 else x+2.55
	var ac=part(ac_x,6.25,z+10.30,.98,.66,.40,PALE)
	round_part(ac,-.15,0,.21,.50,.048,BLACK,1)
	for j in range(-3,4):
		box(ac,j*.062-.15,0,.24,.016,.46,.028,STEEL)
	for j in range(5):
		box(ac,.30,.20-j*.08,.21,.25,.024,.02,DARK)
	# Clean balcony at EXACT floor slab height (y=4.0) centered over entrance canopy with vertical steel bars.
	var bal=part(e_x,4.02,z+10.72,2.68,.16,1.34,PALE,4,true)
	var bcol=TEAL if idx%2==0 else "8c4d3e"
	box(bal,0,.49,.62,2.56,.86,.06,bcol)
	for j in range(-6,7):
		box(bal,j*.195,.49,.66,.05,.92,.038,STEEL)
	for h in [.12,.96]:
		box(bal,0,h,.65,2.68,.055,.085,DARK)
		for s in [-1,1]: box(bal,s*1.29,h,.25,.052,.058,.82,DARK)
	for s in [-1,1]:
		box(bal,s*1.29,.52,.65,.062,1.0,.062,IVORY)
	# Roof parapet, metal cap, brick vent stack and TV antenna matching apartments().
	var par_c=STEEL
	for dz in [0.,10.]:
		box(g.world,x+4.,8.16,z+dz,8.2,.36,.28,PALE,4)
		box(g.world,x+4.,8.36,z+dz,8.26,.07,.34,par_c)
	for dx in [0.,8.]:
		box(g.world,x+dx,8.16,z+5.,.28,.36,10.2,PALE,4)
		box(g.world,x+dx,8.36,z+5.,.34,.07,10.26,par_c)
	var vent=part(x+5.4,8.65,z+3.2,1.28,1.30,1.02,STEEL,0,true)
	for j in range(4):
		box(vent,0,.17*j-.26,.52,1.04,.07,.10,BLACK)
	round_part(vent,0,1.02,0,.52,1.12,DARK)
	round_part(vent,0,1.62,0,.74,.12,STEEL)
	if idx%2==0:
		var ant=part(x+2.2,9.35,z+6.8,.075,2.6,.075,STEEL,0,true)
		for j in range(4):
			box(ant,0,1.05,j*.20-.30,1.05-j*.16,.038,.048,STEEL)
		box(ant,0,1.05,0,.04,.038,.92,STEEL)
	# Extra architectural trim: balcony planter box, facade cornice band, window sills & satellite dish
	box(bal,0,.99,.72,1.18,.20,.24,WOOD)
	box(bal,0,1.11,.72,1.06,.10,.18,"346338")
	for fl in [-.35,0.,.35]:
		round_part(bal,fl,1.18,.72,.11,.08,RED if idx%3==0 else AMBER)
	box(g.world,x+4.,3.94,z+10.14,8.18,.14,.28,PALE,4)
	if idx%3==1:
		var dish=part(x+1.3,8.55,z+8.4,.85,.85,.32,PALE,0,true)
		dish.get_child(0).hide()
		round_part(dish,0,.1,0,.88,.14,IVORY,1)
		round_part(dish,0,.1,.26,.09,.45,DARK,1)

func city_tower(store:Dictionary,cx:float,cz:float,w:float,d:float,floors:int,tex_name:String,tint:String,face_x:float,seed_i:int):
	var fh=3.2
	var total_h=floors*fh
	var rng=RandomNumberGenerator.new()
	rng.seed=seed_i*977+13
	# Solid physical collider + real textured building facade (never flat untextured color!).
	var wall_mat=g.surface(tex_name,3.1,tint,1.12,.82,.92)
	var plinth_mat=g.material("818274",4)
	var trim_mat=g.material(IVORY,0)
	var dark_mat=g.material(DARK,0)
	var steel_mat=g.material(STEEL,0)
	var glass_dark=g.material("2a3e49",0)
	var glass_lit=g.material("ffdf9c",5)
	var glass_curtain=g.material("7f999d",0)
	var rail_mat=g.material(TEAL if seed_i%2==0 else "8c4d3e",0)
	var awning_a=g.material(IVORY,0)
	var awning_b=g.material(TEAL if seed_i%3==0 else RED,0)
	var ac_mat=g.material(PALE,0)
	var body=StaticBody3D.new()
	body.collision_layer=1
	body.collision_mask=0
	body.position=Vector3(cx,total_h*.5,cz)
	g.world.add_child(body)
	g.shape(body,Vector3(w,total_h,d))
	mm_add(store,wall_mat,Vector3(cx,total_h*.5,cz),Vector3(w,total_h,d))
	# Ground plinth / basement band + sill molding.
	mm_add(store,plinth_mat,Vector3(cx,.55,cz),Vector3(w+.26,1.1,d+.26))
	mm_add(store,trim_mat,Vector3(cx,1.14,cz),Vector3(w+.34,.14,d+.34))
	# Floor belt courses & roof parapet + metal cap.
	for fl in range(1,floors):
		mm_add(store,trim_mat,Vector3(cx,fl*fh,cz),Vector3(w+.18,.14,d+.18))
	var ry=total_h
	for sz in [-1.,1.]:
		mm_add(store,plinth_mat,Vector3(cx,ry+.32,cz+sz*(d*.5-.12)),Vector3(w+.22,.64,.26))
		mm_add(store,steel_mat,Vector3(cx,ry+.66,cz+sz*(d*.5-.12)),Vector3(w+.30,.08,.34))
	for sx in [-1.,1.]:
		mm_add(store,plinth_mat,Vector3(cx+sx*(w*.5-.12),ry+.32,cz),Vector3(.26,.64,d+.22))
		mm_add(store,steel_mat,Vector3(cx+sx*(w*.5-.12),ry+.66,cz),Vector3(.34,.08,d+.30))
	# Framed windows with mullions, sills, drip caps, curtains & occasional balconies on all 4 facades.
	var win_x_n=maxi(2,int(w/3.2))
	var win_z_n=maxi(2,int(d/3.2))
	for side_dir in [Vector3(1,0,0),Vector3(-1,0,0),Vector3(0,0,1),Vector3(0,0,-1)]:
		var along_x=absf(side_dir.z)>.5
		var span=w if along_x else d
		var n_win=win_x_n if along_x else win_z_n
		var half_out=(d*.5 if along_x else w*.5)+.04
		var b_rot=Basis.IDENTITY if along_x else Basis(Vector3.UP,PI*.5)
		var front_face=(not along_x) and (signf(side_dir.z)==0. or signf(side_dir.x)==signf(face_x))
		for fl in range(floors):
			var wy=fl*fh+1.75
			for wi in range(n_win):
				var off=((float(wi)+.5)/float(n_win)-.5)*(span-2.2)
				var wp=Vector3(cx,wy,cz)+side_dir*half_out+(Vector3(off,0,0) if along_x else Vector3(0,0,off))
				# Skip ground-floor center bay on street facade for the entrance canopy & door.
				if front_face and fl==0 and wi==n_win/2:
					var dp=Vector3(cx,1.4,cz)+side_dir*(half_out+.05)+(Vector3(off,0,0) if along_x else Vector3(0,0,off))
					mm_add(store,g.material("6e4730",1),dp,Vector3(1.65,2.6,.12),b_rot)
					mm_add(store,trim_mat,dp+Vector3(0,1.42,0)+side_dir*.58,Vector3(2.8,.16,1.25),b_rot)
					mm_add(store,g.material("ffe0a0",5),dp+Vector3(0,1.30,0)+side_dir*.42,Vector3(.55,.08,.22),b_rot)
					mm_add(store,plinth_mat,Vector3(cx,.18,cz)+side_dir*(half_out+.55)+(Vector3(off,0,0) if along_x else Vector3(0,0,off)),Vector3(2.8,.36,1.2),b_rot)
					continue
				# Window outer frame, sill, drip cap, glass pane, and cross mullion.
				var wr=rng.randf()
				var gmat=glass_lit if wr<.22 else (glass_curtain if wr<.52 else glass_dark)
				mm_add(store,gmat,wp,Vector3(1.42,1.52,.04),b_rot)
				mm_add(store,trim_mat,wp+Vector3(0,.80,0)+side_dir*.04,Vector3(1.60,.11,.13),b_rot)
				mm_add(store,trim_mat,wp+Vector3(0,-.80,0)+side_dir*.07,Vector3(1.66,.12,.22),b_rot)
				for s_e in [-.74,.74]:
					var ep=wp+side_dir*.04+(b_rot.x*s_e)
					mm_add(store,trim_mat,ep,Vector3(.11,1.62,.13),b_rot)
				mm_add(store,trim_mat,wp+side_dir*.045,Vector3(.06,1.50,.06),b_rot)
				mm_add(store,trim_mat,wp+Vector3(0,.30,0)+side_dir*.045,Vector3(1.40,.06,.06),b_rot)
				# Realistic balcony with slab, railing bars & occasional striped awning.
				if fl>=1 and ((wi+fl+seed_i)%3==0) and (front_face or (along_x and wi%2==0)):
					var bp=Vector3(cx,fl*fh+.10,cz)+side_dir*(half_out+.64)+(Vector3(off,0,0) if along_x else Vector3(0,0,off))
					mm_add(store,ac_mat,bp,Vector3(2.5,.16,1.24),b_rot)
					mm_add(store,rail_mat,bp+Vector3(0,.50,0)+side_dir*.58,Vector3(2.42,.82,.06),b_rot)
					mm_add(store,dark_mat,bp+Vector3(0,.95,0)+side_dir*.59,Vector3(2.52,.06,.09),b_rot)
					for rs in [-1.20,1.20]:
						mm_add(store,dark_mat,bp+Vector3(0,.52,0)+b_rot.x*rs,Vector3(.07,.92,1.20),b_rot)
					if fl<floors-1 and (fl+wi)%2==0:
						for st in range(-3,4):
							mm_add(store,awning_a if st%2==0 else awning_b,bp+Vector3(0,2.55,0)+side_dir*.32+b_rot.x*(st*.33),Vector3(.31,.06,.98),b_rot)
				# Occasional AC unit on upper floors between windows.
				elif fl>=1 and wi==n_win-1 and rng.randf()<.55:
					var ap=wp+Vector3(0,-.35,0)+b_rot.x*1.05+side_dir*.22
					mm_add(store,ac_mat,ap,Vector3(.82,.56,.34),b_rot)
					mm_add(store,dark_mat,ap+side_dir*.18+b_rot.x*-.14,Vector3(.36,.36,.04),b_rot)
	# Corner rain gutters down the full height.
	for sx in [-1.,1.]:
		for sz in [-1.,1.]:
			mm_add(store,steel_mat,Vector3(cx+sx*(w*.5+.08),total_h*.5,cz+sz*(d*.5+.08)),Vector3(.15,total_h,.15),Basis.IDENTITY,true)
	# Roof mechanical elevator penthouse, brick/steel vents and TV antenna.
	mm_add(store,plinth_mat,Vector3(cx+rng.randf_range(-2.,2.),ry+1.25,cz+rng.randf_range(-2.,2.)),Vector3(3.4,2.5,2.8))
	for vi in 2:
		var vp=Vector3(cx+(vi*2-1)*w*.24,ry+.85,cz+rng.randf_range(-d*.2,d*.2))
		mm_add(store,steel_mat,vp,Vector3(1.2,1.5,1.0))
		mm_add(store,dark_mat,vp+Vector3(0,.9,0),Vector3(.6,.55,.6),Basis.IDENTITY,true)
		mm_add(store,steel_mat,vp+Vector3(0,1.22,0),Vector3(.82,.10,.82),Basis.IDENTITY,true)
	var ant_p=Vector3(cx,ry+1.8,cz+d*.25)
	mm_add(store,steel_mat,ant_p,Vector3(.08,3.6,.08),Basis.IDENTITY,true)
	for ai in 4:
		mm_add(store,steel_mat,ant_p+Vector3(0,1.3,ai*.22-.33),Vector3(1.3-ai*.18,.04,.05))

func grocery_store():
	# Proper shop sign mounted flush on the store's front wall fascia (NOT on top of the gas station roof!).
	var fascia=part(-15.,3.55,13.18,9.8,.82,.26,TEAL,0,true)
	for yy in [-.34,.34]:
		box(fascia,0,yy,.14,9.86,.09,.07,IVORY)
	sign_text(fascia,0,0,.17,"ПРОДУКТЫ",.46,IVORY)
	var canopy=part(-15.,3.02,13.85,9.6,.14,1.35,BLUE,0,true)
	lamp(canopy,-2.6,-.06,.35)
	lamp(canopy,2.6,-.06,.35)
	# Crate displays of goods outside the shop entrance.
	for dx in [-18.2,-17.0]:
		var cr=part(dx,.45,13.7,1.0,.85,.82,WOOD,1)
		box(cr,0,.44,0,.88,.08,.70,"d47a32")
	var bin=part(-11.4,.5,13.7,.52,.94,.52,TEAL)
	round_part(bin,0,.49,0,.62,.10,BLACK)

func in_city_building(x:float,z:float,pad:float=1.2)->bool:
	# Keep every tree, shrub and grass tuft strictly outside all houses, shop, gas station and road.
	if absf(x)<7.2: return true
	if x>-21.-pad and x<-5.+pad and z>3.-pad and z<15.+pad: return true # store & gas station
	for row_x in [-29.,24.]:
		for i in 6:
			var bz=-53.+i*14.
			if x>row_x-pad and x<row_x+8.+pad and z>bz-pad and z<bz+10.+pad: return true
	for b in [
		[-18.,-30.],[-18.,-12.],[6.,-30.],[6.,-12.],
		[-46.,-34.],[-46.,-12.],[-46.,10.],
		[40.,-34.],[40.,-12.],[40.,10.],
		[-18.,-58.],[6.,-58.],[-18.,28.],[-18.,50.]
	]:
		if x>b[0]-pad and x<b[0]+12.+pad and z>b[1]-pad and z<b[1]+10.+pad: return true
	return false

func city_park():
	# Positioned cleanly at z=30..54 (3 m clear of house index 12 at z=17..27!).
	var px=26.
	var pz=42.
	# Curbed lawn square with tiled cross walkways.
	g.ground(Vector3(px,-.04,pz),Vector3(24.,.16,24.),"657141")
	for sz in [-12.,12.]:
		box(g.world,px,.10,pz+sz,24.4,.28,.36,"969490",4)
	for sx in [-12.,12.]:
		box(g.world,px+sx,.10,pz,.36,.28,24.4,"969490",4)
	box(g.world,px,.045,pz,23.6,.04,3.2,"969490",4)
	box(g.world,px,.045,pz,3.2,.04,23.6,"969490",4)
	# Tiered stone fountain with clear blue water and spray rim.
	var f_base=part(px,.35,pz,6.2,.68,6.2,"b6b5aa",4,true)
	f_base.get_child(0).hide()
	round_part(f_base,0,0,0,6.2,.68,"b6b5aa",0,4)
	round_part(f_base,0,.38,0,6.5,.14,IVORY)
	round_part(f_base,0,.22,0,5.2,.30,"2b84a6")
	round_part(f_base,0,.92,0,1.25,1.65,"b6b5aa",0,4)
	round_part(f_base,0,1.68,0,2.6,.22,IVORY)
	round_part(f_base,0,1.82,0,2.1,.10,"46a6cc")
	round_part(f_base,0,2.15,0,.36,.75,"9ce4fa",0,5)
	# 4 detailed slatted park benches + waste bins + globe street lamps around the plaza.
	for bi in 4:
		var ang=bi*PI*.5+PI*.25
		var bp=Vector3(px+cos(ang)*6.8,.25,pz+sin(ang)*6.8)
		var bench=part(bp.x,bp.y,bp.z,2.3,.5,.72,DARK,0)
		bench.rotation.y=-ang+PI*.5
		bench.get_child(0).hide()
		for lx in [-.95,.95]:
			box(bench,lx,-.05,0,.10,.45,.62,BLACK)
		for sr in 3:
			box(bench,0,.20,-.18+sr*.18,2.35,.06,.14,WOOD,1)
		for br in 2:
			box(bench,0,.44+br*.20,-.28,2.35,.15,.06,WOOD,1)
		var lamp_p=Vector3(px+cos(ang)*9.6,2.2,pz+sin(ang)*9.6)
		var lp=part(lamp_p.x,lamp_p.y,lamp_p.z,.16,4.4,.16,DARK,0,true)
		lp.get_child(0).hide()
		round_part(lp,0,0,0,.14,4.4,DARK)
		round_part(lp,0,-2.05,0,.34,.32,BLACK)
		round_part(lp,0,2.35,0,.52,.52,"ffe2a4",0,5)
		g.light(lamp_p+Vector3.UP*2.35,"ffd994",7.5,1.2).reparent(lp)
	# Small wooden sandbox & pull-up bars in the corner of the park.
	var sb_x=px-7.2
	var sb_z=pz+7.2
	box(g.world,sb_x,.04,sb_z,3.4,.08,3.4,"c8b387")
	for sz in [-1.75,1.75]: box(g.world,sb_x,.16,sb_z+sz,3.6,.24,.18,WOOD,1)
	for sx in [-1.75,1.75]: box(g.world,sb_x+sx,.16,sb_z,.18,.24,3.6,WOOD,1)
	for px_bar in [px+6.2,px+8.2]:
		part(px_bar,1.25,pz+7.4,.11,2.5,.11,STEEL,0,true)
	box(g.world,px+7.2,2.45,pz+7.4,2.1,.08,.08,STEEL)

func city_greenery():
	if not pines:
		for i in 4: pines.append(plant_mesh(i+92))
	if not grass_mesh: grass_mesh=plant_mesh(749,true)
	var rng=RandomNumberGenerator.new()
	rng.seed=1904
	# Natural green forest floor around the outer city perimeter instead of barren grey ground.
	g.ground(Vector3(-156.,-.20,0.),Vector3(200.,.40,360.),"657141")
	g.ground(Vector3(154.,-.20,0.),Vector3(200.,.40,360.),"657141")
	for side_s in [-1.,1.]:
		g.ground(Vector3(-32.,-.20,side_s*126.),Vector3(52.,.40,124.),"657141")
		g.ground(Vector3(32.,-.20,side_s*126.),Vector3(52.,.40,124.),"657141")
	# Branching multi-layered shrubs (NEVER green cylinders!) planted in curbed beds along the avenue.
	var shrub_spots=[]
	for sz in range(-92,86,10):
		for sx in [-7.6,7.6]:
			if in_city_building(sx,sz,1.1): continue
			shrub_spots.append(Vector3(sx,0.,sz))
			if sz%20==0 and not in_city_building(sx*1.32,sz+2.8,1.5):
				var th=rng.randf_range(7.2,11.8)
				var tr=part(sx*1.32,th*.5,sz+2.8,.38,th,.38,"5c3e2c",8)
				pine(tr,th,hash(Vector2i(int(sx),sz)))
	# Courtyard & outer shrub clusters for rich natural foliage.
	for i in 95:
		var sx=rng.randf_range(-115.,115.)
		var sz=rng.randf_range(-115.,115.)
		if in_city_building(sx,sz,1.8): continue
		if absf(sx-26.)<11. and absf(sz-42.)<11.: continue
		var sh=MeshInstance3D.new()
		sh.mesh=pines[rng.randi()%4]
		sh.position=Vector3(sx,-.18,sz)
		sh.scale=Vector3(4.5,1.6,4.5)*rng.randf_range(.75,1.25)
		sh.rotation.y=rng.randf()*TAU
		sh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.world.add_child(sh)
	# Curb flowerbeds & realistic lush leafy shrubs filling the entire bed.
	for sp in shrub_spots:
		box(g.world,sp.x,.07,sp.z,2.1,.16,2.1,"969490",4)
		box(g.world,sp.x,.11,sp.z,1.82,.10,1.82,"463e30")
		var sh=MeshInstance3D.new()
		sh.mesh=pines[rng.randi()%4]
		sh.position=Vector3(sp.x,-.18,sp.z)
		sh.scale=Vector3(4.6,1.65,4.6)*rng.randf_range(.78,1.08)
		sh.rotation.y=rng.randf()*TAU
		sh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.world.add_child(sh)
	# Lush pines and shrubs inside the city park (at px=26, pz=42, strictly clear of all houses!).
	for sp in [Vector2(16.5,32.5),Vector2(35.5,32.5),Vector2(35.5,42.),Vector2(16.5,51.5),Vector2(35.5,51.5),Vector2(16.5,42.)]:
		var th=rng.randf_range(7.5,12.5)
		var tr=part(sp.x,th*.5,sp.y,.40,th,.40,"5a3d2b",8)
		pine(tr,th,hash(Vector2i(int(sp.x),int(sp.y))))
		var sh=MeshInstance3D.new()
		sh.mesh=pines[rng.randi()%4]
		sh.position=Vector3(sp.x+rng.randf_range(-1.2,1.2),-.15,sp.y+rng.randf_range(-1.2,1.2))
		sh.scale=Vector3(4.2,1.45,4.2)*rng.randf_range(.68,.95)
		sh.rotation.y=rng.randf()*TAU
		sh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.world.add_child(sh)
	# Scattered grass tufts in park & outer greenbelt (strictly excluded from all buildings!).
	var g_spots=[]
	for i in 900:
		var gx=rng.randf_range(15.0,37.0)
		var gz=rng.randf_range(31.0,53.0)
		if absf(gx-26.)<2.2 or absf(gz-42.)<2.2: continue
		if Vector2(gx-26.,gz-42.).length()<3.8: continue
		if in_city_building(gx,gz,1.2): continue
		g_spots.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.55,1.25)),Vector3(gx,.02,gz)))
	for i in 2400:
		var gx=rng.randf_range(-130.,130.)
		var gz=rng.randf_range(-130.,130.)
		if absf(gx)<56. and absf(gz)<64.: continue
		if in_city_building(gx,gz,1.8): continue
		g_spots.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.55,1.35)),Vector3(gx,.0,gz)))
	var gm=MultiMesh.new()
	gm.transform_format=MultiMesh.TRANSFORM_3D
	gm.mesh=grass_mesh
	gm.instance_count=g_spots.size()
	for i in g_spots.size(): gm.set_instance_transform(i,g_spots[i])
	gm.visible_instance_count=int(g_spots.size()*[.3,.65,1.][g.quality])
	var gn=MultiMeshInstance3D.new()
	gn.multimesh=gm
	gn.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.world.add_child(gn)

func flat(x,y,z,floor_id):
	# A clear central path leads to the rooms and the stairwell on the right.
	var variant=absi(int(x*3.+z*5.)+floor_id)%3
	g.furniture(Vector3(x+2.55,y,z+.67),1 if floor_id else 2)
	g.furniture(Vector3(x+5.98,y,z+.67),2 if floor_id else 1)
	g.wall(Vector3(x+4,y,z),4,4,true,4,"c4b897",-1,false)
	# Varied Blender-crafted room interiors placed strictly on solid windowless wall piers!
	# Left wall (x=0, len 10): solid pier z=[3,6] (3.0m wide).
	if variant==0:
		glb_host("kitchen_suite",x+.50,y,z+4.50,.72,2.15,2.60,-PI*.5,Vector3(.65,.94,.86))
	elif variant==1:
		glb_host("sideboard",x+.50,y,z+4.50,.56,2.10,1.95,-PI*.5,Vector3(.95,.96,1.0))
	else:
		glb_host("wardrobe",x+.50,y,z+4.50,.60,2.15,1.68,-PI*.5,Vector3(.95,.96,1.0))
	glb_host("dining_set",x+2.75,y,z+6.35,1.72,.92,1.62,PI*.5 if variant==1 else 0.0,Vector3(.88,.92,.88))
	# Right-front solid pier (x=8, z=[8,10], 2.0m wide) — clear of both windows and front door!
	if variant==0:
		glb_host("bookcase",x+7.55,y,z+8.95,.46,2.22,1.55,PI*.5,Vector3(.90,.96,1.0))
	elif variant==1:
		glb_host("armchair",x+6.45,y,z+8.65,.88,.88,.84,PI*.35)
		glb_host("floor_lamp",x+7.35,y,z+9.35,.42,1.68,.42)
	else:
		glb_host("sideboard",x+7.55,y,z+8.95,.52,2.08,1.72,PI*.5,Vector3(.84,.95,.95))
	if floor_id==0: entrance(x+4,z+10.11)

func entrance(cx,front):
	var at=Vector3(cx,0,front)
	var leaf=part(cx,1.37,front,1.72,2.74,.105,"704832",1)
	leaf.set_meta("hinge",true)
	leaf.set_meta("mount",at+Vector3(-.92,1.37,0))
	leaf.get_child(0).material_override=g.surface("rough_pine_door",2.25,"e2c69f",1.2,.65,.42)
	for side in [-1,1]:
		for yy in [-.6,.6]:
			box(leaf,0,yy,.061*side,1.5,1.04,.04,"986b48",1)
			box(leaf,0,yy,.09*side,1.32,.86,.025,"855a3e",1)
		round_part(leaf,.68,-.05,.13*side,.11,.14,BRASS,1)
		part(cx+.92*side,1.42,front,.13,2.84,.22,"6d533c",1,true)
	part(cx,2.88,front,1.96,.24,.23,"6d533c",1,true)
	g.doors.append({"leaves":[leaf],"at":at,"width":1.05,"hinge_width":1.72,"mount":at+Vector3(-.86,1.37,0),"garage":false,"open":false,"moving":false})

func apartments(x,z):
	for floor_id in range(3):
		var y=4*floor_id
		for xx in [x+2.,x+8.]:
			var porch=part(xx,y+.84,z+10.83,2.76,.17,1.44,PALE,4,true)
			box(porch,0,.51,.66,2.66,.88,.06,TEAL if floor_id%2 else "7b5143")
			for j in range(-6,7):
				box(porch,j*.202,.51,.704,.068,.94,.043,STEEL)
			for h in [.14,1.]:
				box(porch,0,h,.69,2.77,.057,.088,DARK)
				for s in [-1,1]: box(porch,s*1.33,h,.26,.056,.06,.86,DARK)
			for s in [-1,1]:
				box(porch,s*1.33,.54,.69,.066,1.04,.067,IVORY)
			if floor_id==1:
				for j in range(-3,4):
					box(porch,j*.31,1.5,.49,.33,.72,.03,IVORY if j%2 else TEAL)
		for x1 in [x+.1,x+11.9]:
			var gutter=part(x1,y+2,z+10.24,.16,4,.16,STEEL,0,true)
			gutter.get_child(0).hide()
			round_part(gutter,0,0,0,.172,4.,STEEL)
			for yy in [-1.84,1.84]: round_part(gutter,0,yy,0,.21,.11,DARK)
		var ac=part(x+10.57,y+2.21,z+10.29,1.04,.7,.45,PALE)
		round_part(ac,-.16,0,.23,.56,.051,BLACK,1)
		for j in range(-3,4):
			box(ac,j*.068-.16,0,.27,.018,.52,.03,STEEL)
		for j in range(6):
			box(ac,.32,.23-j*.084,.23,.29,.026,.02,DARK)
		for z1 in [z+9.8]:
			for dx in [3]:
				var heater=part(x+dx,y+.42,z1,1.83,.6,.18,"9d9d8e")
				for q in range(13): box(heater,q*.135-.82,0,0,.1,.61,.24,IVORY)
		# Interior partition wall with doorway separating the bedroom (z=0..5.2) from the entrance/living room (z=5.2..10)!
		g.wall(Vector3(x+6,y,z+5.2),6,4,false,4,"c4b897",1,false)
		# Two furnished flats on every floor placed strictly on solid windowless piers:
		# Back wall z=0 piers: x=[3,6] (kitchen) & x=[8,11] (wardrobe); front wall z=10 pier: x=[8,11] (sideboard/bookcase).
		glb_host("kitchen_suite",x+4.46,y,z+.64,2.84,2.15,.74,PI,Vector3(.71,.96,.92))
		glb_host("dining_set",x+3.15,y,z+4.55,1.82,.92,1.68,0.0,Vector3(.92,.96,.92))
		var bed=part(x+9.,y+.38,z+3.20,2.72,.48,2.75,"755843",1)
		box(bed,0,.3,0,2.58,.32,2.61,"bba98e",3)
		box(bed,0,.49,.7,2.62,.12,1.12,"778b83",3)
		for xx in [-.72,.72]: box(bed,xx,.51,-.85,.86,.13,.5,IVORY,3)
		for xx in [-1.65,1.65]: part(x+9.+xx,y+.34,z+2.57, .42,.68,.48,WOOD,1)
		var sofa=part(x+9.,y+.49,z+7.13,3.18,.78,.96,"687c74",3)
		box(sofa,0,.38,-.42,3.18,.72,.15,"778c83",3)
		for xx in [-1.02,1.02]: box(sofa,xx,.05,.16,.95,.48,.78,"7f9187",3)
		var coffee=part(x+9.,y+.33,z+8.45,1.55,.12,.88,WOOD,1)
		for xx in [-.62,.62]: part(x+9.+xx,y+.16,z+8.45,.1,.32,.1,WOOD,1)
		glb_host("sideboard" if floor_id%2==0 else "bookcase",x+9.50,y,z+9.48,1.95,2.10,.55,0.0,Vector3(.92,.95,1.0))
		glb_host("wardrobe",x+9.50,y,z+.55,1.66,2.15,.60,PI,Vector3(.92,.95,1.0))
		glb_host("armchair",x+7.05,y,z+7.95,.88,.90,.84,-PI*.35)
		glb_host("floor_lamp",x+11.20,y,z+8.95,.44,1.72,.44)
		box(g.world,x+3.1,y+.016,z+6.15,4.7,.03,3.2,"873d38",3)
		var ceiling=part(x+6.,y+3.43,z+5.,.25,.1,.25,BRASS)
		round_part(ceiling,0,-.12,0,.49,.15,"ffe0a8",0,5)
		g.light(Vector3(x+6.,y+3.22,z+5.),"ffe3b2",5.8,.7).reparent(ceiling)
	entrance(x+6,z+10.11)
	var awning=part(x+6,3.22,z+10.51,3.15,.21,1.04,BLUE,0,true)
	sign_text(awning,0,0,.56,"ПОДЪЕЗД  1",.19)
	var number=part(x+4.31,2.27,z+10.163,.76,.59,.12,BLUE)
	sign_text(number,0,0,.07,str(8+int(x>0)+int(z<-15)*2),.39)
	for side in [-1,1]:
		var tank=part(x+6+side*2.,12.65,z+4,1.41,1.44,1.1,STEEL,0,true)
		for j in range(5):
			box(tank,0,.15*j-.3,.56,1.16,.082,.12,BLACK)
		round_part(tank,0,1.1,0,.59,1.32,DARK)
		round_part(tank,0,1.85,0,.82,.14,STEEL)
	var mast=part(x+6,13.55,z+8,.08,3.12,.08,STEEL,0,true)
	for i in range(5):
		box(mast,0,1.24,i*.21-.43,1.17-i*.14,.042,.054,STEEL)
	box(mast,0,1.24,0,.042,.04,1.1,STEEL)

func bus_stop():
	var shelter=part(7.5,3.,5.44,3.3,.2,6.,TEAL)
	for z in [-2.84,0,2.84]:
		part(8.91,1.47,5.44+z,.135,2.96,.14,STEEL,0,true)
		if z!=0: part(6.1,1.47,5.44+z,.135,2.96,.14,STEEL,0,true)
	for z in [4.03,6.85]:
		part(8.88,1.55,z,.055,2.53,2.64,GLASS,6)
		part(8.83,1.37,z,.09,.104,2.64,AMBER)
	for z in [2.62,8.26]:
		part(7.5,1.61,z,2.62,2.54,.064,GLASS,6)
		part(7.5,1.4,z,2.67,.115,.08,AMBER)
	for z in [3.54,7.34]:
		part(8.13,.29,z,.54,.58,.14,DARK,0,true)
	for i in 5:
		part(7.84+i*.15,.64,5.44,.135,.125,4.64,WOOD,1)
	for i in range(11):
		box(shelter,0,.115,i*.54-2.7,3.35,.074,.08,PALE)
	var board=part(7.5,3.35,8.38,3.1,.53,.119,BLUE)
	sign_text(board,0,0,.07,"ПЛ.  МИРА",.31)
	var bin=part(6.2,.54,8.99,.61,1.02,.61,TEAL)
	round_part(bin,0,.54,0,.74,.11,BLACK)
	for j in range(7): box(bin,j*.081-.24,0,.31,.047,.97,.04,PALE)

func service():
	var valance=part(-7,4.14,14.16,6.33,.69,.32,RED,0,true)
	for yy in [-.19,.19]:
		box(valance,0,yy,.174,6.36,.057,.06,IVORY,5)
	for x in [-9.91,-4.09]:
		var band=part(x,4.15,9.03,.28,.68,10.12,RED,0,true)
		for yy in [-.18,.18]: box(band,0,yy,0,.29,.054,10.14,IVORY,5)
	for z in [6,12]:
		var island=part(-7,.134,z,4.27,.24,1.7,PALE,4)
		for i in range(10):
			box(island,i*.411-1.85,0,.86,.38,.22,.035,AMBER if i%2 else BLACK)
		var strip=part(-7,3.87,z,4.3,.136,.47,IVORY,5,true)
		g.light(strip.position-Vector3.UP*.51,"ffdec1",6.,1.47).reparent(strip)
		for x in [-8,-6]:
			var display=part(x,1.35,z+.48,.72,.56,.09,BLACK)
			sign_text(display,0,.075,.06,"00.00",.164,"72ffd4")
			sign_text(display,0,-.139,.06,"АИ  92" if x<-7 else "АИ  95",.123,AMBER)
			var lead=Vector3(.39,0,0)
			for p in [Vector3(.56,.31,0),Vector3(.76,.06,0),Vector3(.69,-.91,0),Vector3(.47,-.95,0),Vector3(.41,-.28,0)]:
				pipe(display,lead,p,.049,BLACK)
				lead=p
			box(display,.41,-.21,0,.091,.31,.108,TEAL).rotation.z=-.31
	var price=part(-5,2.55,18.91,1.75,5.1,.41,BLUE,0,true)
	box(price,0,1.93,0,1.86,1.21,.54,RED)
	sign_text(price,0,1.96,.3,"24 ч",.58)
	for i in range(3):
		box(price,0,.78-i*.72,.22,1.65,.65,.09,BLACK)
		sign_text(price,0,.78-i*.72,.28,["92   51.40","95   56.20","ДТ   64.30"][i],.26,AMBER)
	box(g.world,-15,.015,9,9.76,.02,7.82,IVORY).material_override=g.surface("square_tiles",2.4,"fff4da",2.25)
	for x in [-18.64,-16.65]:
		var rack=part(x,1.06,9.7,1.66,2.09,.66,STEEL)
		for i in range(4):
			box(rack,0,i*.48-.91,.19,1.72,.05,.73,IVORY)
			for j in range(7):
				box(rack,j*.214-.641,i*.48-.71,.39,.18,.35,.21,[RED,AMBER,TEAL,BLUE][(j+i)%4])
				box(rack,j*.214-.641,i*.48-.69,.503,.139,.112,.014,IVORY)
	var till=part(-12.64,1.51,10,.73,.37,.43,DARK)
	box(till,0,.24,0,.61,.39,.12,BLACK)
	box(till,0,.24,.075,.52,.31,.024,TEAL,5)
	for x in [-19.23,-10.78]:
		for z in [6,12]:
			part(x,1.38,z,.131,2.76,.131,TEAL,0,true)


func facility():
	for i in range(-6,7):
		var x=i*2
		if i%2==0 and abs(i)>0 and i!=6:
			var fin=part(x,6,6.36,.33,12,.47,"c8c6b8",4,true)
			for dx in [-.112,.112]:
				box(fin,dx,0,.244,.041,11.96,.044,STEEL)
		if i==6: continue
		var cap=part(x,12.3,6.26,2,.44,.64,"8d968d",4,true)
		for j in [-.87,0,.87]:
			box(cap,j,.61,.21,.047,1.16,.05,STEEL)
		for q in range(3):
			box(cap,0,.42+.37*q,.21,2,.052,.055,AMBER)
		if abs(x)<3: continue
		var panel=part(x,3.58,6.31,2,.47,.25,BLUE,0,true)
		box(panel,0,-.22,.14,2,.074,.058,AMBER)
	for i in range(7):
		var stripe=part(16.5+i*5,6.92,-3.77,5,.71,.14,TEAL,0,true)
		box(stripe,0,.47,0,5,.25,.14,BLUE)
		box(stripe,0,-.47,0,5,.086,.14,STEEL)
	for i in range(7):
		var mast=part(-10,5.8+i*6,-9,3.78,.19,3.78,STEEL)
		mast.set_meta("ring",true)
		mast.get_child(0).hide()
		round_part(mast,0,0,0,3.79,.19,DARK)
		for j in 14:
			var a=j*TAU/14
			var x=1.86*cos(a)
			var z=1.86*sin(a)
			box(mast,x,.48,z,.055,1,.055,STEEL)
			for dy in [.54,.93]:
				pipe(mast,Vector3(x,dy,z),Vector3(cos(a+TAU/14)*1.86,dy,sin(a+TAU/14)*1.86),.05,AMBER)
		if i>1:
			for j in [-.3,.3]:
				box(mast,j,-2.98,1.76,.056,6,.056,STEEL)
			for j in 18: box(mast,0,-j*.331,1.76,.65,.044,.05,STEEL)
	for i in range(12):
		var post=part(14.5,1.24,i*2.5+7,.094,2.48,.094,STEEL,0,true)
		for j in range(10): box(post,0,0,.25*j,.04,2.37,.03,BLUE)
		for y in [-.84,.85,1.14]: box(post,0,y,1.25,.054,.055,2.5,DARK)
	for i in range(-3,4):
		var ledge=part(-7+i*1.48,3.82,14.55,1.48,.16,.88,BLUE,0,true)
		box(ledge,0,-.1,.41,1.48,.054,.1,TEAL,5)
	for x in [-8.22,-5.78]:
		var jamb=part(x,1.51,14.51,.24,3.02,.21,"637a83",0,true)
		for i in 6:
			box(jamb,0,.36*i-1.26,.119,.234,.134,.032,AMBER).rotation.z=.45
	for x in [-2.,2.]:
		var jamb=part(x,1.53,6.4,.68,3.06,.45,BLUE)
		for i in 7:
			box(jamb,0,.41*i-1.23,.246,.64,.193,.025,AMBER).rotation.z=.34
		lamp(jamb,0,1.77,.33)
	for i in range(-2,3):
		var duct=part(1.18*i,3.78,6.74,1.18,.37,1.42,TEAL)
		box(duct,0,-.21,.61,1.18,.057,.09,STEEL)
	var plate=part(0,3.24,6.4,2.52,.57,.14,BLUE)
	sign_text(plate,0,0,.094,"ЦЕНТРАЛЬНЫЙ ЗАЛ",.202)
	for j in range(-6,7):
		var x=j*1.93
		if abs(j)<=1: continue
		var block1=part(x,.47,20.22,1.79,.79,.19,BLUE)
		for n in range(4): box(block1,n*.381-.55,0,.101,.212,.68,.025,AMBER).rotation.z=-.41
	for s in [-1,1]:
		gallery(s)
	control_room()
	central_hall()

func gallery(s):
	for j in range(5):
		var z=-12.+j*4
		var frame=part(11.78*s,4.88,z,3.85,.29,4.,STEEL,0,true)
		for i in range(8):
			box(frame,-1.89*s,.68,i*.493-1.72,.051,1.32,.05,AMBER)
		for h in [.43,.85,1.31]:
			box(frame,-1.89*s,h,0,.062,.063,4,AMBER)
		pipe(frame,Vector3(0,-2,0),Vector3(-1.86*s,-.21,0),.146,STEEL)
		box(frame,-.32*s,-.22,0,.28,.06,2.9,"cef7f9",5)
		for i in range(2):
			var line=Vector3(1.24*s,-2.-i*.69,0)
			pipe(frame,line-Vector3.BACK*2,line+Vector3.BACK*2,.34 if i else .45,TEAL if i else "a2a7a2")
			for zz in [-1.31,1.31]:
				round_part(frame,line.x,line.y,zz,.53,.13,DARK,1)
		var gantry=part(10.73*s,9.7,z,.48,1.01,4,AMBER,0,true)
		box(gantry,0,.43,0,.92,.126,4.04,DARK)
		for i in range(6):
			box(gantry,-.26*s,0,i*.59-1.47,.031,.76,.18,BLACK).rotation.x=.44
		if j%2==0:
			var board=part(10.49*s,2.94,z+.55,.91,.88,.104,BLUE)
			sign_text(board,0,0,.065,"0"+str(j+1),.48)

func control_room():
	box(g.world,-7,.014,10.3,9.78,.046,7.67,IVORY).material_override=g.surface("square_tiles",2.32,"bdc7b9",2.44)
	for i in range(9):
		var panel=part(-11+i,2.73,7.31,.99,.52,.093,"264a51")
		sign_text(panel,0,.14,.06,"БЛОК   "+str(10+i),.109)
		for a in range(4):
			var x=a*.22-.33
			round_part(panel,x,-.085,.073,.189,.072,BLACK,1)
			round_part(panel,x,-.085,.111,.158,.019,IVORY,1)
			box(panel,x,-.085,.14,.017,.108,.012,RED).rotation.z=sin(i+.5*a)*1.37
		var stand=part(-11+i,1.56,8.69,.93,.45,.24,BLUE)
		stand.rotation.x=-.23
		if i%3==0:
			box(stand,0,0,.14,.69,.36,.069,BLACK)
			for j in range(11):
				box(stand,j*.05-.25,sin(j*1.48)*.061,.18,.061,.025,.017,"70e6a9",5)
		else:
			for j in range(5):
				round_part(stand,j*.163-.32,.076,.125,.121,.056,IVORY,1)
				box(stand,j*.163-.32,-.09,.15,.063,.124,.08,RED if j%2 else DARK)
	for x in [-10.46,-7,-3.75]:
		var chair=part(x,.54,10.39,.76,.18,.71,"644931")
		round_part(chair,0,-.29,0,.105,.54,STEEL)
		for a in range(4): box(chair,0,-.46,0,.79,.067,.077,STEEL).rotation.y=a*PI/4
		box(chair,0,.451,.32,.753,.75,.13,"493831")
		var tube=part(x,3.78,10,.52,.21,4.7,STEEL)
		for dx in [-.14,.14]: box(tube,dx,-.13,0,.132,.091,4.4,"f2ffe7",5)

func central_hall():
	for j in range(48):
		var a=j*TAU/48
		var x=sin(a)*6.43
		var z=cos(a)*6.43-4
		var edge=part(x,.26,z,.86,.54,.57,"56676a",0,true)
		edge.rotation.y=a
		box(edge,0,.286,0,.849,.075,.48,AMBER if j%2 else BLACK)
		for xx in [-.316,.316]: round_part(edge,xx,.34,0,.086,.06,STEEL)
		if j%6==0: sign_text(edge,0,0,.31,"0"+str(int(j/6)+1),.22)
	for j in range(-4,5):
		var beam=part(j*2,9.79,-2,2.,.42,2.71,AMBER)
		box(beam,0,.64,1.23,.068,1.24,.063,STEEL)
		for h in [.62,1.11]:
			box(beam,0,h,1.22,2.,.05,.05,AMBER)
		for k in range(4):
			box(beam,k*.45-.69,-.23,1.34,.19,.55,.08,DARK).rotation.z=.39
	var motor=part(2,8.54,-1.89,2.53,1.1,2.3,RED)
	box(motor,0,.074,1.19,2.27,.79,.091,BLUE)
	sign_text(motor,0,.074,1.25,"КРАН  № 2",.312)
	for s in [-1,1]:
		round_part(motor,s*.47,-1.7,0,.041,2.94,BLACK)
		round_part(motor,s*.5,-3.03,0,.27,.13,STEEL,1)
	box(motor,0,-3.17,0,1.53,.48,.57,AMBER)
	for i in range(4):
		box(motor,i*.35-.5,-3.15,.295,.19,.48,.017,DARK).rotation.z=.39
	for i in range(7):
		var t=PI*i/6.
		pipe(motor,Vector3(.3*cos(t),-3.62-.32*sin(t),0),Vector3(.3*cos(t+.5),-3.62-.32*sin(t+.5),0),.106,STEEL)
	for x in [-6,0,6]:
		for i in range(5):
			var rail=part(x,11.61,i*3.6-11.,.089,.19,3.6,DARK,0,true)
			box(rail,0,-.13,0,.47,.076,3.34,"b7f4ff",5)


func sedan(b,c):
	var rubber="15181c"
	var chrome="c3c3b8"
	var glass="27424c"
	# Sheet panels around a hollow cabin. Three separate floor sections.
	for z in [-1.3,0.,1.3]:
		box(b,0,.388,z,1.69,.14,1.302,rubber).set_meta("vehicle_zone","floor")
	for side in [-1,1]:
		for z in [-1.5,-.5,.5,1.5]:
			box(b,.825*side,.694,z,.12,.51,.998,c)
		for z in [-.36,.71]:
			box(b,side*.774,1.247,z,.045,.555,1.055,glass)
		for z in [-.06,.81]:
			box(b,.39*side,.572,z,.62,.22,.52,"373137")
			box(b,.39*side,.84,z+.21,.61,.58,.13,"494247")
		box(b,0,.69,side*1.93,1.55,.47,.13,c)
	box(b,0,.658,-1.43,1.05,.39,.78,STEEL).set_meta("vehicle_zone","motor")
	box(b,0,.92,-1.42,1.68,.094,1.17,c).rotation.x=-.05
	box(b,0,.94,1.59,1.66,.089,.81,c).rotation.x=.05
	box(b,0,1.235,-.77,1.57,.683,.064,glass).rotation.x=.51
	box(b,0,1.233,1.11,1.55,.682,.061,glass).rotation.x=-.52
	box(b,0,1.558,.17,1.645,.08,1.662,c)
	box(b,0,1.601,.17,1.507,.039,1.53,c)
	for s in [-1,1]:
		box(b,s*.789,1.227,-.769,.068,.71,.071,c).rotation.x=.51
		box(b,s*.789,1.23,1.114,.072,.709,.145,c).rotation.x=-.52
		box(b,s*.791,1.234,.23,.052,.628,.085,BLACK)
		box(b,s*.806,1.234,.238,.031,.628,.032,chrome)
		box(b,s*.809,.972,.17,.061,.055,2.37,chrome)
		box(b,s*.881,.65,0,.045,.038,3.94,chrome)
		for z in [-.97,.25,1.24]:
			box(b,s*.888,.721,z,.012,.437,.018,BLUE)
		for z in [.08,1.03]:
			box(b,s*.904,.856,z,.059,.047,.171,chrome)
		box(b,s*.93,1.04,-.73,.255,.127,.105,BLACK)
		box(b,s*.96,1.041,-.67,.18,.091,.024,STEEL)
		for z in [-1.284,1.284]:
			round_part(b,s*.813,.352,z,.695,.242,rubber,2)
			round_part(b,s*.938,.352,z,.466,.034,STEEL,2)
			round_part(b,s*.956,.352,z,.352,.035,BLACK,2)
			round_part(b,s*.977,.352,z,.271,.035,chrome,2)
			for j in range(7):
				round_part(b,s*.984,.352+.173*sin(j*TAU/7),z+.173*cos(j*TAU/7),.055,.023,chrome,2)
		for z in [-2.,2.]:
			if s==1: box(b,0,.42,z,1.859,.132,.161,chrome)
			if s==1: box(b,0,.44,z*1.043,1.85,.056,.018,BLACK)
			box(b,s*.566,.44,z*1.048,.093,.224,.087,rubber)
		round_part(b,s*.661,.748,-2.012,.337,.035,BLACK,1)
		round_part(b,s*.661,.748,-2.041,.289,.04,chrome,1)
		round_part(b,s*.661,.748,-2.067,.234,.033,"ffedbf",1,5)
		box(b,s*.658,.555,-2.018,.26,.062,.061,"f58d22",5)
		box(b,s*.642,.693,2.013,.435,.247,.043,BLACK)
		box(b,s*.58,.693,2.041,.239,.206,.036,RED)
		box(b,s*.794,.693,2.041,.123,.206,.036,"e67918")
		box(b,s*.36,1.051,-.919,.502,.024,.036,BLACK).rotation.z=.18
	box(b,0,.733,-2.024,.966,.39,.036,BLACK)
	for i in 7: box(b,0,.59+i*.05,-2.049,.959,.016,.017,chrome)
	box(b,0,.74,-2.071,.104,.179,.024,RED)
	for s in [-1,1]:
		box(b,0,.511,2.127*s,.603,.139,.033,IVORY)
		sign_text(b,0,.514,2.15*s,"К 048 ТА",.092,BLACK).rotation.y=PI if s==-1 else 0.
	round_part(b,-.57,.27,1.991,.088,.389,STEEL,1)

func equipment(b,i):
	var metal="838b90"
	for j in 4:
		box(b,-.062,-.155+j*.032,.014,.068,.03,.118,"534034")
	box(b,0,-.166,.016,.146,.032,.175,BLACK)
	if i==0:
		var last=Vector3(0,.279,0)
		for j in range(1,11):
			var theta=j*.254
			var point=Vector3(0,.279+.061*sin(theta),-.061+.061*cos(theta))
			pipe(b,last,point,.045,"a83122" if j<=6 else metal)
			last=point
		for x in [-.012,.012]:
			box(b,x,.279,-.125,.019,.089,.032,metal).rotation.x=.42
		for j in range(9):
			round_part(b,0,-.053-j*.021,0,.055,.016,BLACK)
		round_part(b,0,.174,0,.049,.018,"f9bd38")
		round_part(b,0,.195,0,.049,.006,BLACK)
		for j in range(5):
			box(b,-.021,.05+.034*j,0,.004,.027,.009,"a8553b")
	if i==3:
		for s in [-1,1]:
			box(b,0,.34,.16*s,.148,.154,.042,metal)
			box(b,0,.34,.087*s,.164,.173,.012,AMBER)
		for j in 11: round_part(b,0,.03-.023*j,0,.056,.017,BLACK)
	if i in [1,2,4]:
		for j in range(6):
			box(b,0,.029,-.345-j*.026,.132,.107,.009,BLACK)
		for s in [-1,1]: box(b,s*.047,.096,-.127,.014,.055,.084,metal)
		for j in range(4): box(b,0,.079,.065-j*.042,.089,.022,.014,BLACK)
		if i==1:
			box(b,0,.014,-.422,.134,.081,.211,WOOD,1)
			for j in range(4):
				round_part(b,-.057,.017,-.175+j*.044,.018,.014,metal,2)
			for j in range(3): box(b,-.042,-.168,-.183-j*.038,.012,.184,.016,metal).rotation.x=.32
		if i in [2,4]:
			for z in [-.56,-.41,-.086,.032]:
				round_part(b,0,.022,z,.211,.035,BLACK,1)
			round_part(b,0,.022,-.52,.198,.062,AMBER,1)
			pipe(b,Vector3(-.078,.008,-.135),Vector3(-.13,-.152,.046),.037,RED)
	if i==5:
		for j in 5: round_part(b,0,j*.035-.068,0,.157,.009,BLACK)
		for j in range(8):
			var a=j*TAU/8
			box(b,.076*sin(a),0,.076*cos(a),.008,.179,.009,BLACK)
		round_part(b,0,.14,0,.063,.054,metal)
		box(b,-.041,.156,0,.144,.027,.048,metal)
		box(b,-.105,.08,0,.022,.166,.046,metal).rotation.z=-.19
	if i==7:
		# High-power industrial plasma/laser cutter.
		box(b,0,.01,-.26,.14,.14,.42,metal)
		box(b,0,.01,-.49,.09,.09,.16,BLACK)
		round_part(b,0,.01,-.59,.065,.07,"38e8ff",1,5)
		for j in 4:
			box(b,0,.09,-.14-j*.08,.11,.025,.03,"38e8ff",5)
		box(b,0,.06,-.02,.15,.03,.12,AMBER)

