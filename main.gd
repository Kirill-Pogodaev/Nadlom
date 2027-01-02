extends Node3D
const WOOD="a76539"
const WHITE="efe5c8"
const DARK="292f32"
const RED="b43223"
const BLUE="428b95"
const ROCK="a4a29a"
const GLASS="89ccdb"
const GOLD="ffc446"
const MAPS=["Дом в лесу","Город","ЧАЭС","Корабль","Карьер","Лесоруб","Доставка в шторм","Шахта","Война","Гонка по бездорожью"]
var mission=null
var ship
var harbour=null
var fluid
var ladder_hold=null
var ladder_detach=0.
var swimming=false
var underwater=false
var sea_boundary
var flying=false
var cam_yaw=0.
var cam_pitch=.28
var cam_dist=28.
var car_dist=5.4
var patch_angle=0.
var patch_euler=Vector3.ZERO
var patch_ghost:MeshInstance3D=null
const NAMES=["Лом","АК-47","Огнемёт","Кувалда","Ракетница","Граната","Доска","Лазер","Топор"]
var laser_beams=[]
var active_laser:MeshInstance3D=null
var active_laser_halo:MeshInstance3D=null
var laser_tick=0.
var world
var ui
var player
var player_model:Node3D=null
var player_in_view:=false
var camera
var hand
var hud
var page_id=0
var pc_mode=false
var doors=[]
var step_out=0.
var step_normal=Vector3.BACK
var blast_velocity=Vector3.ZERO
var blast_lock=0.
var art
var batches={}
var quality=1
var fluid_quality=0
var fluid_threads=0
var settings_return_page=0
var fluid_particle_limit=105
const HOLD_COUNTS=[20000,28000,42000,64000,96000]

func water_profile():
	return clampi([70,105,150,220,320].find(fluid_particle_limit),0,4)
var fluid_hz=20
var level=-1
var sim_paused=false
const TIME_SPEEDS=[1.0,0.8,0.5]
var time_mode:int=0
var manual_time_scale:float=0.25
var paused_vels={}
var debris_meter
var slot=0
var cooldown=0.
var clock=0.
var riding=null
var driving_ship=false
var cars=[]
var ladders=[]
var burning={}
var parts={}
var dirty=false
var scraps=[]
var fracture
var heat={}
var fire_age={}
var shots=[]
var trees={}
var forest_cell:=Vector3i(0,0,-1)
var mats={}
var shapes={}
var meshes={}
var sounds=[]
var speed=0.
var pitch=0.
var sun
var meltdown=false
var road_surface
var lost_trees={}
var demo=false
var blasts=[]
var tick=0.
var active=false

func _ready():
	# Opt in only at fragment roots. Camera, vehicles, ship and particles
	# keep their original update and rendering schedules.
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i in 9:
		var wav=AudioStreamWAV.new()
		wav.mix_rate=22050
		var data=PackedByteArray()
		var smooth=0.
		for j in int([.16,.26,.3,.25,.42,.12,.95,.35,.17][i]*22050):
			var t=j/22050.
			smooth=lerp(smooth,randf_range(-1.,1.),[.64,.47,.12,.31,.15,.7,.07,.84,.36][i])
			var hz=[510,107,44,86,54,330,38,2300,67][i]
			data.append(int((smooth*83+sin(t*TAU*hz/(1.+t*3.))*25)*exp(-t*[23,19,8,16,7,36,4,12,26][i]))&255)
		wav.data=data
		sounds.append(wav)
	ui=CanvasLayer.new()
	add_child(ui)
	get_viewport().size_changed.connect(center_menu)
	art=preload("res://details.gd").new(self)
	var cfg=ConfigFile.new()
	if cfg.load("user://prefs.cfg")==OK:
		quality=clampi(cfg.get_value("video","quality",1),0,2)
		fluid_quality=clampi(cfg.get_value("fluid","quality",0),0,2)
		fluid_threads=clampi(cfg.get_value("fluid","threads",0),0,8)
		fluid_particle_limit=clampi(cfg.get_value("fluid","particles",105),70,320)
		fluid_hz=clampi(cfg.get_value("fluid","hz",20),10,30)
	if not OS.has_feature("editor"):
		platform_select()
		return
	if "--stress" in OS.get_cmdline_user_args():
		await preload("res://stress.gd").new().run(self)
	elif "--ui" in OS.get_cmdline_user_args():
		await menu_test()
	elif "--fx" in OS.get_cmdline_user_args():
		demo=true
		start(0)
		equip(2)
		flash(Vector3(0,1,6),6)
		for j in 6:
			puff(Vector3(randf_range(-1.,1.),1.,6.1),"ff6216",1.,Vector3(0,2,0),8.,true)
			puff(Vector3(randf_range(-1.,1.),2.25,6.1),"514941",1.4,Vector3(1.,2.,0),8.)
		for j in 3: await RenderingServer.frame_post_draw
		get_tree().quit()
	elif "--inspect" in OS.get_cmdline_user_args():
		demo=true
		for i in 3:
			start(i)
			for j in 3: await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("/tmp/play%d.png"%i)
			if i==0:
				for d in doors: move_door(1.,d)
				camera.global_position=Vector3(11.13,1.74,4.99)
				camera.look_at(Vector3(12,1.41,-1.3))
			if i==1:
				camera.global_position=Vector3(-2.91,1.85,15.2)
				camera.look_at(Vector3(-8,1.85,8))
			if i==2:
				camera.global_position=Vector3(5,2.6,4.)
				camera.look_at(Vector3(0,2,-4))
			ui.hide()
			hand.hide()
			for j in 3: await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("/tmp/inside%d.png"%i)
			ui.show()
		get_tree().quit()
	elif "--photos" in OS.get_cmdline_user_args():
		demo=true
		for i in 3:
			start(i)
			ui.hide()
			hand.hide()
			camera.global_position=[Vector3(7.7,4.3,16.52),Vector3(16,8.75,23.5),Vector3(25,15,39)][i]
			camera.look_at([Vector3(3.7,2,2.35),Vector3(0,3.,0),Vector3(0,11,-2)][i])
			for j in 3: await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://map%d.png"%i)
		get_tree().quit()
	elif "--walk" in OS.get_cmdline_user_args():
		await walk_tests()
	elif "--test" in OS.get_cmdline_user_args():
		await tests()
	else: platform_select()

func sound(i,p):
	var a=AudioStreamPlayer3D.new()
	world.add_child(a)
	a.position=p
	a.stream=sounds[i]
	a.pitch_scale=randf_range(.9,1.1)
	a.finished.connect(a.queue_free)
	a.play()

# Shared photographic materials. Scale is the repeat distance in metres.
func surface(name,meter,tint="ffffff",power=1.,roughness=.82,bump=.64,ground_plane=false):
	var key=[name,meter,tint,power,roughness,bump,ground_plane]
	if mats.has(key): return mats[key]
	var m=ShaderMaterial.new()
	m.shader=preload("res://surface.gdshader")
	m.set_shader_parameter("paint",load("res://textures/"+name+"_diff.jpg"))
	m.set_shader_parameter("bump",load("res://textures/"+name+"_nor.jpg"))
	m.set_shader_parameter("stain",Color(tint))
	m.set_shader_parameter("meter",meter)
	m.set_shader_parameter("power",power)
	m.set_shader_parameter("finish",roughness)
	m.set_shader_parameter("relief",bump)
	m.set_shader_parameter("enamel",roughness<.55)
	m.set_shader_parameter("landscape",ground_plane)
	mats[key]=m
	return m

func material(c,k):
	var key=c+str(k)
	if mats.has(key): return mats[key]
	var m
	if k==1:
		match c:
			"534c46": m=surface("grey_roof_01",3.1,"baceea",.76,.79,1.1)
			"bd9861","b5ab86": m=surface("painted_plaster_wall",1.92,"e4cd9e",1.17)
			"876340": m=surface("weathered_plank_siding",3.8,"e5d6ad",2.1)
			"a76539": m=surface("weathered_plank_siding",2.35,"ffcf99",3.25,.69,1.)
			_: m=surface("wood_floor_worn",2.2,c,2.25)
	elif k==2:
		m=surface("brick_wall_005",2.33,"edbaa1" if c!="ce9770" else "fcefce",1.08,.8,1.05) if c!="aa694f" else surface("red_brick_03",1.89,"ffdbc7",1.36,.75,1.05)
	elif k==4:
		match c:
			"657141": m=surface("grass_ground",4.65,"b6f799",1.5,.96,1.35,true)
			"42474b": m=surface("asphalt_02",5.6,"d4dbff",.77,.85,.7,true)
			"818274","777972","55595a": m=surface("concrete_floor_worn_001",5.7,"f3eddd",2.1,.86,.8,true)
			"917b5e","969490": m=surface("concrete_wall_004",2.4,"c9bdae",1.2)
			"b6b5aa","8f8884": m=surface("concrete_wall_004",3.45,"edf1ea",1.53,.82,.89)
			_: m=surface("concrete_wall_007",2.7,c,1.95,.74,.85)
	elif k==8: m=surface("pine_bark",1.83,"f1d2bf",.95,.88,1.22)
	elif k==3: m=surface("square_tiles",.84,c,3.4,.89,.19)
	else:
		m=StandardMaterial3D.new()
		m.albedo_color=Color(c)
		m.roughness=.71
		if c in [DARK,ROCK,BLUE,"838b90","c3c3b8","56676a","19232b"]:
			m.metallic=.42
			m.roughness=.36
		if c==GLASS or c=="27424c":
			m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color=Color(.61,.83,.88,.105 if c==GLASS else .22)
			m.roughness=.12
			m.metallic=.04
		if k==5:
			m.emission_enabled=true
			m.emission=Color(c)
			m.emission_energy_multiplier=2.6
		elif m.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED:
			# Only plain, opaque colours constructed here are interchangeable.
			# Per-instance colours are linear on the Mobile renderer.
			var palette=["instance_tint",m.metallic,m.roughness]
			if not mats.has(palette):
				var common=m.duplicate()
				common.albedo_color=Color.WHITE
				common.vertex_color_use_as_albedo=true
				common.vertex_color_is_srgb=false
				mats[palette]=common
			m.set_meta(&"instance_tint",mats[palette])
	mats[key]=m
	return m

# Combine static boxes by material and sector. Keep collisions and support
# edges separate so one damaged metre can disappear independently.
func batch_structures(first=0):
	var groups={}
	var cube=BoxMesh.new()
	var animated=[]
	for d in doors: animated.append_array(d.leaves)
	for index in range(first,world.get_child_count()):
		var body=world.get_child(index)
		if not body is StaticBody3D or not body.has_meta("kind") or body in animated or body.get_meta("kind")==8: continue
		var cell=(body.position/12.).floor()
		for n in body.get_children():
			if not n is MeshInstance3D or not n.visible or not n.mesh is BoxMesh: continue
			var mat=n.material_override
			if mat is StandardMaterial3D and mat.transparency!=0 and (level!=1 or body.get_meta("kind")!=6): continue
			var key=[cell,mat]
			if not groups.has(key): groups[key]=[]
			groups[key].append(n)
	for key in groups:
		var items=groups[key]
		if items.size()<5: continue
		var batch=MultiMeshInstance3D.new()
		var multi=MultiMesh.new()
		multi.mesh=cube
		multi.transform_format=MultiMesh.TRANSFORM_3D
		multi.instance_count=items.size()
		batch.material_override=key[1]
		batch.multimesh=multi
		world.add_child(batch)
		for i in items.size():
			var n=items[i]
			var body=n.get_parent()
			var t=n.global_transform.scaled_local(n.mesh.size)
			multi.set_instance_transform(i,t)
			if not batches.has(body): batches[body]=[]
			if level==1:
				# Keep a recipe, not a second render node for every window and brick.
				# The original mesh resource is shared. Recreate it only on damage.
				batches[body].append([multi,i,t.origin,n.mesh,n.transform,key[1],n.visibility_range_end,n.get_index()==0])
				n.free()
			else:
				batches[body].append([multi,i,t.origin,n])
				n.hide()

func unbatch(body,restore=false):
	if not batches.has(body): return
	for item in batches[body]:
		item[0].set_instance_transform(item[1],Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.00001),item[2]))
		if not restore: continue
		if item.size()==4:
			item[3].show()
		else:
			var n=MeshInstance3D.new()
			n.mesh=item[3]
			n.transform=item[4]
			n.material_override=item[5]
			n.visibility_range_end=item[6]
			body.add_child(n)
			if item[7]: body.move_child(n,0)
	batches.erase(body)

func local_mat(c,k):
	var key=["local",c,k]
	if mats.has(key): return mats[key]
	var base=material(c,k)
	if base is ShaderMaterial:
		var lm=base.duplicate()
		lm.set_shader_parameter("local_rubble",true)
		mats[key]=lm
		return lm
	mats[key]=base
	return base

func mesh(parent,p,s,c,k=0,form=0):
	var n=MeshInstance3D.new()
	var key=[s,form]
	if not meshes.has(key):
		var m
		if form:
			m=CylinderMesh.new()
			m.radial_segments=10 if form==2 else 24
			# Straight walls use the same end circles, UVs and radial normals.
			# Keep all axial segments on cones and heavily displaced surfaces.
			if form==1:m.rings=0
			m.top_radius=0. if form==2 else s.x*.5
			m.bottom_radius=s.x*.5
			m.height=s.y
		else:
			m=BoxMesh.new()
			m.size=s
		meshes[key]=m
	n.mesh=meshes[key]
	n.material_override=local_mat(c,k) if (parent is RigidBody3D or parent is CharacterBody3D or parent is AnimatableBody3D) else material(c,k)
	n.position=p
	parent.add_child(n)
	if s.length()<1.: n.visibility_range_end=20+quality*10
	return n

func shape(b,s,p=Vector3.ZERO):
	if not shapes.has(s):
		var box=BoxShape3D.new()
		box.size=s
		shapes[s]=box
	var col=CollisionShape3D.new()
	col.shape=shapes[s]
	col.position=p
	b.add_child(col)

# Material codes: wood, brick, textile, concrete, light, glass, fuel, tree.
func _block_body(p,s,c,k):
	var b=StaticBody3D.new()
	world.add_child(b)
	b.position=p
	b.set_meta("size",s)
	b.set_meta("kind",k)
	b.set_meta("color",c)
	b.set_meta("hp",[80,32,85,18,115,10,1,25,65][k])
	return b

