extends RefCounted

const MACHINE=16
const SCENERY=32
const TREE_COUNT=5
const BEAMS_PER_LOG=3
const TOTAL_BEAMS=TREE_COUNT*BEAMS_PER_LOG

const PINE_WOOD="6e4b30"
const YELLOW="f2ae2e"
const COAL="242b30"
const STEEL="7c878d"
const BRICK="8c4a38"

var g
var root:Node3D
var title="ЛЕСОРУБ"
var hint="Возьмите топор [9] и срубите 5 отмеченных сосен"
var progress=0.0
var complete=false
var failed=false
var goal=null

# Automated continuous factory conveyor line along Z (+6.0 -> -17.0)!
var infeed_pos=Vector3(0.0,0.06,4.2)
var debarker_pos=Vector3(0.0,0.06,-1.0)
var saw_pos=Vector3(0.0,0.06,-10.6)
var switch_pos=Vector3(-2.6,0.06,4.2)
var truck_pos=Vector3(0.0,0.02,-23.5)

var conveyor_on=false
var conveyor_lamp_mat:StandardMaterial3D=null
var conveyor_label:Label3D=null
var debarker_rollers=[]
var saw_blade:Node3D=null
var truck:Node3D=null
var truck_tailgate:Node3D=null
var truck_departing=false
var truck_vel=0.0

var target_trees=[]
var bark_logs=[]
var peeled_logs=[]
var beams=[]
var loaded_beams=0
var carried:RigidBody3D=null
var carried_kind=""
var chop_cooldown=0.0
var warn_timer=0.0
var clock=0.0
var felled_count=0
var debarked_count=0
var sawed_count=0
var crush_bodies=[] # [rb, ttl]

func _init(game):
	g=game

func build():
	root=Node3D.new()
	root.name="LoggerMission"
	g.world.add_child(root)
	build_ground_no_zfight()
	build_sawmill_factory_hall()
	build_truck()
	build_forest_and_yard()
	build_target_trees()
	g.pitch=-.04
	g.camera.rotation.x=g.pitch
	g.player.rotation.y=0.0
	update_hint()

func mbox(parent,p,s,c,k=0,layer=MACHINE,visible=true):
	var b=StaticBody3D.new()
	b.collision_layer=layer; b.collision_mask=0
	parent.add_child(b)
	b.position=p
	if visible: g.mesh(b,Vector3.ZERO,s,c,k)
	g.shape(b,s)
	return b

func glb(parent,asset_name:String,pos:Vector3,rot_y:float=0.0,sc:Vector3=Vector3.ONE):
	var scene=load("res://assets/nadlom/"+asset_name+".glb")
	if not scene: return null
	var n=scene.instantiate()
	n.position=pos; n.rotation.y=rot_y; n.scale=sc
	parent.add_child(n)
	return n

# Solid static decorative GLB with real box collider (so scattered logs, planks & boulders are ALWAYS solid!)
func solid_glb(parent,asset_name:String,pos:Vector3,rot_y:float,sc:Vector3,col_size:Vector3):
	var n=glb(parent,asset_name,pos,rot_y,sc)
	var b=StaticBody3D.new()
	b.collision_layer=1; b.collision_mask=0
	parent.add_child(b)
	b.position=pos
	b.rotation.y=rot_y
	g.shape(b,col_size*sc)
	return n

func build_ground_no_zfight():
	g.ground(Vector3(0,-0.38,0),Vector3(320,0.64,320),"526338") # top = -0.06
	g.ground(Vector3(0,-0.06,-2),Vector3(44,0.12,42),"7d6649") # top = 0.00
	g.ground(Vector3(0,-0.04,-72),Vector3(8.0,0.12,140),"735d42") # top = +0.02
	g.ground(Vector3(0,0.00,-5.5),Vector3(18.0,0.12,24.0),"6c6f6d") # top = +0.06