func block(p,s,c,k=1,structural=false):
	var b=_block_body(p,s,c,k)
	mesh(b,Vector3.ZERO,s,c,k)
	shape(b,s)
	if structural:
		parts[b]=[]
		# Floors and large structural pieces occlude entire rooms. Avoid a
		# second culling volume for every single metre of city wall.
		if k not in [5,6] and s.length()>(2.2 if level==1 else 1.25):
			var oc=OccluderInstance3D.new()
			var volume=BoxOccluder3D.new()
			volume.size=s*.95
			oc.occluder=volume
			b.add_child(oc)
	return b

func ground(p,s,c):
	var b=StaticBody3D.new()
	world.add_child(b)
	b.position=p
	mesh(b,Vector3.ZERO,s,c,4)
	shape(b,s)
	return b

func wall(p,length,h,side,k,c,door=-1,windows=true,wallpaper="",in_sign=0.0):
	for x in length:
		for y in h:
			if (x in [door,door+1] or (level==0 and p==Vector3(9,0,4) and x in [3,4])) and door>=0 and y<3: continue
			var glass=windows and x%5 in [1,2] and y%4 in [1,2] and abs(x-door)>1
			var depth=.035 if glass else .24
			var s=Vector3(depth,1,1) if side else Vector3(1,1,depth)
			var at=p+Vector3(0,y+.5,0)+(Vector3.BACK if side else Vector3.RIGHT)*(x+.5)
			var b=block(at,s*.998,GLASS if glass else c,6 if glass else k,true)
			b.set_meta("panel",true)
			if glass:
				# Only frame the outer perimeter of a contiguous opening.
				for edge in [-1,1]:
					if y%4+edge not in [1,2]:
						mesh(b,Vector3(0,.475*edge,0),Vector3(s.x,.05,s.z),WHITE)
					var adj=x+edge
					if adj<0 or adj>=length or adj%5 not in [1,2] or abs(adj-door)<=1:
						var offset=(Vector3.BACK if side else Vector3.RIGHT)*(.475*edge)
						mesh(b,offset,Vector3(.24,1,.05) if side else Vector3(.05,1,.24),WHITE)
			else:
				if y%4==3:
					mesh(b,Vector3(0,.33,0),Vector3(s.x+.06,.14,s.z+.06),WHITE if k==1 else DARK)
				if wallpaper!="" and absf(in_sign)>0.5:
					var wp_off=Vector3(in_sign*(depth*.5+.009),0.,0.) if side else Vector3(0.,0.,in_sign*(depth*.5+.009))
					var wp_sz=Vector3(.014,.996,.996) if side else Vector3(.996,.996,.014)
					var wp=mesh(b,wp_off,wp_sz,wallpaper,1)
					wp.material_override=surface("painted_plaster_wall",1.45,wallpaper,1.12,.86,.28)
					if y%4==0:
						var bb_off=Vector3(in_sign*(depth*.5+.022),-.435,0.) if side else Vector3(0.,-.435,in_sign*(depth*.5+.022))
						var bb_sz=Vector3(.022,.12,.998) if side else Vector3(.998,.12,.022)
						mesh(b,bb_off,bb_sz,WHITE,0)

func room(p,w,d,h,k,c,door,windows=true,wallpaper=""):
	wall(p,w,h,false,k,c,-1,windows,wallpaper,1.0)
	wall(p+Vector3(0,0,d),w,h,false,k,c,door,windows,wallpaper,-1.0)
	wall(p,d,h,true,k,c,-1,windows,wallpaper,1.0)
	wall(p+Vector3(w,0,0),d,h,true,k,c,-1,windows,wallpaper,-1.0)

func slab(p,w,d,k,c,hole=false,opening=Vector2i(-1,-1)):
	for x in range(0,w,2):
		for z in range(0,d,2):
			if Vector2i(x,z)==opening: continue
			if hole and x==w/2-1 and z==4: continue
			block(p+Vector3(x+1,.1,z+1),Vector3(2,.2,2),c,k,true).set_meta("panel",true)

func ladder(p,h,angle=0.,landing=Vector3.ZERO):
	var pieces=[]
	var normal=Vector3.BACK.rotated(Vector3.UP,angle)
	for x in [-.43,.43]:
		var rail=block(p+Vector3(x,h*.5,0).rotated(Vector3.UP,angle),Vector3(.09,h,.12),DARK,0,true)
		rail.rotation.y=angle
		pieces.append(rail)
	for i in int(h*3):
		var rung=block(p+Vector3(0,i/3.+.2,0).rotated(Vector3.UP,angle),Vector3(.88,.065,.1),WHITE,0,true)
		rung.rotation.y=angle
		pieces.append(rung)
	for b in pieces: b.set_meta("ladder",true)
	if landing==Vector3.ZERO: landing=normal if level==0 else -normal
	ladders.append([p,h,pieces,normal,landing])

func label3(p,txt,size,c):
	var l=Label3D.new()
	world.add_child(l)
	l.position=p
	l.text=txt
	l.font_size=64
	l.pixel_size=size/64.
	l.modulate=Color(c)
	l.outline_size=3
	return l

func light(p,c,r,e):
	var l=OmniLight3D.new()
	world.add_child(l)
	l.position=p
	l.light_color=Color(c)
	l.omni_range=r
	l.light_energy=e
	l.distance_fade_enabled=true
	l.distance_fade_begin=23
	return l
func furniture(p,type,corner_bed=false):
	var facing=Basis(Vector3.UP,PI/2.) if corner_bed else Basis.IDENTITY
	if type==0:
		block(p+Vector3(0,.46,0),Vector3(3,.92,.65),"bcc9aa")
		block(p+Vector3(0,1,0),Vector3(3.1,.1,.75),WHITE)
		for y in [1.55,2.15]:
			block(p+Vector3(0,y,0),Vector3(3,.09,.5),WOOD)
			for x in 8:
				var b=block(p+Vector3(x*.36-1.26,y+.205,0),Vector3(.3,.31,.1),WHITE,6)
				b.get_child(0).hide()
				for j in 3:
					var d=.31-j*.055
					mesh(b,Vector3(0,0,j*.02),Vector3(d,.04,d),BLUE if j==1 else WHITE,0,1).rotation.x=PI/2
		block(p+Vector3(2,1,0),Vector3(.9,2,.8),WHITE,0)
		block(p+Vector3(2,1.44,.41),Vector3(.88,.04,.03),DARK,0)
		block(p+Vector3(0,.8,2),Vector3(2,.11,1.2),WHITE,3)
		for x in [-.85,.85]:
			for z in [1.55,2.45]: block(p+Vector3(x,.4,z),Vector3(.1,.8,.1),WOOD)
	elif type==1:
		# In the cottage both the rug and the bed fit between the side window and the corner.
		var width=1.68 if corner_bed else 2.
		var rug_width=1.74 if corner_bed else 3.6
		var bed_center=p+facing.z*1.5
		block(bed_center+Vector3.UP*.25,Vector3(width,.5,2.6),WOOD).basis=facing
		block(bed_center+Vector3.UP*.6,Vector3(width,.26,2.6),"778c83",3).basis=facing
		for x in [-.25,.25]:
			block(p+facing*Vector3(x*width,.8,.65),Vector3(width*.4,.2,.52),WHITE,3).basis=facing
		var rug=block(p+Vector3(0,1.85,0),Vector3(rug_width,1.95,.08),"922735",3)
		rug.basis=facing
		for i in 3:
			mesh(rug,Vector3(0,0,.05+i*.01),Vector3(rug_width-.1-i*.16,1.84-i*.16,.01),["e1ae6a","492431","972d28"][i],3)
		for x in ([0] if corner_bed else [-1,0,1]):
			for i in 3: mesh(rug,Vector3(x,0,.09+i*.01),Vector3(.86-i*.21,.86-i*.21,.015),[GOLD,DARK,RED][i],3).rotation.z=PI/4
	else:
		block(p+Vector3(0,.35,0),Vector3(2.1,.7,.76),WOOD)
		var tv=block(p+Vector3(0,1.18,0),Vector3(1.32,.92,.7),"50342a")
		mesh(tv,Vector3(-.1,0,.36),Vector3(.99,.78,.06),DARK)
		mesh(tv,Vector3(-.1,0,.4),Vector3(.9,.68,.05),"627777")
		for y in [-.21,.21]: mesh(tv,Vector3(.51,y,.37),Vector3(.13,.1,.13),WHITE,0,1).rotation.x=PI/2
		for x in [-.24,.24]: mesh(tv,Vector3(x,.78,0),Vector3(.025,.85,.025),DARK).rotation.z=-x*2
		block(p+Vector3(0,.33,3),Vector3(3,.66,1),"774239",3)
		block(p+Vector3(0,.82,3.43),Vector3(3,.82,.25),"854939",3)
		for x in [-1.45,1.45]: block(p+Vector3(x,.58,3),Vector3(.24,.88,1),WOOD)
	light(p+facing*Vector3(0,2.85,1.5),"ffcd80",5,1.35)

func road(x):
	var span=2400.
	road_surface=ground(Vector3(x,-.08,0),Vector3(7,.16,span),"42474b")
	for z in range(int(-span*.5+3),int(span*.5-3),6): mesh(world,Vector3(x,.012,z),Vector3(.12,.02,3),WHITE)
	for dx in [-3.3,3.3]: mesh(world,Vector3(x+dx,.012,0),Vector3(.1,.02,span),WHITE)

func forest():
	ground(Vector3(0,-.27,0),Vector3(10000,.5,10000),"657141")
	road(-12)
	for x in range(-8,9):
		if abs(x)>1:
			for dx in [-.32,0,.32]:
				block(Vector3(x+dx,.51,9),Vector3(.24,1.04,.09),"876340",1,true)
	for x in [-5,5]:
		for z in [8.92,9.08]:
			block(Vector3(x,.7,z),Vector3(7,.1,.08),WOOD,1,true)
	for i in 14:
		mesh(world,Vector3(0,.003,5.4+i*.68),Vector3(1.95,.021,.56),"917b5e",4)
	room(Vector3(-7,0,-5),14,10,4,1,WOOD,6,true,"ece3cf")
	wall(Vector3(-1,0,-5),10,4,true,1,"bd9861",6,false)
	wall(Vector3(1,0,-5),10,4,true,1,"bd9861",5,false)
	wall(Vector3(-7,0,0),6,4,false,1,"b5ab86",2,false)
	slab(Vector3(-7,4,-5),14,10,1,"805131",true)
	ladder(Vector3(-.94,0,0),4.45,PI/2.)
	furniture(Vector3(-6.83,0,3.94),1,true)
	furniture(Vector3(4,0,-4.3),2)
	for i in 10:
		var b=block(Vector3((1 if i%2 else -1)*(1.75+floor(i*.5)*.98),4.65,randf_range(-1.42,1.42)),Vector3(.93,.9,.84),"bc905b")
		mesh(b,Vector3.ZERO,Vector3(.13,.91,.85),"dbc489")
	for i in 12:
		var z=i-5.5
		var y=4.3+(5.5-abs(z))*.55
		for x in range(-7,8,2):
			var b=block(Vector3(x,y,z),Vector3(2,.26,1.22),"534c46",1,true)
			b.set_meta("panel",true)
			b.rotation.x=sign(z)*.5
		for x in [-7,7]:
			if y>4.31: block(Vector3(x,4+(y-4)*.5,z),Vector3(.21,y-4,1),WOOD,1,true).set_meta("panel",true)
	for x in [-6.83,-1.26,1.26,6.83]:
		block(Vector3(x,2,5.17),Vector3(.2,4,.17),BLUE,1,true)
	for x in [-5,-4,0,5,6]:
		block(Vector3(x,3.08,5.18),Vector3(1,.17,.18),BLUE,1,true)
	block(Vector3(3,5.9,-2),Vector3(.85,3,.85),"924939",2,true)
	room(Vector3(9,0,-4),6,8,4,2,"aa694f",1,false)
	slab(Vector3(9,4,-4),6,8,4,ROCK)
	car(Vector3(12,.03,.45),BLUE,0)
	stream()
	art.cottage()

func stream():
	if road_surface.position.z!=player.position.z:road_surface.position.z=player.position.z
	var center=Vector2i(round(player.position.x/7.),round(player.position.z/7.))
	var r=6+quality*2
	var key=Vector3i(center.x,center.y,r)
	if key==forest_cell:return
	forest_cell=key
	for id in trees.keys():
		if max(abs(id.x-center.x),abs(id.y-center.y))>r+1:
			var b=trees[id]
			if is_instance_valid(b):
				burning.erase(b)
				fire_age.erase(b)
				heat.erase(b)
				b.queue_free()
			trees.erase(id)
	for i in range(-r,r+1):
		for j in range(-r,r+1):
			var id=center+Vector2i(i,j)
			if trees.has(id) or lost_trees.has(id): continue
			var rng=RandomNumberGenerator.new()
			rng.seed=hash(id)
			var x=id.x*7+rng.randf_range(-3,3)
			var z=id.y*7+rng.randf_range(-3,3)
			if abs(x+12)<4 or (x>-9 and x<17 and abs(z)<17): continue
			var h=rng.randf_range(6.,14.)
			# A random trunk height is almost never reused. The collision
			# shape lives with the tree. pine() assigns the shared cylinder.
			var size=Vector3(.42,h,.42)
			var b=_block_body(Vector3(x,h*.5,z),size,"5f4030",8)
			var trunk=MeshInstance3D.new()
			trunk.material_override=material("5f4030",8)
			b.add_child(trunk)
			var col=CollisionShape3D.new()
			col.shape=BoxShape3D.new()
			col.shape.size=size
			b.add_child(col)
			trees[id]=b
			b.set_meta("tree_id",id)
			art.pine(b,h,hash(id))

func car(p,c,drive):
	var b=CharacterBody3D.new()
	world.add_child(b)
	b.position=p
	b.rotation.y=PI if drive<=0 else 0.
	b.collision_layer=4
	b.collision_mask=5
	b.set_meta("vehicle",true)
	b.set_meta("vehicle_hp",{})
	b.set_meta("engine_hp",135.)
	b.set_meta("car_color",c)
	art.sedan(b,c)
	for panel in b.get_children():
		if panel is MeshInstance3D:
			fracture.panel_shape(b,panel)
			fracture.anchor_texture(panel,panel.global_transform)
	preload("res://ship_draw.gd").new().build_car(b)
	cars.append([b,drive])