func build_sawmill_factory_hall():
	var y0=0.06
	for side in [-1,1]:
		var wx=side*8.8
		for iz in range(-16,7,2):
			g.block(Vector3(wx,y0+0.7,iz),Vector3(0.32,1.4,2.0),STEEL,4,true).set_meta("panel",true)
			if iz in [-12,-6,0]:
				g.block(Vector3(wx,y0+3.0,iz),Vector3(0.06,2.4,1.98),g.GLASS,6,true).set_meta("panel",true)
				g.block(Vector3(wx,y0+5.1,iz),Vector3(0.32,1.8,2.0),BRICK,2,true).set_meta("panel",true)
			else:
				g.block(Vector3(wx,y0+3.7,iz),Vector3(0.32,4.6,2.0),BRICK,2,true).set_meta("panel",true)
	for fz in [6.5,-17.5]:
		for fx in [-7.2,-5.2,5.2,7.2]:
			g.block(Vector3(fx,y0+3.0,fz),Vector3(2.0,6.0,0.32),BRICK,2,true).set_meta("panel",true)
		for hx in [-2.6,-0.8,0.8,2.6]:
			g.block(Vector3(hx,y0+5.1,fz),Vector3(1.85,1.8,0.32),STEEL,0,true).set_meta("panel",true)
	for tz in [-15,-9,-3,3]:
		mbox(root,Vector3(0,y0+5.8,tz),Vector3(17.8,0.34,0.34),COAL,0,MACHINE)
		for lx in [-3.8,3.8]:
			g.art.box(root,lx,y0+5.35,tz,1.4,0.18,0.42,COAL)
			g.art.box(root,lx,y0+5.22,tz,1.2,0.10,0.30,"ffebb3",5)
			g.light(Vector3(lx,y0+4.6,tz),"ffe8bc",14,1.6)
	g.slab(Vector3(-9,y0+6.0,-18),18,25,0,"4c5459")
	g.label3(Vector3(0,y0+5.25,6.8),"ЛЕСОПИЛЬНЫЙ ЦЕХ",0.72,YELLOW)

	# CONTINUOUS SOLID CONVEYOR LINE: Infeed (+4.2) -> Debarker (-1.0) -> Transfer (-5.8) -> Sawmill (-10.6) -> Outfeed (-15.4)
	# Flat continuous invisible slide bed at y0+0.96 so dropped logs ALWAYS glide smoothly right across without snagging!
	mbox(root,Vector3(0,y0+0.48,-5.6),Vector3(1.68,0.96,21.6),COAL,0,MACHINE,false)
	glb(root,"sawmill_conveyor",infeed_pos)
	glb(root,"logger_debarker",debarker_pos)
	debarker_rollers.clear()
	for rz in [-1.5,1.5]:
		var roller=Node3D.new()
		root.add_child(roller)
		roller.position=debarker_pos+Vector3(0,1.18,rz)
		g.mesh(roller,Vector3.ZERO,Vector3(0.48,2.05,0.48),STEEL,0,1).rotation.z=PI*0.5
		g.mesh(roller,Vector3(0,0.24,0),Vector3(1.85,0.10,0.10),"d95c26",0)
		debarker_rollers.append(roller)
	# Side pillars solid for debarker
	for sx in [-1.35,1.35]: mbox(root,debarker_pos+Vector3(sx,1.3,0),Vector3(0.4,2.4,5.0),COAL,0,MACHINE,false)
	g.label3(debarker_pos+Vector3(0,3.25,0),"СНЯТИЕ КОРЫ",0.50,YELLOW)
	glb(root,"sawmill_conveyor",Vector3(0,y0,-5.8))
	glb(root,"logger_sawmill",saw_pos)
	for sx in [-1.35,1.35]: mbox(root,saw_pos+Vector3(sx,1.3,0),Vector3(0.4,2.6,5.2),COAL,0,MACHINE,false)
	saw_blade=Node3D.new()
	root.add_child(saw_blade)
	saw_blade.position=saw_pos+Vector3(0,1.58,0)
	g.mesh(saw_blade,Vector3.ZERO,Vector3(1.9,0.08,1.9),STEEL,0,1).rotation.z=PI*0.5
	g.mesh(saw_blade,Vector3.ZERO,Vector3(0.45,0.14,0.45),"d95c26",0,1).rotation.z=PI*0.5
	for ti in 12:
		var ang=float(ti)*TAU/12.0
		g.mesh(saw_blade,Vector3(0,cos(ang)*0.94,sin(ang)*0.94),Vector3(0.09,0.22,0.22),YELLOW,0)
	g.label3(saw_pos+Vector3(0,3.6,0),"РАСПИЛ ×3",0.52,YELLOW)
	glb(root,"sawmill_conveyor",Vector3(0,y0,-15.4))

	# Conveyor START/STOP switch panel right beside the infeed rollers!
	var sw=mbox(root,switch_pos+Vector3(0,0.9,0),Vector3(0.85,1.8,0.8),STEEL,0,MACHINE)
	g.art.box(sw,0,0.25,0.42,0.55,0.5,0.06,COAL)
	var lm=SphereMesh.new(); lm.radius=0.20; lm.height=0.40
	var lamp=MeshInstance3D.new(); lamp.mesh=lm
	conveyor_lamp_mat=StandardMaterial3D.new()
	conveyor_lamp_mat.albedo_color=Color("ff3b28")
	conveyor_lamp_mat.emission_enabled=true
	conveyor_lamp_mat.emission=Color("ff3b28")
	conveyor_lamp_mat.emission_energy_multiplier=3.0
	lamp.material_override=conveyor_lamp_mat
	lamp.position=switch_pos+Vector3(0,2.05,0)
	root.add_child(lamp)
	conveyor_label=Label3D.new()
	root.add_child(conveyor_label)
	conveyor_label.position=switch_pos+Vector3(0,2.75,0)
	conveyor_label.text="ПУСК КОНВЕЙЕРА"
	conveyor_label.font_size=48; conveyor_label.pixel_size=0.012
	conveyor_label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	conveyor_label.modulate=Color("ff5533"); conveyor_label.outline_size=5

	# Dense factory interior — ALL props solid!
	solid_glb(root,"sawmill_workbench",Vector3(-7.6,y0,1.5),PI*0.5,Vector3.ONE,Vector3(2.8,1.5,1.0))
	solid_glb(root,"sawmill_workbench",Vector3(-7.6,y0,-6.0),PI*0.5,Vector3.ONE,Vector3(2.8,1.5,1.0))
	for bz in [-12.5,-14.0]:
		var br=g.block(Vector3(-6.8,y0+0.9,bz),Vector3(0.78,1.8,0.78),g.RED,7,true)
		g.art.box(br,0,0.2,0,0.80,0.14,0.80,g.WHITE)
	var cab=mbox(root,Vector3(-7.9,y0+1.15,-2.5),Vector3(0.75,2.3,1.8),STEEL,0,MACHINE)
	for li in 3: g.art.box(cab,0.39,0.5-li*0.35,0,0.05,0.18,0.18,["40f088","ffc446","ff4433"][li],5)
	g.mesh(root,Vector3(-4.6,y0+0.08,-10.8),Vector3(2.8,0.16,2.8),"ccb07e",4)
	g.mesh(root,Vector3(-4.6,y0+0.08,-1.0),Vector3(2.4,0.16,2.4),"6a4427",4)
	for row in 3:
		for col in 3:
			solid_glb(root,"logger_log_bark",Vector3(5.4+col*0.62,y0+0.26+row*0.46,1.8),0.0,Vector3.ONE,Vector3(0.52,0.50,3.3))
	for row in 4:
		for col in 4:
			solid_glb(root,"logger_beam",Vector3(5.2+col*0.42,y0+0.16+row*0.26,-7.5),0.0,Vector3.ONE,Vector3(0.36,0.24,3.15))
	for row in 3:
		for col in 4:
			solid_glb(root,"logger_beam",Vector3(5.2+col*0.42,y0+0.16+row*0.26,-13.5),0.04,Vector3.ONE,Vector3(0.36,0.24,3.15))
	g.art.pipe(root,Vector3(1.22,y0+4.2,-10.2),Vector3(8.5,y0+4.2,-10.2),0.36,STEEL)

func build_truck():
	truck=Node3D.new()
	truck.name="CargoTruck"
	root.add_child(truck)
	truck.position=truck_pos
	glb(truck,"logger_truck",Vector3.ZERO)
	mbox(truck,Vector3(0,1.1,0.0),Vector3(2.75,2.2,7.1),COAL,0,MACHINE,false)
	truck_tailgate=Node3D.new()
	truck_tailgate.position=Vector3(0,1.15,3.55)
	truck.add_child(truck_tailgate)
	g.mesh(truck_tailgate,Vector3(0,0.45,0),Vector3(2.65,0.9,0.14),"78502e",1)
	truck_tailgate.rotation.x=1.55
	var t_sign=Label3D.new()
	truck.add_child(t_sign)
	t_sign.position=Vector3(0,3.35,3.4)
	t_sign.text="В ГОРОД: 0 / %d"%TOTAL_BEAMS
	t_sign.font_size=54; t_sign.pixel_size=0.013
	t_sign.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	t_sign.modulate=Color(YELLOW); t_sign.outline_size=5
	t_sign.name="TruckLabel"

func build_forest_and_yard():
	for x in [12,20]:
		for z in [-16,-6]:
			g.block(Vector3(x,2.1,z),Vector3(0.32,4.2,0.32),PINE_WOOD,1,true)
	g.slab(Vector3(11,4.1,-17),10,12,1,"634a35")
	for row in 3:
		for col in 3:
			solid_glb(root,"logger_log_bark",Vector3(14.5+col*0.62,0.26+row*0.46,-11.0),0.0,Vector3.ONE,Vector3(0.52,0.50,3.3))
	for p in [Vector3(-14,0,12),Vector3(14,0,12),Vector3(-14,0,-20),Vector3(14,0,-20)]:
		var pole=g.block(p+Vector3.UP*3.6,Vector3(0.22,7.2,0.22),COAL,0,true)
		g.art.box(pole,0,3.4,0.45,1.2,0.3,0.4,COAL)
		g.art.box(pole,0,3.25,0.65,1.0,0.2,0.1,"ffebb3",5)
		g.light(p+Vector3(0,6.6,1.0),"ffe4b0",15,1.2)
	for fx in range(-22,23,3):
		if absf(fx)<6: continue
		g.block(Vector3(fx,0.55,17.5),Vector3(2.8,0.16,0.14),"785334",1,true)
		g.block(Vector3(fx,1.0,17.5),Vector3(2.8,0.14,0.14),"785334",1,true)
		g.block(Vector3(fx-1.4,0.65,17.5),Vector3(0.18,1.3,0.18),"634128",1,true)
	var rng=RandomNumberGenerator.new()
	rng.seed=6606
	for i in 210:
		var ang=rng.randf()*TAU; var dist=rng.randf_range(30.0,104.0)
		var px=cos(ang)*dist; var pz=sin(ang)*dist
		if pz<-15.0 and absf(px)<7.2: continue
		var h=rng.randf_range(8.5,18.0)
		var b=g.block(Vector3(px,h*0.5-0.06,pz),Vector3(0.44,h,0.44),"5f4030",8)
		g.art.pine(b,h,rng.randi())
	# ALL scattered yard boulders & fallen logs have REAL solid collision!
	for i in 22:
		var ang=rng.randf()*TAU; var dist=rng.randf_range(24.0,46.0)
		var px=cos(ang)*dist; var pz=sin(ang)*dist
		if pz<-14.0 and absf(px)<7.5: continue
		var sc=rng.randf_range(1.4,2.6)
		solid_glb(root,"quarry_ore",Vector3(px,0.42,pz),rng.randf()*TAU,Vector3.ONE*sc,Vector3.ONE*0.78)
	for i in 10:
		var ang=rng.randf()*TAU; var dist=rng.randf_range(22.0,40.0)
		var px=cos(ang)*dist; var pz=sin(ang)*dist
		if pz<-14.0 and absf(px)<7.5: continue
		solid_glb(root,"logger_log_bark",Vector3(px,0.24,pz),rng.randf()*TAU,Vector3.ONE,Vector3(0.52,0.50,3.3))