func bollard(p):
	var pole=block(p+Vector3.UP*3,Vector3(.14,6,.14),DARK,0,true)
	mesh(pole,Vector3(0,3,0),Vector3(2,.12,.28),DARK)
	mesh(pole,Vector3(0,2.91,0),Vector3(1.94,.09,.25),WHITE,5)

const CITY_SECTORS=18

func city_sector(index):
	var first=world.get_child_count()
	build_sector(index)
	# Batch each finished block before allocating the next row of houses.
	batch_structures(first)

func build_sector(index):
	if index==0:
		ground(Vector3(0,-.28,0),Vector3(460,.5,2600),"788072")
		road(0)
		for x in [-4.7,4.7]:
			ground(Vector3(x,-.04,-10),Vector3(2.8,.16,220),"969490")
			for z in range(-110,96,12):
				bollard(Vector3(x,0,z))
		return
	if index<=12:
		var x=-29 if index<=6 else 24
		var z=-53+((index-1)%6)*14
		var low_colors=[["8f8884",4],["b06b51",2],["ce9770",2],["969490",4],["b6b5aa",4],["aa694f",2]]
		var wp_tones=["ece4d2","d6e2d3","d5dfe8","eedbc8","e6dec6","e3d8e3"]
		var lc=low_colors[(index-1)%low_colors.size()]
		var wp=wp_tones[(index-1)%wp_tones.size()]
		room(Vector3(x,0,z),8,10,8,lc[1],lc[0],3,true,wp)
		slab(Vector3(x,3.8,z),8,10,4,ROCK,false,Vector2i(6,6))
		slab(Vector3(x,7.8,z),8,10,4,ROCK)
		ladder(Vector3(x+7,0,z+6.18),4.3,0.,Vector3.BACK)
		for floor_id in 2:
			art.flat(x,4*floor_id,z,floor_id)
		art.lowrise_trim(x,z,index-1)
		return
	if index<=16:
		var x=-18 if index<=14 else 6
		var z=-30+((index-13)%2)*18
		var hcol=["b06b51","ce9770","aa694f","b06b51"][(index-13)%4]
		var hwp=["ebe2ce","d7e2d5","e8d8c8","d4dee8"][(index-13)%4]
		room(Vector3(x,0,z),12,10,12,2,hcol,5,true,hwp)
		for i in 3:
			slab(Vector3(x,i*4+3.8,z),12,10,4,ROCK)
			wall(Vector3(x+6,i*4,z),6,4,true,4,WHITE,3,false)
		ladder(Vector3(x+12.08,0,z+4.2),12.5,PI/2.)
		return
	# Rich endless-feeling city traffic: 14 cars across both lanes, varied colors and speeds.
	var car_colors=[RED,BLUE,WHITE,GOLD,"3b7a57","39434b","d97a38","8c4866"]
	for i in 14:
		var northbound=(i%2==0)
		var lane_x=1.65 if northbound else -1.65
		var cz=-165.+float(i)*26.
		var spd=randf_range(7.5,11.5)*(1. if northbound else -1.)
		car(Vector3(lane_x,.03,cz),car_colors[i%car_colors.size()],spd)
	room(Vector3(-20,0,5),10,8,4,4,"e5dac6",4,true,"f2eee2")
	slab(Vector3(-20,4,5),10,8,4,RED)
	furniture(Vector3(-17,0,5.6),0)
	block(Vector3(-13,.65,10),Vector3(3,1.3,.8),BLUE)
	for z in [6,12]:
		block(Vector3(-7,2,z),Vector3(.44,4,.44),RED,0,true)
		for x in [-8,-6]:
			var b=block(Vector3(x,1,z),Vector3(.85,2,.74),RED,7,true)
			mesh(b,Vector3(0,.42,0),Vector3(.88,.58,.8),WHITE)
			mesh(b,Vector3(0,.45,.42),Vector3(.6,.31,.06),DARK)
	slab(Vector3(-10,4,4),6,10,4,RED)
	label3(Vector3(-7,4.52,14),"АЗС  •  24",.86,GOLD)
	for id in fracture.POSTS.size():
		for h in 5:
			var column=block(fracture.POSTS[id]+Vector3.UP*(h+.5),Vector3(2,1,2),"944838",2,true)
			column.set_meta("panel",true)
			fracture.pier[column]=id
	var beginning=world.get_child_count()
	for z in [-40,-46]:
		wall(Vector3(-15,5,z),30,2,false,2,"984630",-1,false)
		for x in range(-5,6):
			var h=pow(abs(x)/5.,2)*2.5+.3
			block(Vector3(x*10./11.,5-h/2,z),Vector3(.904,h,.8),"ac6444",2,true)
	slab(Vector3(-15,5,-46),30,6,2,"aa5b46")
	for i in range(beginning,world.get_child_count()):
		var segment=world.get_child(i)
		segment.set_meta("panel",true)
		fracture.deck[segment]=true
	ladder(Vector3(6,0,-38.7),7.3)
	art.district()

func station():
	ground(Vector3(0,-.26,0),Vector3(380,.5,380),"777972")
	for x in [-17,16]:
		for z in range(8,44,9): bollard(Vector3(x,0,z))
	for x in range(-14,15,2):
		if abs(x)>2: block(Vector3(x,.46,20),Vector3(1.9,.93,.57),ROCK,4,true)
	for i in range(0,40,3):
		mesh(world,Vector3(0,.002,7+i),Vector3(5,.024,2.95),"55595a",4)
	room(Vector3(-14,0,-14),28,20,12,4,"b6b5aa",13)
	slab(Vector3(-14,12,-14),28,20,4,ROCK)
	room(Vector3(-12,0,6.3),10,8,4,4,WHITE,4)
	slab(Vector3(-12,4,6.3),10,8,4,ROCK)
	ladder(Vector3(12,0,6.52),12.65)
	for x in range(-13,14,2):
		block(Vector3(x,10,6.18),Vector3(2,1.3,.22),RED,0,true)
	label3(Vector3(0,10,6.75),"Ч А Э С      /      04",1.05,WHITE)
	label3(Vector3(-7,3.47,14.53),"БЛОЧНЫЙ ЩИТ УПРАВЛЕНИЯ",.44,BLUE)
	for i in 14:
		var b=block(Vector3(-10,1.5+i*3,-9),Vector3(3,3,3),RED if i%2 else WHITE,4,true)
		b.set_meta("tower",true)
		b.get_child(0).hide()
		mesh(b,Vector3.ZERO,Vector3(3.2,3,3.2),RED if i%2 else WHITE,4,1)
	for x in range(-11,-2):
		var b=block(Vector3(x,1.52,7),Vector3(.99,3,.52),"506d70",0,true)
		for j in 6:
			for a in 4: mesh(b,Vector3(a*.21-.31,j*.32-.4,.28),Vector3(.13,.16,.04),[WHITE,DARK,GOLD,BLUE][(j+a)%4],5 if a==2 else 0)
		var desk=block(Vector3(x,.65,9),Vector3(.99,1.3,1),"446568",0,true)
		for j in 4:
			for a in 4: mesh(desk,Vector3(a*.2-.32,.69,j*.22-.32),Vector3(.09,.09,.12),[RED,GOLD,WHITE,BLUE][a],5 if j==0 else 0)
	light(Vector3(-7,3,10),"85fff9",7,2)
	for x in range(-8,9):
		for z in range(-8,9):
			if x*x+z*z>70: continue
			var b=block(Vector3(x*.7,.27,z*.7-4),Vector3(.68,.54,.68),"555f63",0,true)
			mesh(b,Vector3(0,.31,0),Vector3(.49,.12,.49),GOLD if (x+z)%11==0 else ROCK,0,1)
	for x in [-11,11]:
		for z in range(-12,6,4):
			block(Vector3(x,5,z),Vector3(.85,10,.85),ROCK,4,true)
			light(Vector3(x*.76,6,z),"b6ebff",9,1.7)
		block(Vector3(x,9,-4),Vector3(1,.7,20),GOLD,0,true)
	for z in [-3,-1]: block(Vector3(0,9.6,z),Vector3(24,.8,.65),GOLD,0,true)
	block(Vector3(2,8.85,-2),Vector3(3,1.6,3),RED,0,true)
	for x in [-6,0,6]:
		block(Vector3(x,11.88,-4),Vector3(.4,.28,16),WHITE,5,true)
		light(Vector3(x,9,-4),WHITE,14,2)
	for i in 6:
		room(Vector3(16+i*6,0,-19),6,15,8,4,ROCK,2)
		slab(Vector3(16+i*6,8,-19),6,16,4,ROCK)
	art.facility()

func collapse():
	fracture.collapse()

func nearby(p,r):
	var q=PhysicsShapeQueryParameters3D.new()
	q.shape=SphereShape3D.new()
	q.shape.radius=r
	q.transform.origin=p
	q.collision_mask=1
	return get_world_3d().direct_space_state.intersect_shape(q,1400)

func heat_target(hit):
	# A moving ship owns many colliders. Heat just the object under the flame.
	if ship and hit.collider==ship.hull:
		return ship.hull.shape_owner_get_owner(ship.hull.shape_find_owner(hit.shape))
	return hit.collider

func ignite(b):
	if not b.has_meta("kind") or burning.has(b) or b.is_queued_for_deletion(): return
	var k=b.get_meta("kind")
	if k in [1,3,7,8]:
		heat.erase(b)
		# Keep timber alight long enough to heat the next section. Fuel
		# retains its short fuse and direct ignition is still immediate.
		burning[b]=[0.,randf_range(17.,21.),0.,randf_range(14.,17.),0.,0.,0.,2.6,randf_range(22.,33.)][k]
		fire_age[b]=0.

func puff(p,c,size,travel,life,hot=false):
	var n=MeshInstance3D.new()
	if not meshes.has("particle"): meshes["particle"]=QuadMesh.new()
	n.mesh=meshes["particle"]
	var key="fx"+c+str(hot)
	if not mats.has(key):
		var shader=ShaderMaterial.new()
		shader.shader=preload("res://embers.gdshader")
		shader.set_shader_parameter("shade",Color(c))
		shader.set_shader_parameter("fire",hot)
		mats[key]=shader
	n.material_override=mats[key]
	n.scale=Vector3(size*1.52,size*(2.5 if hot else 1.74),size)
	n.position=p
	world.add_child(n)
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var t=n.create_tween().set_parallel()
	t.tween_property(n,"position",p+travel,life)
	t.tween_property(n,"scale",Vector3.ONE*.03,life)
	t.chain().tween_callback(n.queue_free)

func flash(p,r):
	var l=light(p,"ff8831",r,6)
	var t=l.create_tween()
	t.tween_property(l,"light_energy",0.,.23)
	t.tween_callback(l.queue_free)

func burn_step():
	var count=0
	var warmed={}
	for b in burning.keys():
		if not burning.has(b): continue
		burning[b]-=.2
		var age=fire_age.get(b,0.)+.2
		fire_age[b]=age
		var p=b.global_position
		var s=b.get_meta("size")
		if ship and p.y<0.:
			burning.erase(b)
			fire_age.erase(b)
			continue
		if age>=2. and age<2.2:
			if ship:ship.restore_panel(b)
			unbatch(b,true)
			b.get_child(0).material_override=material("6e3c24",0)
		if age>=6. and age<6.2:
			if ship:ship.restore_panel(b)
			b.get_child(0).material_override=material("30221b",0)
		if count<[16,32,48][quality] and p.distance_to(player.position)<42:
			var at=p+Vector3(randf_range(-.6,.6),randf_range(-.5,.5),randf_range(-.6,.6))*s
			var size=clamp(age*.21,.24,.85)
			puff(at,"ff6216",size,Vector3(0,1.7,0),.67,true)
			if randf()<.66: puff(at+Vector3.UP*.6,"514941",1.12,Vector3(.75,3,0),2.4)
			if count<3: flash(at,3)
			count+=1
		# Start radiating after 4.8 s, then sample every 0.6 s. Use whole
		# ticks so float drift can't skip or duplicate a heat pulse.
		var age_ticks=roundi(age*5.)
		if age_ticks>=24 and age_ticks%3==0:
			for hit in nearby(p,1.33 if b.get_meta("kind")!=8 else 2.9):
				var other=heat_target(hit)
				if burning.has(other) or not other.has_meta("kind") or other.is_queued_for_deletion(): continue
				if other.get_meta("kind") not in [1,3,7,8]: continue
				var rate=1.22 if other.global_position.y>p.y+.15 else .84
				warmed[other]=max(warmed.get(other,0.),rate*randf_range(.72,1.2))
		if burning[b]<=0:
			if ship and ship.panels.has(b):
				ship.release(b,p)
				ship.release_islands()
			else:
				fracture.cut(b,p,.4,Vector3.DOWN,false,true)
	for b in heat.keys():
		if not is_instance_valid(b) or b.is_queued_for_deletion(): heat.erase(b)
		elif not warmed.has(b):
			heat[b]-=.068
			if heat[b]<=0: heat.erase(b)
	for b in warmed:
		if b.is_queued_for_deletion() or (ship and b.global_position.y<0.): continue
		heat[b]=heat.get(b,0.)+warmed[b]
		if heat[b]>=12.: ignite(b)

func impulse(p:Vector3,r:float):
	if riding or r<=0.: return
	var torso=player.global_position+Vector3.UP*1.04
	var delta=torso-p
	var dist=delta.length()
	if dist>=r*1.6: return
	var force=pow(1.-dist/(r*1.6),1.25)*clampf(r/5.2,.5,1.18)
	# Test cover before fracturing the level. Stop just short of the
	# impact surface so a direct hit on a wall doesn't shield the shooter.
	if dist>.1:
		var shield=ray(torso,p+delta.normalized()*.04)
		if shield:
			match shield.collider.get_meta("kind",0):
				6: force*=.76
				1,3,8: force*=.36
				_: force*=.12
	if force<.04: return
	var away=Vector3(delta.x,0.,delta.z)
	var lateral=clampf(away.length()/.62,.22,1.)
	away=away.normalized() if away.length_squared()>.0001 else player.global_basis.z
	blast_velocity=(blast_velocity+away*force*15.5*lateral).limit_length(18.)
	# Vertical motion already persists through the character controller.
	# Limit combinations of a jump and a chain of nearby explosions.
	var lift=8.5+clampf(delta.y*2.7,-13.,3.5)
	player.velocity.y=minf(player.velocity.y+lift*force,12.)
	if force>.15:
		step_out=0.
		blast_lock=maxf(blast_lock,.18+.4*force)

func boom(p,r,chained=false):
	sound(6,p)
	var in_car=riding!=null
	if not in_car: impulse(p,r)
	if level==2 and not meltdown and p.distance_to(Vector3(0,.6,-4))<5.:
		meltdown=true
		for z in range(-12,15,6):
			for x in range(-12,15,6):
				blasts.append([Vector3(x,3,z),7.])
		for x in range(17,52,6): blasts.append([Vector3(x,3,-12),9.])
	flash(p,15)
	for i in 32:
		var v=Vector3(randf_range(-1,1),randf_range(-.5,1),randf_range(-1,1))
		var flame=i<13
		puff(p+v*.65,"ff851d" if flame else "716256",r*(.32 if flame else .23),v*r*.73,.28 if flame else 1.14,flame)
	fracture.blast(p,r,chained)
	if ship: ship.damage(p,r,Vector3.ZERO)
	if fluid: fluid.burst(p,r,6.)
	if in_car and not riding: impulse(p,r)
	if dirty: collapse()

func ray(a,b,exclude=[]):
	var q=PhysicsRayQueryParameters3D.create(a,b,5|16|32)
	q.exclude=exclude+[player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)

func patch_target(a,d):
	if not ship:return {}
	var hit=ray(a,a+d*5.2)
	var limit=a.distance_to(hit.position) if hit else 5.2
	var basis_h=ship.hull.global_basis.orthonormalized()
	# An open hole has no ray collider. Project the cursor onto its hull plane.
	for port in ship.portals:
		if port[4]:continue
		var point=ship.hull.to_global(port[0])
		var n=basis_h*port[2]
		var dot=d.dot(n)
		if absf(dot)<.13:continue
		var t=(point-a).dot(n)/dot
		if t<.08 or t>=limit:continue
		var at=a+d*t
		if at.distance_to(point)>.89:continue
		limit=t
		hit={"position":at,"normal":n if dot<0 else -n,"collider":ship.hull}
	if not hit or hit.collider!=ship.hull:return {}
	var normal=(basis_h.inverse()*hit.normal).normalized()
	var up=Vector3.UP if absf(normal.y)<.96 else Vector3.FORWARD
	hit.local_basis=Basis.looking_at(-normal,up)*Basis.from_euler(patch_euler)
	return hit

func fire():
	if mission and mission.has_method("on_fire") and mission.on_fire():
		return
	cooldown=[.36,.095,.12,.65,.93,.82,.40,.14,.42][slot]
	sound(slot if slot<6 else (1 if slot==7 else 0),camera.global_position)
	var a=camera.global_position
	var d=-camera.global_basis.z
	var muzzle=a+d*.65+camera.global_basis*Vector3(.2,-.14,0)
	if slot==8:
		return
	if slot==7:
		# Handled continuously while trigger is held (update_laser_cutter).
		return
	if slot==6:
		var phit=patch_target(a,d)
		if phit:
			ship.patch(phit.position,phit.normal,phit.local_basis)
			sound(0,phit.position)
		return
	if slot in [4,5]:
		var n=mesh(world,muzzle,Vector3(.15,.27,.15),DARK,0,1)
		var aim=d
		if slot==5:
			muzzle=a+d*.09
			n.position=muzzle
		if slot==4:
			var center_hit=ray(a,a+d*110.)
			if center_hit and center_hit.position.distance_to(a)<.95:
				boom(center_hit.position,5.2)
				n.queue_free()
				return
			if center_hit: aim=muzzle.direction_to(center_hit.position)
		var launch=aim*(32 if slot==4 else 14)
		if slot==5:
			var lift=3.
			for pair in cars:
				var car=pair[0]
				if car.get_meta("destroyed",false): continue
				var origin=car.to_local(muzzle)
				var axis=car.global_basis.inverse()*d
				var entry=AABB(Vector3(-.8,.96,-.95),Vector3(1.6,.59,2.2)).intersects_ray(origin,axis)
				if entry!=null and origin.distance_to(entry)<6.:
					lift=min(lift,7.*origin.distance_to(entry)/14.)
			launch.y+=lift
		shots.append([n,launch,slot,2.2])
		return
	if slot==1:
		flash(muzzle,4)
		puff(muzzle,GOLD,.17,d*.6,.07,true)
	if slot==2:
		flash(muzzle,4)
		for i in 6: puff(muzzle+d*i*.55,"ff7219",.21+i*.11,d*3+Vector3.UP*randf(),.32,true)
	var end=a+d*[3.1,110.,7.,3.4][slot]
	var hit=ray(a,end)
	if slot==2:
		for h in nearby(hit.position if hit else end,1.1): ignite(heat_target(h))
		return
	var pierced=[]
	while hit:
		var b=hit.collider
		puff(hit.position,"c2afa0",.18,Vector3.UP*.5,.29)
		if b is RigidBody3D:
			if fluid:fluid.wake_deck(b)
			b.apply_impulse(d*min(320.,b.mass*3.),hit.position-b.position)
			if slot!=0: fracture.damage_fallen(b,hit.position,d,.45 if slot==3 else .175,false)
			break
		if ship and b==ship.hull:
			ship.strike(hit.position,d,slot)
			break
		if b.has_meta("vehicle"):
			fracture.strike(b,hit.position,d,slot)
			break
		if not b.has_meta("hp"): break
		var k=b.get_meta("kind")
		fracture.strike(b,hit.position,d,slot)
		if slot==1 and k==6 and b.is_queued_for_deletion() and pierced.size()<8:
			pierced.append(b.get_rid())
			hit=ray(hit.position+d*.18,end,pierced)
			continue
		break

func projectiles(dt):
	for s in shots.duplicate():
		var n=s[0]
		s[3]-=dt
		if s[2]==5:
			if s.size()==4: s.append(null)
			if s[4]!=null:
				var cabin=s[4][0]
				if not cabin.get_meta("destroyed",false) and cabin.position.distance_to(n.position)<4.:
					n.position=cabin.to_global(s[4][1])
				s[4]=null
			s[1].y-=14*dt
		var next=n.position+s[1]*dt
		var h=ray(n.position,next)
		if ship and n.position.y>=0. and next.y<0. and (not h or h.position.y<0.):
			ship.splash(next,1.1 if s[2]==4 else .62)
		if s[3]<=0 or (h and s[2]==4):
			boom(h.position if h else n.position,5.2 if s[2]==4 else 4.1)
			n.queue_free()
			shots.erase(s)
		elif h:
			n.position=h.position+h.normal*.06
			s[1]=s[1].bounce(h.normal)*(.26 if h.collider.has_meta("vehicle") else .55)
			if h.normal.y>.7 and abs(s[1].y)<.65: s[1]=Vector3.ZERO
		else:
			n.position=next
			if s[2]==4: puff(next,GOLD,.2,-s[1]*.015,.2,true)

		if s[2]==5 and not n.is_queued_for_deletion():
			for pair in cars:
				var car=pair[0]
				if car.get_meta("destroyed",false): continue
				var pos=car.to_local(n.position)
				if abs(pos.x)<.85 and abs(pos.z)<1.88 and pos.y>.39 and pos.y<1.53:
					s[4]=[car,pos]
					break

func update_laser_cutter(dt:float):
	var firing_laser=(slot==7 and hud and hud.trigger and not driving_ship and not riding and active)
	if not firing_laser:
		if active_laser and is_instance_valid(active_laser): active_laser.visible=false
		if active_laser_halo and is_instance_valid(active_laser_halo): active_laser_halo.visible=false
		laser_tick=0.
		return
	var a=camera.global_position
	var d=-camera.global_basis.z
	var muzzle=a+d*.65+camera.global_basis*Vector3(.2,-.14,0)
	var far_end=a+d*400.
	# Create persistent glowing laser core + outer cyan halo once per world.
	if not active_laser or not is_instance_valid(active_laser):
		active_laser=MeshInstance3D.new()
		var core_m=CylinderMesh.new()
		core_m.top_radius=.016
		core_m.bottom_radius=.016
		core_m.height=1.
		core_m.radial_segments=8
		active_laser.mesh=core_m
		var core_mat=StandardMaterial3D.new()
		core_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.albedo_color=Color(.90,1.,1.,1.)
		active_laser.material_override=core_mat
		active_laser.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(active_laser)
	if not active_laser_halo or not is_instance_valid(active_laser_halo):
		active_laser_halo=MeshInstance3D.new()
		var halo_m=CylinderMesh.new()
		halo_m.top_radius=.055
		halo_m.bottom_radius=.055
		halo_m.height=1.
		halo_m.radial_segments=8
		active_laser_halo.mesh=halo_m
		var halo_mat=StandardMaterial3D.new()
		halo_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		halo_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		halo_mat.albedo_color=Color(.12,.88,1.,.42)
		active_laser_halo.material_override=halo_mat
		active_laser_halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(active_laser_halo)
	var beam_len=muzzle.distance_to(far_end)
	var mid=(muzzle+far_end)*.5
	var b_rot=Basis(Quaternion(Vector3.UP,muzzle.direction_to(far_end)))
	active_laser.visible=true
	active_laser.global_position=mid
	active_laser.global_basis=b_rot.scaled_local(Vector3(1.,beam_len,1.))
	active_laser_halo.visible=true
	active_laser_halo.global_position=mid
	active_laser_halo.global_basis=b_rot.scaled_local(Vector3(1.,beam_len,1.))
	# Continuous infinite-piercing hot knife slice along the entire 400 m beam.
	laser_tick-=dt
	if laser_tick>0.: return
	laser_tick=.025
	var cur_a=a
	var pierced_l=[player.get_rid()]
	var guard=0
	while guard<256:
		guard+=1
		var lh=ray(cur_a,far_end,pierced_l)
		if not lh: break
		var b=lh.collider
		var hp:Vector3=lh.position
		puff(hp,"38e8ff",.13,Vector3.UP*.6+d*.25,.18,true)
		if b is RigidBody3D:
			if fluid:fluid.wake_deck(b)
			b.apply_impulse(d*min(80.,b.mass*.9),hp-b.position)
			fracture.damage_fallen(b,hp,d,.17,false)
			pierced_l.append(b.get_rid())
		elif ship and b==ship.hull:
			ship.damage(hp,.34,d,false,3)
			# Also advance past this panel so ship hull slices cleanly front-to-back!
			cur_a=hp+d*.08
			if cur_a.distance_to(far_end)<.3: break
			continue
		elif b.has_meta("vehicle"):
			fracture.damage_vehicle(b,hp,d,1,false,.17)
			pierced_l.append(b.get_rid())
		elif b.has_meta("hp"):
			fracture.cut(b,hp,.17,d)
			pierced_l.append(b.get_rid())
		else:
			# Even ground/static barriers are pierced straight through by the beam visual;
			# stop slicing only if hitting the bottom terrain plane far below.
			pierced_l.append(b.get_rid())
		cur_a=hp+d*.04
		if cur_a.distance_to(far_end)<.3: break

func spawn_laser_beam(from_p:Vector3,to_p:Vector3):
	var len_b=from_p.distance_to(to_p)
	if len_b<.05: return
	var beam_n=MeshInstance3D.new()
	var cyl=CylinderMesh.new()
	cyl.top_radius=.028
	cyl.bottom_radius=.028
	cyl.height=len_b
	cyl.radial_segments=8
	beam_n.mesh=cyl
	var mat=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color=Color(.25,.92,1.,.95)
	beam_n.material_override=mat
	beam_n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(beam_n)
	beam_n.global_position=(from_p+to_p)*.5
	var dir=from_p.direction_to(to_p)
	beam_n.global_basis=Basis(Quaternion(Vector3.UP,dir))
	laser_beams.append([beam_n,mat,.16])

func update_lasers(dt:float):
	for i in range(laser_beams.size()-1,-1,-1):
		var item=laser_beams[i]
		item[2]-=dt
		if item[2]<=0.:
			if is_instance_valid(item[0]): item[0].queue_free()
			laser_beams.remove_at(i)
		else:
			item[1].albedo_color.a=clampf(item[2]/.16,0.,1.)

func equip(i):
	var max_slots=9 if level==5 else 8
	slot=posmod(i,max_slots)
	if hand: hand.free()
	hand=Node3D.new()
	camera.add_child(hand)
	if level>=7:
		mission.select(0)
		return
	if slot==8:
		var axe_scene=load("res://assets/nadlom/logger_axe.glb")
		if axe_scene:
			var ax=axe_scene.instantiate()
			hand.add_child(ax)
		hand.position=Vector3(.24,-.24,-.48)
		if riding: hand.hide()
		hand.rotation=Vector3(0.1,0.0,-0.22)
		return
	mesh(hand,Vector3(0,-.2,.1),Vector3(.14,.19,.38),"3e4a38")
	mesh(hand,Vector3(0,-.11,0),Vector3(.129,.14,.16),"382b26")
	match slot:
		0,3:
			var hammer=slot==3
			if hammer:
				mesh(hand,Vector3.ZERO,Vector3(.048,.74,.048),WOOD,1,1)
				mesh(hand,Vector3(0,.34,0),Vector3(.16,.17,.31),DARK)
			else:
				mesh(hand,Vector3(0,-.042,0),Vector3(.045,.644,.045),"a83122",0,1)
		1,2,4:
			mesh(hand,Vector3(0,0,-.12),Vector3(.11,.14,.46),DARK)
			mesh(hand,Vector3(0,.015,-.45),Vector3(.058,.62,.058),DARK,0,1).rotation.x=PI/2
			mesh(hand,Vector3(0,0,-.41),Vector3(.125,.13,.23),WOOD if i==1 else RED)
			mesh(hand,Vector3(0,-.134,-.22),Vector3(.084,.29,.14),DARK).rotation.x=.32
			mesh(hand,Vector3(0,.092,-.62),Vector3(.025,.17,.025),DARK)
			if slot!=1: mesh(hand,Vector3(0,.02,-.29),Vector3(.19,.83,.19),"586134",0,1).rotation.x=PI/2
		5:
			mesh(hand,Vector3.ZERO,Vector3(.15,.19,.15),"526037",0,1)
			mesh(hand,Vector3(.03,.12,0),Vector3(.1,.07,.095),DARK)
		7:
			mesh(hand,Vector3(0,0,-.22),Vector3(.12,.12,.42),DARK)
			mesh(hand,Vector3(0,0,-.52),Vector3(.06,.06,.22),"38e8ff",5,1).rotation.x=PI/2
	art.equipment(hand,slot)
	for n in hand.get_children(): n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hand.position=Vector3(.215,-.215,-.46)
	if riding: hand.hide()
	hand.rotation.z=-.28 if slot in [0,3] else 0.