func build_target_trees():
	var spots=[Vector3(-18,0,22),Vector3(-9,0,26),Vector3(0,0,29),Vector3(10,0,26),Vector3(19,0,21)]
	for i in spots.size():
		var p:Vector3=spots[i]
		var h=11.0+float(i%2)*1.8
		var trunk=g.block(p+Vector3.UP*(h*0.5-0.06),Vector3(0.62,h,0.62),"5f4030",8)
		trunk.set_meta("logger_tree",true)
		g.art.pine(trunk,h,7700+i*13)
		g.mesh(trunk,Vector3(0,-h*0.5+1.35,0),Vector3(0.76,0.34,0.76),YELLOW,0,1)
		var mark=Label3D.new()
		root.add_child(mark)
		mark.position=p+Vector3(0,3.2,0)
		mark.text="▼ ТОПОР [9]"
		mark.font_size=54; mark.pixel_size=0.013
		mark.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		mark.modulate=Color(YELLOW); mark.outline_size=5
		target_trees.append({"body":trunk,"pos":p,"height":h,"hp":4,"felled":false,"marker":mark,"id":i})

func spawn_tag(parent:Node3D,text:String,col:String):
	var l=Label3D.new()
	l.text=text; l.position=Vector3(0,0.85,0)
	l.font_size=44; l.pixel_size=0.011
	l.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate=Color(col); l.outline_size=5
	l.name="PickupTag"
	parent.add_child(l)