func clear_ui():
	for n in ui.get_children(): n.queue_free()

func _diagnostic_label(y,text,size,color="f3f2e9"):
	var label=txt(508,y,text,size,color)
	# Reserve the right padding even with long counters and fallback fonts.
	var width=label.get_minimum_size().x
	if width>682.:
		label.add_theme_font_size_override("font_size",maxi(14,floori(size*680./width)))

func rect(x,y,w,h,c):
	var n=ColorRect.new()
	ui.add_child(n)
	n.position=Vector2(x,y)
	n.size=Vector2(w,h)
	n.color=Color(c)
	return n

func txt(x,y,t,size,c="f3f2e9"):
	var l=Label.new()
	ui.add_child(l)
	l.position=Vector2(x,y)
	l.text=t
	l.add_theme_font_size_override("font_size",size)
	l.modulate=Color(c)
	return l

func btn(x,y,w,t,fn,on=false):
	var b=Button.new()
	ui.add_child(b)
	b.position=Vector2(x,y)
	b.size=Vector2(w,60)
	b.text=t
	b.add_theme_font_size_override("font_size",22)
	for state in ["normal","hover","pressed","focus"]:
		var style=StyleBoxFlat.new()
		style.set_corner_radius_all(10)
		style.bg_color=Color("f6b52d" if on or state!="normal" else "253038")
		if state=="focus": style.bg_color.a=0
		b.add_theme_stylebox_override(state,style)
		b.add_theme_color_override("font_"+("" if state=="normal" else state+"_")+"color",Color("10191f" if on or state!="normal" else WHITE))
	b.pressed.connect(fn)

func photo(i,x,y,w,h):
	var n=TextureRect.new()
	ui.add_child(n)
	n.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	n.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	n.position=Vector2(x,y)
	n.size=Vector2(w,h)
	var path="res://map%d.png"%i
	if ResourceLoader.exists(path): n.texture=load(path)
	if page_id==1:
		var button=Button.new()
		button.flat=true
		n.add_child(button)
		button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		button.pressed.connect(load_map.bind(i))

func platform_select():
	active=false
	page_id=-2
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	center_menu()
	clear_ui()
	if world: world.process_mode=Node.PROCESS_MODE_DISABLED
	rect(-2000,-2000,5280,4720,"111a20")
	var extra=-ui.offset
	photo(0,extra.x,extra.y,1280-2*extra.x,720-2*extra.y)
	rect(-2000,-2000,5280,4720,"0b141acc")
	for i in 3:
		rect(455+i*21,155,14,6,GOLD)
	txt(455,180,"НАДЛОМ    /    ВЫБОР ПЛАТФОРМЫ",17,GOLD)
	txt(455,212,"Как играть?",54)
	btn(330,330,295,"ПК",select_platform.bind(true),true)
	btn(655,330,295,"Телефон",select_platform.bind(false))

func select_platform(is_pc):
	pc_mode=is_pc
	menu(0)

func menu(page=0):
	if page==3 and debris_meter:debris_meter.freeze(scraps,fluid)
	# No entry to the main menu should leave a disabled level in memory.
	if page==0 and world: _close_level()
	active=false
	page_id=page
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	center_menu()
	clear_ui()
	if world: world.process_mode=Node.PROCESS_MODE_DISABLED
	rect(-2000,-2000,5280,4720,"111a20")
	if page!=1:
		var extra=-ui.offset
		photo(0,extra.x,extra.y,1280-2*extra.x,720-2*extra.y)
		rect(-2000,-2000,5280,4720,"0e171d55")
		rect(-2000,-2000,2510,4720,"0b141aed")
	for i in 3:
		rect(64+i*21,75,14,6,GOLD)
	txt(64,100,"НАДЛОМ    /    "+("ПК" if pc_mode else "ANDROID"),17,GOLD)
	txt(60,116 if page==1 else 139,["НАДЛОМ","Выбор карты","Настройки","Пауза"][page],66)
	match page:
		0:
			btn(64,302,370,"Играть",menu.bind(1),true)
			btn(64,376,370,"Настройки",open_settings.bind(0))
			btn(64,450,370,"Выход",get_tree().quit)
		1:
			for i in MAPS.size():
				var x=44+(i%5)*240
				var y=214+int(i/5)*224
				photo(i,x,y,227,144)
				btn(x,y+144,227,MAPS[i],load_map.bind(i),i>=7)
				ui.get_child(-1).add_theme_font_size_override("font_size",18)
				var number=txt(x+10,y+6,"%02d"%(i+1),18,GOLD)
				number.mouse_filter=Control.MOUSE_FILTER_IGNORE
				number.add_theme_constant_override("outline_size",6)
			btn(955,98,260,"Назад",menu.bind(0))
		2:
			txt(64,254,"Качество графики",21)
			for i in 3: btn(64,304+i*72,370,["Низкое","Среднее","Высокое"][i],set_quality.bind(i),i==quality)
			rect(500,228,685,468,"14242add")
			txt(520,247,"Качество жидкости",21)
			for i in 3: btn(520+i*175,283,162,["Низкое","Среднее","Высокое"][i],set_fluid_quality.bind(i),i==fluid_quality)
			txt(520,353,"В корпусе до %d частиц  •  Брызги до %d"%[HOLD_COUNTS[water_profile()],fluid_particle_limit],19)
			btn(520,383,120,"−",change_fluid_particles.bind(-1))
			btn(652,383,120,"+",change_fluid_particles.bind(1))
			txt(520,445,"Частота расчёта: %d Гц"%fluid_hz,19)
			btn(520,475,120,"−",change_fluid_hz.bind(-1))
			btn(652,475,120,"+",change_fluid_hz.bind(1))
			var th_label="Авто (до %d)"%preload("res://hold.gd").worker_limit(0) if fluid_threads<=0 else str(fluid_threads)
			txt(520,537,"Потоки воды, максимум: %s"%th_label,19)
			var th_choices=[0,1,2,4,6,8]
			for ti in th_choices.size():
				var tv=th_choices[ti]
				btn(520+ti*106,567,98,"Авто" if tv==0 else str(tv),set_fluid_threads.bind(tv),fluid_threads==tv)
			btn(520,631,370,"Редактор управления",open_hud_editor.bind(2))
			btn(64,570,370,"Назад",menu.bind(settings_return_page))
		3:
			draw_diagnostics()
			btn(64,282,370,"Продолжить",resume,true)
			btn(64,356,370,"Настройки",open_settings.bind(3))
			btn(64,430,370,"Редактор управления",open_hud_editor.bind(3))
			btn(64,504,370,"Начать заново",load_map.bind(level))
			btn(64,578,370,"Главное меню",leave)

func draw_diagnostics():
	var rows=[]
	var sampler=null
	if ship and ship.hold and ship.hold.meter:
		sampler=ship.hold.meter
		sampler.freeze()
		rows=sampler.summary()
	var top=70 if rows else 182
	if debris_meter:
		rect(485,top,728,304,"14242aef")
		_diagnostic_label(top+18,debris_meter.heading,17,GOLD)
		var readings=debris_meter.lines.duplicate()
		if ship and scraps.is_empty() and readings.size()>1:
			if not debris_meter.slowest.is_empty():readings[0]=debris_meter.slowest
			readings[1]="Панелей %d  •  Обломков 0  •  Проверок %d местных, %d общих"%[ship.panels.size(),ship.index.local_checks,ship.index.full_checks]
		elif not ship and fracture and fracture.sections.checked_sections>0:
			readings.append("Последняя проверка  •  секций %d  •  деталей %d"%[fracture.sections.checked_sections,fracture.sections.checked_parts])
		var render_row=debris_meter.render_summary()
		if not render_row.is_empty():readings.append(render_row)
		# A recent break and a viewport probe can coexist on rows 8 and 9.
		var line_step=27 if readings.size()>8 else (30 if readings.size()>7 else 35)
		for j in readings.size():
			_diagnostic_label(top+50+line_step*j,readings[j],18 if j>=7 else (19 if j==5 else 20))
	if rows:
		rect(485,390,728,260,"14242aef")
		txt(508,407,"ВОДА В КОРПУСЕ   •   Сетка — "+ship.hold.render_state,18,GOLD)
		txt(508,445,"Частиц %d   •   Потоков до %d"%[int(ship.hold.state[0]),sampler.max_workers],21)
		for j in rows.size():txt(508,484+37*j,rows[j],20)

func open_hud_editor(return_page=2):
	active=false
	page_id=4
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	clear_ui()
	ui.offset=Vector2.ZERO
	hud=preload("res://touch.gd").new()
	ui.add_child(hud)
	hud.setup(self,true,return_page)

func load_map(i):
	if page_id==-1: return
	page_id=-1
	active=false
	clear_ui()
	rect(-2000,-2000,5280,4720,"111a20")
	photo(i,0,0,1280,720)
	rect(0,0,1280,720,"0710169e")
	txt(76,466,"ЗАГРУЗКА    /    %02d"%(i+1),21,GOLD)
	txt(76,505,MAPS[i],57)
	var tip="У ватерлинии вода попадает в отсеки. Подплывите к причалу и нажмите «Вылезти», чтобы вернуться."
	if pc_mode:
		tip="WASD — движение  •  Мышь — обзор  •  ЛКМ — удар  •  E — действие  •  F — полёт  •  1–8 — инструменты"
	elif i!=3:
		tip="Слева двигайтесь, справа ведите пальцем для обзора. Предметы выбирайте внизу."
	if i>=4: tip=[
		"Установите C4 на скалу, погрузите породу в самосвал, включите шредер и выгрузите кузов.",
		"Возьмите топор [9], срубите 5 сосен, проведите через цех лесопилки и загрузите 15 брусьев.",
		"Плывите в шторм на «Севере» к порту. Не дайте кораблю затонуть больше чем на 50% и сохраните контейнеры.",
		"Спуститесь в шахту и верните вагонетку с углём. Внимательно смотрите на развилку.",
		"Ищите полку в левой части окопа. Двигайтесь, чтобы уйти из зоны обстрела.",
		"Опережайте соперников и берегите машину. У амбаров можно свернуть на обочину."
	][i-4]
	txt(76,614,tip,21)
	await get_tree().process_frame
	await get_tree().process_frame
	if i!=1:
		start(i)
		return
	# Keep input and the loading screen responsive on mobile. Do not run
	# the player controller or render the partially built scene.
	rect(76,590,1120,5,"35464b")
	var bar=rect(76,590,1,5,GOLD)
	get_viewport().disable_3d=true
	prepare_world(i)
	for sector in CITY_SECTORS:
		city_sector(sector)
		bar.size.x=1120.*(sector+1)/(CITY_SECTORS+1)
		await get_tree().process_frame
	fracture.build()
	bar.size.x=1120.
	await get_tree().process_frame
	get_viewport().disable_3d=false
	finish_world()

func set_quality(i):
	quality=i
	var cfg=ConfigFile.new()
	cfg.load("user://prefs.cfg")
	cfg.set_value("video","quality",i)
	cfg.save("user://prefs.cfg")
	menu(2)

func save_fluid_settings():
	var cfg=ConfigFile.new()
	cfg.load("user://prefs.cfg")
	cfg.set_value("fluid","quality",fluid_quality)
	cfg.set_value("fluid","particles",fluid_particle_limit)
	cfg.set_value("fluid","hz",fluid_hz)
	cfg.set_value("fluid","threads",fluid_threads)
	cfg.save("user://prefs.cfg")
	menu(2)

func open_settings(return_page=0):
	settings_return_page=return_page
	menu(2)

func set_fluid_threads(n):
	fluid_threads=n
	save_fluid_settings()

func set_fluid_quality(i):
	fluid_quality=i
	save_fluid_settings()

func change_fluid_particles(direction):
	var choices=[70,105,150,220,320]
	var index=choices.find(fluid_particle_limit)
	fluid_particle_limit=choices[clampi(index+direction,0,choices.size()-1)]
	if ship and ship.hold:
		ship.hold.set_capacity(HOLD_COUNTS[water_profile()])
	if fluid and fluid.solver:
		fluid.solver.max_particles=fluid_particle_limit
	save_fluid_settings()

func change_fluid_hz(direction):
	var choices=[10,15,20,30]
	var index=choices.find(fluid_hz)
	fluid_hz=choices[clampi(index+direction,0,choices.size()-1)]
	save_fluid_settings()

func reset_frame_meter():
	if debris_meter:debris_meter.stop_probe()
	debris_meter=preload("res://debris_stats.gd").new()
	if ship and OS.get_name()=="Android" and RenderingServer.get_rendering_device():
		debris_meter.probe_view=get_viewport().get_viewport_rid()

func resume():
	if not sim_paused:reset_frame_meter()
	if ship and ship.hold and not sim_paused:
		ship.hold.meter=preload("res://water_stats.gd").new(fluid_hz)
	page_id=-3
	clear_ui()
	world.process_mode=Node.PROCESS_MODE_INHERIT
	apply_time_scale()
	active=true
	if pc_mode: Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	ui.offset=Vector2.ZERO
	hud=preload("res://touch.gd").new()
	ui.add_child(hud)
	hud.setup(self)

var fail_shown=false

func show_fail_screen(reason:String):
	if fail_shown: return
	if debris_meter:debris_meter.stop_probe()
	fail_shown=true
	active=false
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	clear_ui()
	center_menu()
	rect(-2000,-2000,5280,4720,"1c0606b8")
	for i in 3:
		rect(340+i*24,205,16,6,"ff4433")
	txt(340,228,"МИССИЯ ПРОВАЛЕНА",20,"ff6652")
	txt(340,262,reason,40,"fff4ee")
	btn(340,365,280,"Заново",load_map.bind(level),true)
	btn(645,365,280,"В меню",leave)