func spawn_falling_tree(entry):
	if entry.felled: return
	entry.felled=true; felled_count+=1
	var p:Vector3=entry.pos
	if is_instance_valid(entry.marker): entry.marker.queue_free()
	if is_instance_valid(entry.body):
		g.burning.erase(entry.body); entry.body.queue_free()
	var stump=StaticBody3D.new()
	stump.collision_layer=1; stump.collision_mask=0
	root.add_child(stump)
	stump.position=p+Vector3.UP*0.26
	g.mesh(stump,Vector3.ZERO,Vector3(0.68,0.64,0.68),"5f4030",8,1)
	g.shape(stump,Vector3(0.68,0.64,0.68))
	g.mesh(stump,Vector3(0,0.33,0),Vector3(0.64,0.03,0.64),"d7b98b",1,1)
	# Smooth realistic falling trunk CLEAR of the stump (zero bounce/launch off stump top!)
	var away=Vector3(p.x-g.player.global_position.x,0,p.z-g.player.global_position.z)
	if away.length_squared()<0.01: away=Vector3.FORWARD
	else: away=away.normalized()
	var side_axis=Vector3.UP.cross(away).normalized()
	var rb=RigidBody3D.new()
	rb.name="BarkLog%d"%entry.id
	rb.mass=90.0; rb.collision_layer=4; rb.collision_mask=1|4|MACHINE
	rb.linear_damp=0.35; rb.angular_damp=0.40
	rb.set_meta("no_bend",true); rb.set_meta("indestructible_cargo",true)
	root.add_child(rb)
	# Clear vertical clearance above stump top (0.58) so zero explosive bounce!
	rb.global_position=p+Vector3(away.x*0.35,2.52,away.z*0.35)
	glb(rb,"logger_log_bark",Vector3.ZERO)
	rb.rotation.x=PI*0.5
	g.shape(rb,Vector3(0.50,0.50,3.3))
	spawn_tag(rb,"БРЕВНО",YELLOW)
	rb.set_meta("log_kind","bark")
	rb.set_meta(&"debris_profile",preload("res://debris_material.gd").TREE)
	# Pure gentle tipping torque (NO upward bounce velocity!)
	rb.angular_velocity=side_axis*1.45
	rb.linear_velocity=away*0.65
	g.sound(3,p+Vector3.UP*1.5)
	for k in 10:
		g.puff(p+Vector3(randf_range(-0.4,0.4),1.2,randf_range(-0.4,0.4)),"8c623d",0.28,Vector3(randf_range(-2,2),randf_range(1,3),randf_range(-2,2)),0.55)
	bark_logs.append(rb)
	crush_bodies.append([rb,2.2])
	g.scraps.append(rb)
	update_hint()

func chop_nearest()->bool:
	if complete or failed or chop_cooldown>0.0: return false
	var p=g.player.global_position
	var best=null; var best_d=4.0
	for t in target_trees:
		if t.felled: continue
		var d=Vector2(p.x-t.pos.x,p.z-t.pos.z).length()
		if d<best_d: best_d=d; best=t
	if best==null: return false
	if g.slot!=8:
		warn_timer=2.0; title="НУЖЕН ТОПОР!"; hint="Выберите Топор (слот 9), чтобы рубить сосны"
		return true
	chop_cooldown=0.42; g.cooldown=0.42; best.hp-=1
	g.sound(0,best.pos+Vector3.UP*1.3)
	for k in 6:
		g.puff(best.pos+Vector3(randf_range(-0.25,0.25),1.3,randf_range(-0.25,0.25)),"a87d4f",0.22,Vector3(randf_range(-2.2,2.2),randf_range(0.8,2.2),randf_range(-2.2,2.2)),0.45)
	if is_instance_valid(best.marker): best.marker.text="▼ РУБИТЬ (%d/4)"%(4-best.hp)
	if best.hp<=0: spawn_falling_tree(best)
	return true

func on_fire()->bool:
	if g.slot==8 and carried==null: return chop_nearest()
	return false

func pause_bodies()->Array:
	var out=[]
	for list in [bark_logs,peeled_logs,beams]:
		for b in list:
			if is_instance_valid(b): out.append(b)
	return out

func dist_to_log(p:Vector3,rb:RigidBody3D)->float:
	var axis=rb.global_basis.z*1.65
	var a=rb.global_position-axis; var b=rb.global_position+axis
	var ab=b-a
	var t=clampf((p-a).dot(ab)/maxf(0.001,ab.length_squared()),0.0,1.0)
	return p.distance_to(a+ab*t)

func nearest_item(list:Array,p:Vector3,max_d:float)->RigidBody3D:
	var best:RigidBody3D=null; var best_d=max_d
	for item in list:
		if not is_instance_valid(item) or item==carried: continue
		var d=dist_to_log(p,item)
		if d<best_d: best_d=d; best=item
	return best

func action()->String:
	if complete or failed: return ""
	var p=g.player.global_position
	if carried!=null:
		if carried_kind=="beam" and truck and p.distance_to(truck.global_position+Vector3(0,1.2,3.4))<5.6 and not truck_departing:
			return "Погрузить"
		return "Положить"
	if p.distance_to(switch_pos)<3.8:
		return "Стоп конвейер" if conveyor_on else "Пуск конвейер"
	if g.slot==8:
		for t in target_trees:
			if not t.felled and Vector2(p.x-t.pos.x,p.z-t.pos.z).length()<4.0:
				return "Рубить"
	if nearest_item(beams,p,4.4)!=null: return "Взять брусок"
	if nearest_item(peeled_logs,p,4.6)!=null: return "Взять бревно"
	if nearest_item(bark_logs,p,4.8)!=null: return "Взять бревно"
	return ""

func interact():
	if complete or failed: return
	var p=g.player.global_position
	if carried!=null:
		if carried_kind=="beam" and truck and p.distance_to(truck.global_position+Vector3(0,1.2,3.4))<5.6 and not truck_departing:
			var bm=carried; carried=null; carried_kind=""
			beams.erase(bm); g.scraps.erase(bm); bm.queue_free()
			place_loaded_beam()
			return
		# Ordinary physical drop right where player looks (e.g. directly onto the conveyor belt!)
		carried.linear_velocity=Vector3(0,-1.8,0)
		carried.angular_velocity*=0.2
		carried=null; carried_kind=""
		update_hint()
		return
	if p.distance_to(switch_pos)<3.8:
		conveyor_on=not conveyor_on
		var col=Color("40f088") if conveyor_on else Color("ff3b28")
		if conveyor_lamp_mat:
			conveyor_lamp_mat.albedo_color=col; conveyor_lamp_mat.emission=col
		if conveyor_label:
			conveyor_label.text="КОНВЕЙЕР ВКЛ" if conveyor_on else "ПУСК КОНВЕЙЕРА"
			conveyor_label.modulate=col
		g.sound(8,switch_pos)
		update_hint()
		return
	if g.slot==8 and chop_nearest(): return
	for pair in [[beams,"beam",4.4],[peeled_logs,"peeled",4.6],[bark_logs,"bark",4.8]]:
		var hit=nearest_item(pair[0],p,pair[2])
		if hit!=null:
			carried=hit; carried_kind=pair[1]; carried.sleeping=false
			# NEVER trigger false crush death when player voluntarily picks up their own log!
			for ci in range(crush_bodies.size()-1,-1,-1):
				if crush_bodies[ci][0]==hit: crush_bodies.remove_at(ci)
			update_hint()
			return

func place_loaded_beam():
	var idx=loaded_beams; loaded_beams+=1
	var col=idx%5; var row=idx/5
	glb(truck,"logger_beam",Vector3(-0.78+col*0.39,1.32+row*0.28,1.25))
	g.sound(0,truck.global_position+Vector3(0,1.4,2.0))
	var lbl=truck.get_node_or_null("TruckLabel")
	if lbl: lbl.text="В ГОРОД: %d / %d"%[loaded_beams,TOTAL_BEAMS]
	if loaded_beams>=TOTAL_BEAMS:
		truck_departing=true; complete=true; goal=null
		g.sound(6,truck.global_position)
	update_hint()