func release_world():
	if debris_meter:debris_meter.stop_probe()
	debris_meter=null
	active=false
	fail_shown=false
	mission=null
	sim_paused=false
	paused_vels.clear()
	if ship:
		if ship.hold: ship.hold.shutdown()
		if ship.interior: ship.interior.ship=null
	patch_ghost=null
	active_laser=null
	active_laser_halo=null
	ship=null
	sea_boundary=null
	if harbour: harbour.active_ship=null
	harbour=null
	fluid=null
	ladder_hold=null
	ladder_detach=0.
	fracture=null
	hand=null
	riding=null
	driving_ship=false
	if world:
		world.free()
		world=null
	for a in [heat,fire_age,doors,batches,cars,ladders,parts,burning,trees,shots,scraps,blasts,lost_trees,shapes,meshes,mats,laser_beams]:
		a.clear()

func prepare_world(i):
	release_world()
	forest_cell=Vector3i(0,0,-1)
	world=Node3D.new()
	add_child(world)
	level=i
	swimming=false
	underwater=false
	flying=false
	cam_yaw=0.
	cam_pitch=.28
	ladder_hold=null
	ladder_detach=0.
	meltdown=false
	seed(490+i)
	fracture=preload("res://fracture.gd").new(self)
	pitch=0.
	step_out=0.
	blast_velocity=Vector3.ZERO
	blast_lock=0.
	speed=0.
	cooldown=0.
	dirty=false
	var env=Environment.new()
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	var sky=PanoramaSkyMaterial.new()
	sky.panorama=preload("res://sky.hdr")
	sky.energy_multiplier=.70
	env.sky.sky_material=sky
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("c8d9ed")
	env.ambient_light_energy=.56
	env.fog_enabled=true
	env.fog_density=[.009,.004,.003][quality]
	env.fog_light_color=Color("9eb1bc")
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure=.74
	env.tonemap_white=4.
	env.fog_sky_affect=.21
	env.glow_enabled=quality>0
	get_world_3d().environment=env
	sun=DirectionalLight3D.new()
	world.add_child(sun)
	sun.rotation_degrees=Vector3(-41,-32,0)
	sun.light_energy=1.35
	sun.light_color=Color("ffe2b6")
	sun.shadow_enabled=quality>0
	sun.directional_shadow_max_distance=42+quality*11
	get_viewport().scaling_3d_scale=min([.66,.86,1.][quality],[540.,810.,1080.][quality]/max(1.,float(get_window().size.y)))
	get_viewport().msaa_3d=Viewport.MSAA_2X if quality==2 else Viewport.MSAA_DISABLED
	player=CharacterBody3D.new()
	player.collision_layer=8
	# Collide with world (1), dynamic physics bodies (4), AND machines/trucks/conveyors (16)!
	player.collision_mask=5|16
	world.add_child(player)
	player.position=[Vector3(0,.15,14),Vector3(-3.38,.12,16.25),Vector3(0,.15,29),Vector3(11,2.06,16),Vector3(-15.5,.25,25.0),Vector3(0,.2,14),Vector3(-2,4.1,5),Vector3(0,.35,11),Vector3(0,-1.,0),Vector3.ZERO][i]
	var capsule=CapsuleShape3D.new()
	capsule.radius=.31
	capsule.height=1.77
	var player_shape=CollisionShape3D.new()
	player_shape.shape=capsule
	player_shape.position.y=.885
	player.add_child(player_shape)
	player.floor_snap_length=.24
	build_player_model()
	camera=Camera3D.new()
	player.add_child(camera)
	camera.position.y=1.62
	camera.near=.04
	camera.fov=68
	camera.far=[70,105,165][quality]
	camera.current=true

func build_player_model():
	player_in_view=false
	# Simple stylized worker character model (casts real shadow in 1st-person; visible in 3rd-person/driving!)
	player_model=Node3D.new()
	player_model.name="PlayerModel"
	player.add_child(player_model)
	var parts_cfg=[
		[Vector3(-0.12,0.10,0.0),Vector3(0.16,0.20,0.24),"252b30"], # left boot
		[Vector3(0.12,0.10,0.0),Vector3(0.16,0.20,0.24),"252b30"],  # right boot
		[Vector3(-0.12,0.50,0.0),Vector3(0.17,0.62,0.18),"3a5368"], # left leg
		[Vector3(0.12,0.50,0.0),Vector3(0.17,0.62,0.18),"3a5368"],  # right leg
		[Vector3(0.0,1.08,0.0),Vector3(0.46,0.56,0.26),"d97326"],   # safety jacket torso
		[Vector3(0.0,0.96,0.0),Vector3(0.48,0.07,0.28),"e8edf0"],   # reflective stripe
		[Vector3(0.0,1.18,0.0),Vector3(0.48,0.07,0.28),"e8edf0"],   # upper reflective stripe
		[Vector3(-0.32,1.06,0.0),Vector3(0.15,0.52,0.16),"d97326"], # left arm
		[Vector3(0.32,1.06,0.0),Vector3(0.15,0.52,0.16),"d97326"],  # right arm
		[Vector3(-0.32,0.75,0.0),Vector3(0.13,0.14,0.13),"e6c3a5"], # left hand
		[Vector3(0.32,0.75,0.0),Vector3(0.13,0.14,0.13),"e6c3a5"],  # right hand
		[Vector3(0.0,1.52,0.0),Vector3(0.28,0.30,0.28),"e6c3a5"],   # head
		[Vector3(0.0,1.67,0.0),Vector3(0.33,0.14,0.34),"f2ae2e"],   # yellow hard hat
		[Vector3(0.0,1.61,-0.17),Vector3(0.31,0.04,0.12),"f2ae2e"], # hard hat visor
	]
	for pc in parts_cfg:
		var mi=MeshInstance3D.new()
		var bm=BoxMesh.new()
		bm.size=pc[1]
		mi.mesh=bm
		var mat=StandardMaterial3D.new()
		mat.albedo_color=Color(pc[2])
		mat.roughness=0.72
		mi.material_override=mat
		mi.position=pc[0]
		mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		player_model.add_child(mi)

func set_player_model_visible(third_person:bool):
	if not player_model or third_person==player_in_view:return
	player_in_view=third_person
	var mode=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if third_person else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	for ch in player_model.get_children():
		if ch is MeshInstance3D:
			ch.cast_shadow=mode

func start(i):
	prepare_world(i)
	match i:
		0: forest()
		1:
			for index in CITY_SECTORS: city_sector(index)
		2: station()
		4:
			camera.far=maxf(camera.far,220.)
			mission=preload("res://quarry_map.gd").new(self)
			mission.build()
		5:
			camera.far=maxf(camera.far,210.)
			mission=preload("res://logger_map.gd").new(self)
			mission.build()
		6:
			mission=preload("res://storm_map.gd").new(self)
			camera.far=maxf(camera.far,360.)
			mission.build()
		7,8,9:
			mission=[preload("res://mine_map.gd"),preload("res://field_map.gd"),preload("res://valley_map.gd")][i-7].new(self)
			mission.build()
		3:
			camera.far=maxf(camera.far,195.)
			harbour=preload("res://harbour.gd").new(self)
			harbour.build()
			fluid=preload("res://fluid.gd").new(self)
			ship=preload("res://ship.gd").new(self)
			harbour.active_ship=ship
			ship.sea_material=harbour.sea_material
			ship.sea_material.set_shader_parameter("ship_mask",1.)
			ship.obstacles=harbour.obstacles
			ship.build()
			player.rotation.y=.56
			pitch=-.04
			camera.rotation.x=pitch
	fracture.build()
	if i!=1: batch_structures()
	finish_world()

func finish_world():
	if ship:
		sea_boundary=preload("res://sea_boundary.gd").new()
		sea_boundary.setup(ship)
	equip(8 if level==5 else 0)
	resume()

func _input(e):
	if not active or demo: return
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		hud.touch(e)
		get_viewport().set_input_as_handled()
		return
	if not pc_mode: return
	if e is InputEventKey and e.pressed and not e.echo:
		if level>=7 and e.keycode in [KEY_F,KEY_T,KEY_Z]:return
		if e.keycode==KEY_ESCAPE:
			if level>=7:menu(3)
			elif Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
			else:
				menu(3)
			get_viewport().set_input_as_handled()
		elif e.keycode==KEY_E:
			interact()
			get_viewport().set_input_as_handled()
		elif e.keycode==KEY_G and mission and mission.has_method("secondary_interact"):
			mission.secondary_interact()
			get_viewport().set_input_as_handled()
		elif e.keycode==KEY_F:
			flying=not flying
			hud.queue_redraw()
			get_viewport().set_input_as_handled()
		elif e.keycode==KEY_P and ship:
			ship.pump_on=not ship.pump_on
			hud.queue_redraw()
			get_viewport().set_input_as_handled()
		elif e.keycode==KEY_T:
			toggle_sim_pause()
		elif e.keycode==KEY_Z:
			cycle_time_mode()
			get_viewport().set_input_as_handled()
		elif e.keycode==KEY_Q and slot==6:
			patch_angle=wrapf(patch_angle-deg_to_rad(15.),-PI,PI)
			hud.queue_redraw()
			get_viewport().set_input_as_handled()
		elif e.keycode==KEY_R and slot==6:
			patch_angle=wrapf(patch_angle+deg_to_rad(15.),-PI,PI)
			hud.queue_redraw()
			get_viewport().set_input_as_handled()
		elif e.keycode==KEY_SPACE and not flying and not swimming and not riding and not driving_ship and player.is_on_floor():
			player.velocity.y=6.8
			get_viewport().set_input_as_handled()
		elif e.keycode>=KEY_1 and e.keycode<=KEY_9:
			var idx=e.keycode-KEY_1
			if level>=7:
				if idx<mission.slots.size(): mission.select(idx)
			elif idx<8 or level==5: equip(idx)
			get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT:
			if e.pressed and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
			hud.trigger=e.pressed
		elif e.button_index==MOUSE_BUTTON_WHEEL_UP and e.pressed:
			var md=mission!=null and mission.has_method("driving_active") and mission.driving_active()
			if driving_ship or md: cam_dist=clampf(cam_dist-3.,10.,64.)
			elif riding: car_dist=clampf(car_dist-.8,3.5,14.)
		elif e.button_index==MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			var md=mission!=null and mission.has_method("driving_active") and mission.driving_active()
			if driving_ship or md: cam_dist=clampf(cam_dist+3.,10.,64.)
			elif riding: car_dist=clampf(car_dist+.8,3.5,14.)
	elif e is InputEventMouseMotion and (Input.mouse_mode==Input.MOUSE_MODE_CAPTURED or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)):
		var sens=.0035
		var md=mission!=null and mission.has_method("driving_active") and mission.driving_active()
		if driving_ship or riding or md:
			cam_yaw-=e.relative.x*sens
			cam_pitch=clampf(cam_pitch+e.relative.y*sens,-1.50,1.50)
		else:
			player.rotate_y(-e.relative.x*sens)
			pitch=clampf(pitch-e.relative.y*sens,-1.50,1.50)
			camera.rotation=Vector3(pitch,0.,0.)

func _notification(what):
	if not is_inside_tree() or not ui or demo: return
	if what==NOTIFICATION_WM_GO_BACK_REQUEST:
		if page_id==-1 and not active: return
		if page_id==-4 or fail_shown:leave();return
		if active: menu(3)
		elif page_id==3: resume()
		elif page_id==4 and is_instance_valid(hud):
			hud.load_hud_cfg()
			menu(hud.editor_return_page)
		elif page_id==2: menu(settings_return_page)
		elif page_id==0: get_tree().quit()
		else: menu(0)
	elif what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED] and active:
		menu(3)

func center_menu():
	if not active:
		ui.offset=((get_viewport().get_visible_rect().size-Vector2(1280,720))*.5).floor()

func closest():
	if mission:
		var m_act=mission.action()
		if m_act!="": return [m_act,"mission"]
	if driving_ship: return ["Выйти","ship_exit"]
	if riding: return ["Выйти","exit"]
	var pos=player.position
	if ship and swimming:
		var ledge=ship.boarding(pos)
		if ledge!=null: return ["Вылезти","board",ledge]
	if ship:
		if ship.near_helm(pos): return ["Управлять","ship_drive"]
		var local=ship.hull.to_local(pos)
		var internal_door=ship.interior.nearby_door(local)
		if internal_door!=null: return ["Закрыть" if internal_door.open else "Открыть","ship_door",internal_door]
	for entry in doors:
		var offset=pos-entry.at
		if abs(offset.y)>1.9 or abs(offset.z)>2.05 or abs(offset.x)>entry.width: continue
		for b in entry.leaves:
			if is_instance_valid(b) and not b.is_queued_for_deletion():
				return ["Закрыть" if entry.open else "Открыть","door",entry]
	for pair in cars:
		if pair[1]==0 and pair[0].get_meta("engine_hp",1)>0 and pair[0].position.distance_to(pos)<3.15:
			return ["Сесть","drive",pair[0]]
	return ["Действие","none"]

func move_door(t,entry):
	for idx in entry.leaves.size():
		var leaf=entry.leaves[idx]
		if not is_instance_valid(leaf): continue
		for child in leaf.get_children():
			fracture.anchor_texture(child,child.global_transform)
		if entry.garage:
			leaf.position=entry.at+Vector3((1.+1.86*t)*(-1 if idx==0 else 1),1.47,.19+idx*.012)
		elif entry.has("mount"):
			var angle=t*PI*.49
			leaf.rotation.y=angle
			leaf.position=entry.mount+Vector3(entry.get("hinge_width",1.72)*.5,0,0).rotated(Vector3.UP,angle)
		else:
			leaf.rotation.y=t*PI*.49
			leaf.position=entry.at+Vector3(-.85,1.24,0)+leaf.basis.x*.85