func swap_to_peeled(rb:RigidBody3D):
	# Seamlessly transform bark log -> peeled log RIGHT AS IT PASSES THROUGH THE DEBARKER!
	bark_logs.erase(rb)
	for ch in rb.get_children():
		if not (ch is CollisionShape3D): ch.queue_free()
	glb(rb,"logger_log_peeled",Vector3.ZERO)
	spawn_tag(rb,"ОЧИЩЕНО","65efb3")
	rb.set_meta("log_kind","peeled")
	peeled_logs.append(rb)
	debarked_count+=1
	g.sound(3,rb.global_position)
	for k in 8:
		g.puff(debarker_pos+Vector3(randf_range(-0.6,0.6),1.5,randf_range(-0.6,0.6)),"7c502b",0.34,Vector3(randf_range(-1.8,1.8),1.4,randf_range(-1.8,1.8)),0.48)
	update_hint()

func split_into_three_beams(rb:RigidBody3D):
	# Smoothly divide peeled log into 3 physical lumber beams RIGHT OUT THE BACK OF THE SAWMILL!
	var pos_s=rb.global_position
	peeled_logs.erase(rb); g.scraps.erase(rb); rb.queue_free()
	for i in BEAMS_PER_LOG:
		var bm=RigidBody3D.new()
		bm.mass=22.0; bm.collision_layer=4; bm.collision_mask=1|4|MACHINE
		bm.set_meta("no_bend",true); bm.set_meta("indestructible_cargo",true)
		bm.set_meta(&"debris_profile",preload("res://debris_material.gd").WOOD)
		root.add_child(bm)
		bm.global_position=Vector3(-0.44+i*0.44,1.30,pos_s.z-0.8)
		glb(bm,"logger_beam",Vector3.ZERO)
		g.shape(bm,Vector3(0.34,0.24,3.15))
		spawn_tag(bm,"БРУСОК","ffffff")
		bm.linear_velocity=Vector3(0,0.0,-2.0)
		beams.append(bm); g.scraps.append(bm)
	sawed_count+=1
	g.sound(1,saw_pos+Vector3.UP*1.3)
	for k in 10:
		g.puff(saw_pos+Vector3(randf_range(-0.4,0.4),1.65,randf_range(-0.4,0.4)),"e5cb94",0.38,Vector3(randf_range(-1.8,1.8),2.0,randf_range(-1.8,1.8)),0.52)
	update_hint()

func on_conveyor_line(pos:Vector3)->bool:
	return absf(pos.x)<1.55 and pos.z>-17.2 and pos.z<6.8 and pos.y>0.7 and pos.y<2.8

func step(dt:float):
	clock+=dt
	chop_cooldown=maxf(0.0,chop_cooldown-dt)
	if warn_timer>0.0:
		warn_timer-=dt
		if warn_timer<=0.0: update_hint()
	# Genuine falling tree crush check (NEVER fires on carried logs or settled logs!)
	for i in range(crush_bodies.size()-1,-1,-1):
		var rec=crush_bodies[i]
		var rb:RigidBody3D=rec[0]
		rec[1]-=dt
		if not is_instance_valid(rb) or rec[1]<=0.0 or rb==carried:
			crush_bodies.remove_at(i); continue
		var pp=g.player.global_position+Vector3.UP*0.9
		if rb.linear_velocity.y<-1.5 and dist_to_log(pp,rb)<1.20 and rb.global_position.y>0.9:
			failed=true
			title="ВАС ПРИДАВИЛО ДЕРЕВОМ!"
			hint=""
			goal=null
			g.sound(3,pp)
			crush_bodies.remove_at(i)
			return
	if carried!=null:
		if not is_instance_valid(carried):
			carried=null; carried_kind=""
		else:
			var hold_p=g.camera.global_position-g.camera.global_basis.z*2.6+Vector3.DOWN*0.25
			carried.linear_velocity=(hold_p-carried.global_position)*12.0
			carried.angular_velocity*=0.80
			carried.rotation.x=lerpf(carried.rotation.x,0.0,minf(1.0,dt*6.0))
			carried.sleeping=false
	# CONTINUOUS REAL CONVEYOR TRANSPORT — put log on ONCE, switch ON, watch it glide through debarker -> peeled -> saw -> 3 beams!
	if conveyor_on:
		for r in debarker_rollers: r.rotate_x(dt*10.0)
		if saw_blade: saw_blade.rotate_x(dt*22.0)
		for lg in bark_logs.duplicate():
			if not is_instance_valid(lg) or lg==carried: continue
			if on_conveyor_line(lg.global_position):
				lg.sleeping=false
				lg.linear_velocity=Vector3(-lg.global_position.x*3.5,0.0,-2.8)
				lg.rotation=lg.rotation.lerp(Vector3.ZERO,minf(1.0,dt*6.0))
				if lg.global_position.z<debarker_pos.z-0.2:
					swap_to_peeled(lg)
		for pl in peeled_logs.duplicate():
			if not is_instance_valid(pl) or pl==carried: continue
			if on_conveyor_line(pl.global_position):
				pl.sleeping=false
				pl.linear_velocity=Vector3(-pl.global_position.x*3.5,0.0,-2.8)
				pl.rotation=pl.rotation.lerp(Vector3.ZERO,minf(1.0,dt*6.0))
				if pl.global_position.z<saw_pos.z-0.2:
					split_into_three_beams(pl)
		for bm in beams:
			if not is_instance_valid(bm) or bm==carried: continue
			if on_conveyor_line(bm.global_position) and bm.global_position.z>-16.0:
				bm.sleeping=false
				bm.linear_velocity=Vector3(0.0,0.0,-1.8)
	if truck_departing and truck:
		if truck_tailgate and truck_tailgate.rotation.x>0.02:
			truck_tailgate.rotation.x=move_toward(truck_tailgate.rotation.x,0.0,dt*2.4)
		else:
			truck_vel=minf(truck_vel+dt*4.8,14.0)
			truck.position.z-=truck_vel*dt
			if randf()<0.3:
				g.puff(truck.position+Vector3(0,0.4,3.4),"9e9381",0.48,Vector3(randf_range(-0.6,0.6),1.2,1.5),0.8)
	if warn_timer<=0.0 and int(clock*4.0)!=int((clock-dt)*4.0):
		update_hint()

func update_hint():
	if failed: return
	if complete:
		title="ЛЕСОРУБ — ОТПРАВЛЕНО!"
		hint="Все 15 брусьев загружены — грузовик едет в город!"
		progress=1.0; goal=null; return
	progress=clampf((float(felled_count)*0.04+float(debarked_count)*0.04+float(sawed_count)*0.04+float(loaded_beams)*0.026),0.0,0.99)
	if carried!=null:
		match carried_kind:
			"bark":
				title="НА КОНВЕЙЕР"
				hint="Положите бревно на конвейер у входа и включите пуск!"
				goal=infeed_pos
			"peeled":
				title="ОЧИЩЕНО → ПИЛОРАМА"
				hint="Положите бревно на конвейер — станок распилит его на 3 бруска"
				goal=saw_pos
			"beam":
				title="ПОГРУЗКА В ГРУЗОВИК"
				hint="Несите брусок в кузов грузовика (%d / %d)"%[loaded_beams,TOTAL_BEAMS]
				goal=truck.global_position+Vector3(0,1.4,3.5) if truck else null
		return
	if not beams.is_empty():
		title="БРУСКИ → ГРУЗОВИК"
		hint="Заберите готовые бруски с конвейера (%d / %d)"%[loaded_beams,TOTAL_BEAMS]
		var nb=nearest_item(beams,g.player.global_position,120.0)
		goal=nb.global_position if nb else null; return
	if not peeled_logs.is_empty():
		title="КОНВЕЙЕР ОБРАБАТЫВАЕТ..."
		hint="Включите пуск конвейера у входа!" if not conveyor_on else "Бревно едет на пилораму!"
		goal=switch_pos if not conveyor_on else saw_pos; return
	if not bark_logs.is_empty():
		title="БРЕВНО → НА КОНВЕЙЕР"
		hint="Положите бревно на ролики конвейера и нажмите пуск"
		var nl=nearest_item(bark_logs,g.player.global_position,120.0)
		goal=nl.global_position if nl else infeed_pos; return
	if felled_count<TREE_COUNT:
		title="СРУБИТЕ СОСНЫ (%d / %d)"%[felled_count,TREE_COUNT]
		hint="Возьмите Топор [9] и рубите помеченные сосны"
		var best=null; var bd=999.0
		for t in target_trees:
			if t.felled: continue
			var d=g.player.global_position.distance_to(t.pos)
			if d<bd: bd=d; best=t
		goal=best.pos if best else null