func interact():
	var choice=closest()
	match choice[1]:
		"mission": mission.interact()
		"ship_door":
			ship.interior.toggle_door(choice[2])
		"ship_drive":
			driving_ship=true
			flying=false
			cam_yaw=0.
			cam_pitch=.28
			ship.helm_active=true
			blast_velocity=Vector3.ZERO
			blast_lock=0.
			player.collision_layer=0
			player.velocity=Vector3.ZERO
			hand.hide()
		"ship_exit":
			driving_ship=false
			if ship:
				ship.helm_active=false
				ship.throttle=0.
				ship.rudder=0.
				player.position=ship.hull.to_global(Vector3(-2.1,2.4,0.))
				player.rotation=Vector3(0.,ship.orient.get_euler().y-PI*.5,0.)
			camera.rotation=Vector3(pitch,0.,0.)
			player.collision_layer=8
			hand.show()
		"board":
			player.position=choice[2]
			player.velocity=Vector3.ZERO
			blast_velocity=Vector3.ZERO
			swimming=false
		"door":
			var d=choice[2]
			if d.moving: return
			if d.open:
				var p=player.position-d.at
				if abs(p.z)<.52 and abs(p.x)<d.width-.28: return
				if d.garage and abs(cars[0][0].position.z-d.at.z)<2.22 and abs(cars[0][0].position.x-12)<3.: return
			d.open=not d.open
			d.moving=true
			var anim=world.create_tween().set_trans(Tween.TRANS_SINE)
			anim.tween_method(move_door.bind(d),0. if d.open else 1.,1. if d.open else 0.,.83 if d.garage else .49)
			anim.tween_callback(func(): d.moving=false)
			sound(8,d.at)
		"drive":
			riding=choice[2]
			flying=false
			cam_yaw=0.
			cam_pitch=.22
			blast_velocity=Vector3.ZERO
			blast_lock=0.
			step_out=0.
			player.collision_layer=0
			player.velocity=Vector3.ZERO
			hand.hide()
		"exit":
			var out=riding.position+riding.basis.x*1.54
			if ray(riding.position+Vector3.UP,out+Vector3.UP,[riding.get_rid()]):
				out=riding.position-riding.basis.x*1.54
			player.position=out+Vector3.UP*.25
			player.collision_layer=8
			riding=null
			hand.show()
			speed=0.
			pitch=0.
			camera.rotation=Vector3.ZERO
	hud.queue_redraw()


func drive_step(car):
	var incoming=car.velocity
	car.move_and_slide()
	if incoming.length()<3. or clock<car.get_meta("next_crash",0.): return
	for i in car.get_slide_collision_count():
		var hit=car.get_slide_collision(i)
		var other=hit.get_collider()
		if not is_instance_valid(other) or other.is_queued_for_deletion(): continue
		var strength=-incoming.dot(hit.get_normal())
		if strength<3. or abs(hit.get_normal().y)>.7: continue
		var point=hit.get_position()
		var direction=incoming.normalized()
		car.set_meta("next_crash",clock+.32)
		if other.has_meta("kind"):
			fracture.cut(other,point,clampf(strength*.077,.25,1.35),direction)
		elif other.has_meta("vehicle"):
			fracture.damage_vehicle(other,point,direction,3,false,strength*.034)
		elif other is RigidBody3D:
			if fluid:fluid.wake_deck(other)
			other.apply_central_impulse(direction*min(other.mass*strength,1600.))
			fracture.damage_fallen(other,point,direction,strength*.046,false)
		fracture.damage_vehicle(car,point,-direction,3,false,strength*.032)
		sound(3,point)
		if riding==car: speed*=.44
		break

func current_time_scale()->float:
	if sim_paused or not active: return 1.0
	return manual_time_scale if time_mode==3 else TIME_SPEEDS[clampi(time_mode,0,2)]

func apply_time_scale():
	Engine.time_scale=current_time_scale()
	if hud: hud.queue_redraw()

func cycle_time_mode():
	time_mode=(time_mode+1)%4
	apply_time_scale()

func adjust_manual_time(delta:float):
	time_mode=3
	manual_time_scale=snappedf(clampf(manual_time_scale+delta,0.05,2.0),0.05)
	apply_time_scale()

func toggle_sim_pause():
	sim_paused=not sim_paused
	if sim_paused:
		if debris_meter:debris_meter.freeze(scraps,fluid)
	else:reset_frame_meter()
	if fluid and fluid.solver:fluid.solver.set_physics_process(not sim_paused)
	if ship and ship.hold:
		# Properly wait & finalize any running worker thread BEFORE freezing!
		if ship.hold.task_id!=-1:ship.hold._apply_completed()
		# The last worker reply predates camera movement on pause. Seed
		# only its eye flag for the interval before the next water reply.
		if not sim_paused and ship.hold.paused_index:
			ship.hold.state[55]=1. if underwater else 0.
		ship.hold.paused_index=null
		if not sim_paused and ship.portals_dirty:ship.refresh_portals()
		ship.hold.elapsed=0.
		ship.hold.pending_step=false
		if sim_paused:
			if ship.hold.meter:ship.hold.meter.freeze()
		else:
			ship.hold.meter=preload("res://water_stats.gd").new(fluid_hz)
	apply_time_scale()
	var bodies=[]
	if mission and mission.has_method("pause_bodies"):
		for mb in mission.pause_bodies():
			if is_instance_valid(mb) and mb is RigidBody3D: bodies.append(mb)
	elif mission and "deck" in mission and is_instance_valid(mission.deck):
		bodies.append(mission.deck)
	for b in scraps:
		if is_instance_valid(b) and b is RigidBody3D and not (fluid and fluid.deck.held.has(b.get_instance_id())): bodies.append(b)
	if ship:
		for entry in ship.detached_hulls:
			var db=entry[0]
			if is_instance_valid(db) and db is RigidBody3D: bodies.append(db)
	if sim_paused:
		paused_vels.clear()
		for b in bodies:
			paused_vels[b.get_instance_id()]=[b.linear_velocity,b.angular_velocity,b.sleeping,b.freeze]
			b.freeze=true
	else:
		for b in bodies:
			b.freeze=false
			var id=b.get_instance_id()
			if paused_vels.has(id):
				var v=paused_vels[id]
				b.linear_velocity=v[0]
				b.angular_velocity=v[1]
				b.sleeping=v.size()>2 and v[2]
				if v.size()>3 and v[3]:b.freeze=true
		paused_vels.clear()
	if hud: hud.queue_redraw()

func _process(_dt):
	if active and not demo and not sim_paused and debris_meter:debris_meter.record(fluid)

func update_immersion():
	if not sea_boundary or not camera:return
	var wet:bool=sea_boundary.update_view(ship,camera.global_position,sim_paused,underwater)
	if wet==underwater:return
	underwater=wet
	var env=get_world_3d().environment
	if env:sea_boundary.set_environment(env,wet)
	if hud:hud.queue_redraw()

func _physics_process(dt):
	if not active or demo: return
	# A mission may exit early, pause the map or replace the meter.
	var meter=debris_meter if not sim_paused else null
	if meter:meter.begin()
	_game_tick(dt)
	if meter and meter==debris_meter and not meter.stopped:meter.end_tick()

func _game_tick(dt):
	if not sim_paused:
		clock+=dt
		if mission:
			mission.step(dt)
			if not active:return
			if mission.get("failed")==true and not demo:
				show_fail_screen(mission.title)
				return
		if ship:
			var ship_start=Time.get_ticks_usec()
			ship.step(dt)
			if debris_meter:debris_meter.vessel_us+=Time.get_ticks_usec()-ship_start
			if fluid:
				fluid.step(dt)
				if debris_meter:debris_meter.flow_us+=fluid.step_us
	if ship:
		var wet=ship.is_wet(player.position)
		if wet!=swimming:
			swimming=wet
			if wet and not sim_paused: ship.splash(player.position,.95)
		update_immersion()
	if not sim_paused:
		tick+=dt
		if tick>=.2:
			tick=0.
			burn_step()
			if level==0: stream()
			if level==3 and harbour: harbour.stream(ship.pos if ship else player.position)
			if dirty: collapse()
		if blasts and Engine.get_physics_frames()%5==0:
			var blast=blasts.pop_front()
			boom(blast[0],blast[1],true)
		if fracture:
			var start_bend=Time.get_ticks_usec()
			fracture.step_bending(dt)
			if debris_meter:
				debris_meter.move_us+=fracture.draw_us
				debris_meter.bend_us+=maxi(0,Time.get_ticks_usec()-start_bend-fracture.draw_us)
	update_lasers(dt)
	update_laser_cutter(dt)
	# Seamless endless city traffic stream far past fog distance (no popping in front of player!).
	var pz=player.position.z if player else 0.
	if not sim_paused:
		for pair in cars:
			var b=pair[0]
			if not is_instance_valid(b) or pair[1]==0 or b.get_meta("engine_hp",1.)<=0: continue
			var dir_s=-signf(pair[1])
			var blocked=false
			for other in cars:
				var ob=other[0]
				if ob==b or not is_instance_valid(ob): continue
				if absf(ob.position.x-b.position.x)<1.4:
					var dz=(ob.position.z-b.position.z)*dir_s
					if dz>0. and dz<10.:
						blocked=true
						break
			b.velocity=Vector3.ZERO if blocked else Vector3(0,0,-pair[1])
			if not blocked: drive_step(b)
			if (b.position.z-pz)*dir_s>185.:
				b.position.z=pz-dir_s*randf_range(170.,195.)
				b.set_meta("next_crash",0.)
	var x=hud.axes.x
	var z=-hud.axes.y
	if pc_mode:
		var kx=(1. if Input.is_key_pressed(KEY_D) else 0.)-(1. if Input.is_key_pressed(KEY_A) else 0.)
		var kz=(1. if Input.is_key_pressed(KEY_W) else 0.)-(1. if Input.is_key_pressed(KEY_S) else 0.)
		if slot!=6:
			kx+=(1. if Input.is_key_pressed(KEY_RIGHT) else 0.)-(1. if Input.is_key_pressed(KEY_LEFT) else 0.)
			kz+=(1. if Input.is_key_pressed(KEY_UP) else 0.)-(1. if Input.is_key_pressed(KEY_DOWN) else 0.)
		kx=clampf(kx,-1.,1.)
		kz=clampf(kz,-1.,1.)
		if kx!=0. or kz!=0.:
			x=kx
			z=kz
		if Input.is_key_pressed(KEY_R) and mission and mission.has_method("secondary_interact"):
			pass
		if slot==6 and ship and not driving_ship and not riding:
			var rspd=2.2*dt
			if Input.is_key_pressed(KEY_LEFT): patch_euler.y+=rspd
			if Input.is_key_pressed(KEY_RIGHT): patch_euler.y-=rspd
			if Input.is_key_pressed(KEY_UP): patch_euler.x+=rspd
			if Input.is_key_pressed(KEY_DOWN): patch_euler.x-=rspd
			if Input.is_key_pressed(KEY_Q): patch_euler.z+=rspd
			if Input.is_key_pressed(KEY_R): patch_euler.z-=rspd
		if Input.is_key_pressed(KEY_SPACE) and (flying or swimming):
			player.velocity.y=9. if flying else 4.
		elif (Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C)) and (flying or swimming):
			player.velocity.y=-9. if flying else -3.5
	# Update 3D patch ghost & touch rotation on BOTH PC and mobile!
	if slot==6 and ship and not driving_ship and not riding:
		var mspd=2.2*dt
		if hud and hud.roles:
			var rvals=hud.roles.values()
			if rvals.has("py+"): patch_euler.y+=mspd
			if rvals.has("py-"): patch_euler.y-=mspd
			if rvals.has("px+"): patch_euler.x+=mspd
			if rvals.has("px-"): patch_euler.x-=mspd
			if rvals.has("pz+"): patch_euler.z+=mspd
			if rvals.has("pz-"): patch_euler.z-=mspd
		if not patch_ghost or not is_instance_valid(patch_ghost):
			patch_ghost=MeshInstance3D.new()
			var gm=BoxMesh.new()
			gm.size=Vector3(1.15,.85,.12)*ship.SCALE
			patch_ghost.mesh=gm
			var gmat=StandardMaterial3D.new()
			gmat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			gmat.albedo_color=Color(.75,.52,.28,.48)
			gmat.emission_enabled=true
			gmat.emission=Color("ffbe55")
			gmat.emission_energy_multiplier=.4
			patch_ghost.material_override=gmat
			world.add_child(patch_ghost)
		var g_from=camera.global_position
		var g_hit=patch_target(g_from,-camera.global_basis.z)
		if g_hit:
			patch_ghost.visible=true
			var gn=g_hit.normal.normalized()
			var gb=ship.hull.global_basis.orthonormalized()*g_hit.local_basis
			var he=Vector3(1.15,.85,.12)*.5*ship.SCALE.x
			var ext=absf(gb.x.dot(gn))*he.x+absf(gb.y.dot(gn))*he.y+absf(gb.z.dot(gn))*he.z
			patch_ghost.global_basis=gb
			patch_ghost.global_position=g_hit.position+gn*(ext+.01)
		else:
			patch_ghost.visible=false
	elif patch_ghost and is_instance_valid(patch_ghost):
		patch_ghost.visible=false
	var choice=closest()
	if choice[0]!=hud.action or riding:
		hud.action=choice[0]
		hud.queue_redraw()
	if mission and mission.has_method("driving_active") and mission.driving_active():
		set_player_model_visible(level<7)
		mission.drive(dt,x,z)
		return
	if driving_ship and ship:
		set_player_model_visible(true)
		ship.throttle=0. if hud.roles.values().has("jump") else z
		ship.rudder=x
		player.position=ship.hull.to_global(Vector3(-2.1,2.4,0.))
		var ship_yaw=ship.orient.get_euler().y
		var orbit_basis=Basis(Vector3.UP,ship_yaw-PI*.5+cam_yaw)*Basis(Vector3.RIGHT,-cam_pitch)
		var focus=ship.hull.to_global(Vector3(0.,2.4,0.))
		camera.global_position=focus+orbit_basis.z*cam_dist
		camera.look_at(focus,Vector3.UP)
	elif riding:
		set_player_model_visible(true)
		speed=move_toward(speed,0.,dt*34) if hud.roles.values().has("jump") or riding.get_meta("engine_hp",1.)<=0 else move_toward(speed,z*17,dt*8)
		riding.rotate_y(-x*dt*clamp(speed*.37,-1.,1.)*1.7)
		riding.velocity=-riding.basis.z*speed
		drive_step(riding)
		if not riding: return
		player.position=riding.position+Vector3.UP*.44
		player.rotation.y=riding.rotation.y
		var from=riding.position+Vector3.UP*1.84
		var car_orbit=Basis(Vector3.UP,riding.rotation.y+cam_yaw)*Basis(Vector3.RIGHT,-cam_pitch)
		var behind=from+car_orbit.z*car_dist+Vector3.UP*.45
		var hit=ray(from,behind,[riding.get_rid()])
		camera.global_position=from.lerp(hit.position,.8) if hit else behind
		camera.look_at(from,Vector3.UP)
	else:
		set_player_model_visible(false)
		camera.position=Vector3(0,1.62,0)
		camera.rotation=Vector3(pitch,0.,0.)
		move_player(dt,x,z,choice)
	update_combat(dt,x,z)

func move_player(dt,x,z,choice):
		if level>=7 and mission.has_method("move_special") and mission.move_special(dt,x,z):return
		if flying:
			var fspd=18. if hud.axes.length()>.94 else 11.
			var fv=camera.global_basis*Vector3(x,0,-z)*fspd
			if hud.jump: fv.y+=11.
			if hud.dive: fv.y-=11.
			player.velocity=fv
			player.move_and_slide()
			return
		var v=player.basis*Vector3(x,0,-z)*(7. if hud.axes.length()>.94 else 4.7)
		v*=maxf(.22,1.-blast_velocity.length()/15.)
		v.y=player.velocity.y-22*dt
		if player.is_on_floor() and hud.jump: v.y=maxf(v.y,7.)
		blast_lock=maxf(0.,blast_lock-dt)
		ladder_detach=maxf(0.,ladder_detach-dt)
		if hud.jump and ladder_hold!=null:
			ladder_hold=null
			ladder_detach=.45
		var candidate=null
		if ship:
			candidate=ship.interior.nearby_ladder(ship.hull.to_local(player.global_position))
		if candidate==null:
			for l in ladders:
				var offset=player.position-l[0]
				if absf(offset.x)<1.05 and absf(offset.z)<1.10 and offset.y>-.35 and offset.y<l[1]+.35:
					candidate=l
					break
		if ladder_hold!=null and candidate==null:
			ladder_hold=null
		if ladder_hold==null and candidate!=null and not hud.jump and blast_lock<=0. and ladder_detach<=0.:
			var facing:Vector3
			var contact=false
			if candidate is Dictionary:
				facing=-ship.hull.global_basis.z.normalized()
				var local=ship.hull.to_local(player.global_position)
				contact=absf(local.x-candidate.x)<.53 and local.z<.10 and local.z>-.62
			else:
				facing=-candidate[3]
				var offset=player.position-candidate[0]
				contact=absf(offset.dot(candidate[3]))<.48 and absf(offset.dot(candidate[3].cross(Vector3.UP)))<.53
			if contact and v.dot(facing)>1.:
				ladder_hold=candidate
		if ladder_hold!=null and not hud.jump:
			var anchor:Vector3
			var bottom:float
			var top:float
			if ladder_hold is Dictionary:
				var local=ship.hull.to_local(player.global_position)
				var base_local:Vector3=ladder_hold.base
				anchor=ship.hull.to_global(Vector3(base_local.x,local.y,base_local.z+.03))
				bottom=ship.hull.to_global(base_local).y
				top=ship.hull.to_global(ladder_hold.top).y
			else:
				var normal:Vector3=ladder_hold[3]
				anchor=ladder_hold[0]+normal*.35
				anchor.y=player.position.y
				bottom=ladder_hold[0].y
				top=bottom+ladder_hold[1]
			var toward=anchor-player.global_position
			var face=Vector3.ZERO
			if ladder_hold is Dictionary:
				face=-ship.hull.global_basis.z.normalized()
			else:
				face=-ladder_hold[3]
			var forward=v.dot(face)
			var climb=clampf(forward*(1.15 if forward<0. else .8),-4.2,3.5)
			v.x=clampf(toward.x*5.,-2.,2.)
			v.z=clampf(toward.z*5.,-2.,2.)
			v.y=climb if absf(forward)>.3 else -1.1
			if player.position.y>=top-.18 and player.is_on_floor() and forward>0.:
				ladder_hold=null
				v=player.basis*Vector3(x,0,-z)*4.7
				v.y=0.
			elif player.position.y<=bottom+.10 and player.is_on_floor() and forward<0.:
				ladder_hold=null
		if step_out>0.:
			v.x=step_normal.x*3.
			v.z=step_normal.z*3.
			v.y=0.
			step_out-=dt
		if swimming:
			v.x*=.63
			v.z*=.63
			# Recover to eye height above the surface without hovering on a dry deck.
			var surface_y=ship.surface_at(player.position) if ship else 0.
			var rise=clampf((surface_y-1.02-player.position.y)*6.,-3.,5.)
			v.y=lerpf(clampf(player.velocity.y,-5.,10.),rise,1.-exp(-dt*10.))
			if hud.jump: v.y=5.2
			elif hud.dive: v.y=-5.2
			blast_velocity*=exp(-dt*3.)
		# Water current physically sweeps the player when wading/swimming through surging water!
		var water_flow=Vector3.ZERO
		if ship and not flying and ladder_hold==null and not sim_paused:
			water_flow=ship.water_current_at(player.global_position+Vector3.UP*0.55)
			if not water_flow.is_zero_approx():
				v.x+=water_flow.x*1.15
				v.z+=water_flow.z*1.15
				if swimming: v.y+=water_flow.y*0.35
		v+=blast_velocity
		if player.is_on_floor() and v.y<=0. and ladder_hold==null and not swimming and not hud.jump and blast_velocity.is_zero_approx() and water_flow.is_zero_approx():
			step_over_ledge(Vector3(v.x,0.,v.z)*dt,dt)
		else:
			player.velocity=v
			player.move_and_slide()
		# Player physically pushes debris, planks, ore chunks, furniture and movable RigidBody3Ds!
		var hspd=Vector2(v.x,v.z).length()
		for i in player.get_slide_collision_count():
			var col=player.get_slide_collision(i)
			var obj=col.get_collider()
			if obj is RigidBody3D:
				var n=col.get_normal()
				var push_dir=Vector3(-n.x,0.0,-n.z)
				if push_dir.length_squared()<0.01:
					push_dir=Vector3(v.x,0.0,v.z)
				if push_dir.length_squared()>0.01:
					push_dir=push_dir.normalized()
					var push_force=clampf(hspd*26.0,36.0,220.0)
					if fluid:fluid.wake_deck(obj)
					obj.sleeping=false
					obj.apply_impulse(push_dir*push_force,col.get_position()-obj.global_position)
		if not blast_velocity.is_zero_approx():
			# Retain sliding along a wall, but discard the blocked component.
			for i in player.get_slide_collision_count():
				var normal=player.get_slide_collision(i).get_normal()
				if abs(normal.y)>.7 or blast_velocity.dot(normal)>=0.: continue
				normal.y=0.
				blast_velocity=blast_velocity.slide(normal.normalized())
			var grounded=player.is_on_floor()
			blast_velocity*=exp(-dt*(6. if grounded else 1.))
			blast_velocity=blast_velocity.move_toward(Vector3.ZERO,dt*(20. if grounded else 1.5))

func step_over_ledge(motion:Vector3,dt:float):
	var start:Transform3D=player.global_transform
	const STEP_HEIGHT=.22
	if motion.length_squared()>.00001 and player.test_move(start,motion):
		var raised=start.translated(Vector3.UP*STEP_HEIGHT)
		var ahead=raised.translated(motion)
		if not player.test_move(start,Vector3.UP*STEP_HEIGHT) and not player.test_move(raised,motion):
			var toe=ahead.origin+motion.normalized()*.31
			var support=ray(toe,toe-Vector3.UP*(STEP_HEIGHT+.04))
			if support and support.normal.y>=cos(player.floor_max_angle) and support.position.y>start.origin.y+.004:
				var down=Vector3.DOWN*maxf(0.,ahead.origin.y-support.position.y-.003)
				if not player.test_move(ahead,down):
					player.global_transform=ahead.translated(down)
					player.velocity=motion/dt
					return
	player.velocity=motion/dt+Vector3.DOWN*22.*dt
	player.move_and_slide()

func update_combat(dt,x,z):
	cooldown=max(0.,cooldown-dt)
	hud.jump=false
	if slot!=7 and (hud.trigger or hud.pending) and cooldown<=0:
		fire()
		hud.pending=false
	projectiles(dt)
	var kick=min(1.,cooldown/[.36,.095,.12,.65,.93,.82,.40,.14,.42][slot])
	hand.rotation.x=-sin(kick*PI)*1.5 if slot in [0,3,8] and level<7 else kick*.18
	hand.position.y=-.215+sin(clock*8)*.012*min(1.,abs(x)+abs(z))


func tap(n,p,down):
	var e=InputEventScreenTouch.new()
	e.index=n
	e.position=p
	e.pressed=down
	_input(e)

func swipe(n,p,delta):
	var e=InputEventScreenDrag.new()
	e.index=n
	e.position=p
	e.relative=delta
	_input(e)

func tests():
	menu()
	await get_tree().process_frame
	menu(1)
	await get_tree().process_frame
	menu(2)
	await get_tree().process_frame
	for i in 3:
		start(i)
		await get_tree().physics_frame
		await get_tree().physics_frame
		assert(slot==0)
		if i==0:
			var target=block(Vector3(0,1.77,12),Vector3.ONE,WOOD)
			await get_tree().physics_frame
			fire()
			assert(target.is_queued_for_deletion())
			var tree=trees.values()[0]
			ignite(tree)
			assert(burning.has(tree))
			burning[tree]=0.
			burn_step()
			assert(tree.is_queued_for_deletion())
			player.position=cars[0][0].position+Vector3.RIGHT*2.
			tap(0,hud.use_pos,true)
			assert(riding!=null)
			tap(0,hud.use_pos,false)
			tap(0,hud.use_pos,true)
			assert(riding==null)
			tap(0,hud.use_pos,false)
			for d in doors:
				player.position=d.at+Vector3.BACK*1.3
				tap(0,hud.use_pos,true)
				tap(0,hud.use_pos,false)
				assert(d.open)
			tap(1,hud.base,true)
			swipe(1,hud.base+Vector2.UP*90,Vector2.UP*90)
			tap(2,hud.fire_pos,true)
			swipe(2,hud.fire_pos+Vector2(10,20),Vector2(10,20))
			assert(hud.trigger and pitch<0. and hud.axes.y<-.9)
			tap(1,hud.base,false)
			assert(hud.trigger and hud.axes==Vector2.ZERO)
			tap(2,hud.fire_pos,false)
			tap(1,hud.belt+Vector2(192,25),true)
			assert(slot==2)
			tap(1,hud.belt,false)
			tap(3,hud.pause_pos,true)
			assert(not active)
			resume()
			assert(not hud.trigger)
		print("Map ",i," parts ",parts.size())
		var initial=parts.size()
		collapse()
		print("supported ",parts.size())
		assert(parts.size()==initial)
		for j in 6:
			equip(j)
			fire()
		var total=parts.size()
		boom(parts.keys()[0].position,4)
		assert(parts.size()<total)
		collapse()
		for n in 20: await get_tree().physics_frame
	print("Tests complete")
	get_tree().quit()

func _close_level():
	Engine.time_scale=1.0
	release_world()
	get_world_3d().environment=null

func leave():
	_close_level()
	menu()

func walk_tests():
	start(0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	print("HUD ",hud.size," joystick ",hud.base," fire ",hud.fire_pos)
	assert(hud.fire_pos.x<hud.size.x)
	assert(hud.belt.x>hud.base.x+110)
	assert(hud.use_pos.x-60>hud.belt.x+468)
	for item in doors:
		player.position=item.at+Vector3(0,.02,1.27)
		await get_tree().physics_frame
		assert(closest()[1]=="door")
		tap(0,hud.use_pos,true)
		tap(0,hud.use_pos,false)
		await get_tree().create_timer(.97).timeout
		assert(item.open and not item.moving)
		tap(2,hud.base,true)
		swipe(2,hud.base+Vector2.UP*68,Vector2.UP*68)
		for i in 36: await get_tree().physics_frame
		tap(2,hud.base,false)
		print("Walked through ",item.at," -> ",player.position)
		assert(player.position.z<item.at.z-.42)
	player.position=Vector3(10.5,.08,.5)
	await get_tree().physics_frame
	tap(0,hud.use_pos,true)
	tap(0,hud.use_pos,false)
	assert(riding!=null)
	tap(1,hud.base,true)
	swipe(1,hud.base+Vector2.UP*96,Vector2.UP*96)
	for j in 110: await get_tree().physics_frame
	print("Drove to ",riding.position)
	assert(riding.position.z>8)
	tap(1,hud.base,false)
	tap(0,hud.use_pos,true)
	tap(0,hud.use_pos,false)
	assert(riding==null)
	player.rotation=Vector3.ZERO
	player.position=Vector3(0,.12,.14)
	tap(0,hud.use_pos,true)
	for i in 107: await get_tree().physics_frame
	tap(0,hud.use_pos,false)
	print("Climbed to ",player.position)
	assert(player.position.y>4.)
	start(2)
	player.position=Vector3(12,.08,7.24)
	tap(0,hud.use_pos,true)
	for i in 229: await get_tree().physics_frame
	tap(0,hud.use_pos,false)
	print("Roof ",player.position)
	assert(player.position.y>12.1 and player.position.z<6)
	print("Walk complete")
	get_tree().quit()



func menu_test():
	menu()
	await get_tree().process_frame
	for target in [Vector2(210,330),Vector2(220,375)]:
		for down in [true,false]:
			var event=InputEventMouseButton.new()
			event.position=ui.offset+target
			event.button_index=MOUSE_BUTTON_LEFT
			event.pressed=down
			get_viewport().push_input(event,true)
			await get_tree().process_frame
		for i in 4: await get_tree().process_frame
		print("Menu ",page_id," playing ",active)
	assert(level==0 and active)
	tap(0,hud.pause_pos,true)
	assert(not active)
	_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert(active)
	print("Menu check complete")
	get_tree().quit()
