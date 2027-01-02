extends RefCounted

const CONTAINER_MODELS=["ship_container","ship_container_blue","ship_container_teal","ship_container_ochre"]
const CONTAINER_COUNT=8
const SEABED_Y=preload("res://ship.gd").SEABED_Y
# Doubled scenic S-curve storm voyage (760 m long, 270 m wide!) with real pine-forested islands & fair reef passes!
const DEST_POS=Vector3(740.0,0.0,-30.0)
const DEST_RADIUS=48.0
const CANYON_HALF_Z=135.0

var g
var root:Node3D
var title="ДОСТАВКА В ШТОРМ"
var hint="Садитесь за штурвал «Севера» и ведите судно к порту"
var progress=0.0
var complete=false
var failed=false
var goal=DEST_POS

var sea_node:Node3D=null
var sea_material:ShaderMaterial=null
var rain:CPUParticles3D=null
var lightning_timer=5.5
var lightning_flash=0.0
var base_sun_energy=0.68
var storm_obstacles=[]
var underwater_bases:Array[Transform3D]=[]
var buoys=[]
var containers=[]
var saved_count=CONTAINER_COUNT
var flood_pct=0.0
var clock=0.0

func _init(game):
	g=game

func glb(parent,asset_name:String,pos:Vector3,rot_y:float=0.0,sc:Vector3=Vector3.ONE):
	var scene=load("res://assets/nadlom/"+asset_name+".glb")
	if not scene: return null
	var n=scene.instantiate()
	n.position=pos; n.rotation.y=rot_y; n.scale=sc
	parent.add_child(n)
	return n

func build():
	root=Node3D.new()
	root.name="StormMission"
	g.world.add_child(root)
	setup_storm_atmosphere()
	build_storm_sea()
	build_islands_reefs_and_port()
	spawn_real_sever_ship()
	spawn_loose_containers()
	g.player.position=g.ship.hull.to_global(Vector3(-2.6,2.25,3.2))
	g.player.rotation.y=-PI*0.5
	g.pitch=-0.03
	g.camera.rotation.x=g.pitch
	update_hint()

func setup_storm_atmosphere():
	var env=g.get_world_3d().environment
	if env:
		if env.sky and env.sky.sky_material is PanoramaSkyMaterial:
			env.sky.sky_material.energy_multiplier=0.38
		env.ambient_light_color=Color("748b9c")
		env.ambient_light_energy=0.52
		env.fog_light_color=Color("526573")
		env.fog_density=0.0022
		env.fog_sky_affect=0.52
	if g.sun:
		g.sun.light_color=Color("bfd0de")
		g.sun.light_energy=base_sun_energy
	rain=CPUParticles3D.new()
	rain.amount=200 if g.quality==0 else 380
	rain.lifetime=0.80; rain.preprocess=0.4
	rain.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents=Vector3(24,1,24)
	rain.direction=Vector3(-0.30,-1.0,0.16).normalized()
	rain.spread=4.0
	rain.initial_velocity_min=26.0; rain.initial_velocity_max=34.0
	rain.gravity=Vector3.ZERO
	var drop=BoxMesh.new(); drop.size=Vector3(0.032,0.82,0.032)
	var dmat=StandardMaterial3D.new()
	dmat.albedo_color=Color(0.75,0.86,0.96,0.42)
	dmat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material=dmat
	rain.mesh=drop
	root.add_child(rain)

func build_storm_sea():
	g.ground(Vector3(360,SEABED_Y-1.,0),Vector3(2000,2,2000),"0f2630")
	sea_material=ShaderMaterial.new()
	sea_material.shader=preload("res://sea.gdshader")
	var noise=FastNoiseLite.new(); noise.frequency=0.068; noise.fractal_octaves=4
	var waves=noise.get_seamless_image(256,256,false,false,0.2)
	var detail=waves.duplicate(); detail.bump_map_to_normal_map(1.6)
	waves.generate_mipmaps(); detail.generate_mipmaps()
	sea_material.set_shader_parameter("swell",ImageTexture.create_from_image(waves))
	sea_material.set_shader_parameter("detail",ImageTexture.create_from_image(detail))
	sea_material.set_shader_parameter("quay_enabled",0.0)
	sea_material.set_shader_parameter("ship_mask",1.0)
	sea_material.set_shader_parameter("wave_amp",1.85)
	sea_material.set_shader_parameter("storm_mix",0.72)
	sea_node=preload("res://sea_tiles.gd").build("StormSea",1800.,3.5,sea_material)
	sea_node.position=Vector3(360,0,0)
	root.add_child(sea_node)

func add_foundation(body:StaticBody3D,radius:float,height:float):
	var col=CollisionShape3D.new()
	var cyl=CylinderShape3D.new()
	cyl.radius=radius
	cyl.height=height-SEABED_Y
	col.shape=cyl
	col.position.y=(height+SEABED_Y)*.5
	body.add_child(col)
	var center=body.position+Vector3.UP*((SEABED_Y-.4)*.5)
	var scale=Vector3(radius,-.4-SEABED_Y,radius)
	underwater_bases.append(Transform3D(Basis.from_scale(scale),center))

# One instanced mesh for the submerged parts of all islands and reefs.
func bake_foundations():
	var cylinder=CylinderMesh.new()
	cylinder.top_radius=1.
	cylinder.bottom_radius=1.
	cylinder.height=1.
	cylinder.radial_segments=18
	cylinder.rings=0
	cylinder.cap_bottom=false
	var batch=MultiMesh.new()
	batch.mesh=cylinder
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.instance_count=underwater_bases.size()
	for i in underwater_bases.size():batch.set_instance_transform(i,underwater_bases[i])
	underwater_bases.clear()
	var bases=MultiMeshInstance3D.new()
	bases.name="SubmergedRock"
	bases.multimesh=batch
	bases.material_override=g.material("3d474d",4)
	bases.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bases)

func add_sea_stack(pos:Vector3,radius:float,height:float,use_b:bool=false):
	var stack=StaticBody3D.new()
	stack.collision_layer=1; stack.collision_mask=0
	root.add_child(stack)
	stack.position=pos
	add_foundation(stack,radius,height)
	glb(stack,"storm_stack_b" if use_b else "storm_stack_a",Vector3.ZERO,pos.x*0.37+pos.z*0.19,Vector3(radius*1.08,height*0.36,radius*1.08))
	var foam_ring=MeshInstance3D.new()
	var fm=CylinderMesh.new()
	fm.top_radius=radius*1.28; fm.bottom_radius=radius*1.48; fm.height=0.22; fm.radial_segments=14
	foam_ring.mesh=fm
	var fmat=StandardMaterial3D.new()
	fmat.albedo_color=Color(0.76,0.88,0.94,0.44)
	fmat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA; fmat.roughness=0.85
	foam_ring.material_override=fmat; foam_ring.position.y=0.2
	stack.add_child(foam_ring)
	storm_obstacles.append(["circle",Vector3(pos.x,0,pos.z),radius,height+2.0])

# REAL PINE-FORESTED NORTHERN ISLANDS (sand shore + grassy dome + rocky outcrop + real pines!)
func add_island(pos:Vector3,radius:float,height:float,seed_val:int):
	var isl=StaticBody3D.new()
	isl.collision_layer=1; isl.collision_mask=0
	root.add_child(isl)
	isl.position=pos
	add_foundation(isl,radius,height)
	# Smooth sloped natural beach + mossy grassy dome hill (NOT a flat cake cylinder!)
	var sand=MeshInstance3D.new()
	var sm=CylinderMesh.new(); sm.top_radius=radius*0.86; sm.bottom_radius=radius*1.08; sm.height=2.8; sm.radial_segments=18
	sand.mesh=sm; sand.material_override=g.surface("concrete_wall_004",3.5,"9a8d72",1.0,0.92,1.0)
	sand.position.y=0.4; isl.add_child(sand)
	var hill=MeshInstance3D.new()
	var hm=SphereMesh.new(); hm.radius=radius*0.88; hm.height=height*1.45; hm.radial_segments=18; hm.rings=8
	hill.mesh=hm; hill.material_override=g.surface("grass_ground",5.5,"729268",1.1,0.96,1.2,true)
	hill.position.y=0.2; isl.add_child(hill)
	# Sculpted granite ridge on crest
	glb(isl,"storm_stack_b",Vector3(radius*0.2,height*0.4,-radius*0.18),seed_val,Vector3(radius*0.42,height*0.32,radius*0.42))
	# Real lush pine forest crowning the island!
	var rng=RandomNumberGenerator.new()
	rng.seed=seed_val
	for ti in int(clampf(radius*0.45,6,16)):
		var ang=rng.randf()*TAU
		var d=rng.randf_range(radius*0.12,radius*0.62)
		var th=rng.randf_range(7.0,13.5)
		var tb=StaticBody3D.new()
		tb.collision_layer=1; tb.collision_mask=0
		isl.add_child(tb)
		tb.position=Vector3(cos(ang)*d,height*0.68+th*0.45,sin(ang)*d)
		g.mesh(tb,Vector3.ZERO,Vector3(0.45,th,0.45),"5f4030",8)
		g.art.pine(tb,th,rng.randi())
	# Coastal shoreline foam collar
	var foam=MeshInstance3D.new()
	var fm=CylinderMesh.new(); fm.top_radius=radius*1.12; fm.bottom_radius=radius*1.26; fm.height=0.22; fm.radial_segments=18
	foam.mesh=fm
	var fmat=StandardMaterial3D.new()
	fmat.albedo_color=Color(0.76,0.88,0.94,0.42); fmat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	foam.material_override=fmat; foam.position.y=0.22
	isl.add_child(foam)
	storm_obstacles.append(["circle",Vector3(pos.x,0,pos.z),radius,height+6.0])

func add_buoy(pos:Vector3,is_red:bool):
	var b=Node3D.new()
	root.add_child(b)
	b.position=pos
	glb(b,"storm_buoy_red" if is_red else "storm_buoy_green",Vector3.ZERO)
	g.light(Vector3(0,4.6,0),"ff452e" if is_red else "2ee68d",18,1.8).reparent(b,false)
	buoys.append([b,pos.x,pos.z,pos.x*0.11+pos.z*0.17])

func build_islands_reefs_and_port():
	# Outer impassable fjord canyon walls framing the WIDE 270 m × 890 m archipelago!
	for side in [-1,1]:
		var bz=side*(CANYON_HALF_Z+20.0)
		storm_obstacles.append(["box",Vector3(365.0,0.0,bz),Vector3(440.0,0.0,20.0),40.0])
		for cx in range(-50,820,68):
			add_sea_stack(Vector3(cx,0,side*(CANYON_HALF_Z+16.0)),26.0,34.0,(cx/68)%2==0)
	storm_obstacles.append(["box",Vector3(-68.0,0.0,0.0),Vector3(16.0,0.0,150.0),40.0])
	for rz in [-95,-48,0,48,95]:
		add_sea_stack(Vector3(-64.0,0,rz),24.0,34.0,rz==0)

	# REAL SCENIC PINE-FORESTED ISLANDS forming a dramatic winding S-curve archipelago!
	add_island(Vector3(170,0,58),34.0,14.0,9101)
	add_island(Vector3(310,0,-68),38.0,16.0,9202)
	add_island(Vector3(475,0,52),32.0,13.0,9303)
	add_island(Vector3(605,0,-72),28.0,12.0,9404)
	add_island(Vector3(245,0,104),24.0,11.0,9505)
	add_island(Vector3(535,0,-102),25.0,12.0,9606)

	# Smaller fair rocky reefs & skerries with WIDE navigable passes (40–55 m clear!)
	var reefs=[
		[Vector3(92,0,-38),7.5,10.0,false],
		[Vector3(112,0,34),6.5,9.0,true],
		[Vector3(158,0,-66),8.0,12.0,true],
		[Vector3(222,0,-24),6.5,8.5,false],
		[Vector3(268,0,18),7.5,11.0,true],
		[Vector3(352,0,48),8.5,13.0,false],
		[Vector3(378,0,-8),6.0,8.0,true],
		[Vector3(418,0,-52),7.5,10.5,false],
		[Vector3(445,0,106),8.5,14.0,true],
		[Vector3(522,0,-16),6.8,9.5,false],
		[Vector3(556,0,32),7.2,11.0,true],
		[Vector3(626,0,18),6.5,9.0,false],
		[Vector3(662,0,-52),8.0,12.0,true],
	]
	for r in reefs: add_sea_stack(r[0],r[1],r[2],r[3])
	bake_foundations()

	# Clear S-curve fairway buoys guiding the captain around islands & skerries!
	var fairway=[
		[Vector3(90,0,-16),true],[Vector3(90,0,14),false],
		[Vector3(180,0,-52),true],[Vector3(180,0,-14),false],
		[Vector3(295,0,-10),true],[Vector3(295,0,30),false],
		[Vector3(400,0,18),true],[Vector3(400,0,58),false],
		[Vector3(500,0,-34),true],[Vector3(500,0,6),false],
		[Vector3(615,0,-30),true],[Vector3(615,0,6),false],
		[Vector3(698,0,-50),true],[Vector3(698,0,-10),false],
	]
	for by in fairway: add_buoy(by[0],by[1])

	# Destination Harbor Pier + Striped Lighthouse + Portal Crane + Port Cargo
	var pier_p=DEST_POS+Vector3(34,0,0)
	g.ground(pier_p+Vector3(0,(2.+SEABED_Y)*.5,0),Vector3(50,2.-SEABED_Y,132),"6f7473")
	storm_obstacles.append(["box",Vector3(pier_p.x,0,pier_p.z),Vector3(25,0,66),7.0])
	glb(root,"storm_lighthouse",DEST_POS+Vector3(38,2.0,-22))
	g.light(DEST_POS+Vector3(38,31.5,-22),"ffdc7a",95,5.5)
	glb(root,"storm_port_crane",DEST_POS+Vector3(18,2.0,14),0.0)
	for ci in 4:
		g.art.attach_glb(root,CONTAINER_MODELS[ci],DEST_POS+Vector3(38,2.0,4.0+ci*6.8),PI*0.5,Vector3.ONE)
	var glbl=Label3D.new()
	root.add_child(glbl)
	glbl.position=DEST_POS+Vector3(0,36.0,0)
	glbl.text="▼ ПОРТ НАЗНАЧЕНИЯ"
	glbl.font_size=96; glbl.pixel_size=0.055
	glbl.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	glbl.modulate=Color("65efb3"); glbl.outline_size=8

func spawn_real_sever_ship():
	g.fluid=preload("res://fluid.gd").new(g)
	g.ship=preload("res://ship.gd").new(g)
	var s=g.ship
	s.pos=Vector3(0,0,0); s.hull.position=Vector3(0,0,0)
	s.unmoored=true; s.harbour_quay_enabled=false; s.skip_default_cargo=true
	s.wave_amp=1.85; s.storm_mix=0.72
	s.storm_wind=Vector3(0.0,0.0,0.20)
	s.sea_material=sea_material
	s.obstacles=storm_obstacles
	s.build()

func spawn_loose_containers():
	var spots=[
		Vector3(8.0,2.98,-2.0),Vector3(8.0,2.98,2.0),
		Vector3(12.2,2.98,-2.0),Vector3(12.2,2.98,0.0),Vector3(12.2,2.98,2.0),
		Vector3(-17.8,2.80,-1.8),Vector3(-17.8,2.80,1.8),Vector3(-15.5,4.32,0.0),
	]
	for i in CONTAINER_COUNT:
		var lp:Vector3=spots[i]
		var wp=g.ship.hull.to_global(lp)
		var size=Vector3(3.6,1.50,1.45)*g.ship.SCALE
		var cb=RigidBody3D.new()
		cb.name="StormContainer%d"%i
		cb.mass=1100.0; cb.collision_layer=4; cb.collision_mask=1|4
		cb.linear_damp=0.25; cb.angular_damp=0.40
		cb.set_meta("indestructible_cargo",true); cb.set_meta("no_bend",true)
		root.add_child(cb)
		cb.global_position=wp; cb.global_basis=g.ship.orient
		g.shape(cb,size)
		var mdl=g.art.attach_glb(cb,CONTAINER_MODELS[i%CONTAINER_MODELS.size()],Vector3(0,-size.y*0.5,0),0.0,Vector3(0.60,0.59,0.59)*g.ship.SCALE.x)
		if mdl==null: g.mesh(cb,Vector3.ZERO,size,["b53624","287a81","f6a82e","315a63"][i%4],0)
		var straps=[]
		for sx in [-size.x*0.36,size.x*0.36]:
			straps.append(g.mesh(cb,Vector3(sx,-size.y*0.42,0),Vector3(0.14,0.28,size.z+0.36),"f2ae2e",0))
		containers.append({"body":cb,"local_home":lp,"straps":straps,"lashed":true,"lost":false})

func pause_bodies()->Array:
	var out=[]
	for c in containers:
		if is_instance_valid(c.body): out.append(c.body)
	return out

func action()->String: return ""
func interact(): pass

func is_on_ship(cb:RigidBody3D)->bool:
	var ship=g.ship
	if not ship: return false
	var lp=ship.hull.to_local(cb.global_position)
	return absf(lp.x)<22.5 and absf(lp.z)<5.8 and lp.y>0.2 and lp.y<9.0

func compute_flood_pct(ship)->float:
	var bay_avg=(ship.flooded/float(ship.BAYS))*100.0
	var total_kg=0.0; var cap_total=0.0
	for bi in ship.BAYS:
		total_kg+=ship.hold.state[12+bi]
		cap_total+=ship.bay_capacity(bi)*ship.RHO
	var mass_pct=(total_kg/maxf(1.0,cap_total*0.45))*100.0
	var sub_pct=clampf((-ship.pos.y-1.2)/6.5*100.0,0.0,100.0)
	return clampf(maxf(bay_avg,maxf(mass_pct,sub_pct)),0.0,100.0)

func step(dt:float):
	clock+=dt
	if rain and g.camera:
		rain.global_position=g.camera.global_position+Vector3(0,14.0,0)
	if g.ship:
		for bd in buoys:
			var bn:Node3D=bd[0]; var bx:float=bd[1]; var bz:float=bd[2]; var ph:float=bd[3]
			bn.position.y=g.ship.wave_height(bx,bz)-0.18
			bn.rotation.z=sin(clock*1.4+ph)*0.09
			bn.rotation.x=cos(clock*1.1+ph*0.7)*0.07
	lightning_timer-=dt
	if lightning_timer<=0.0:
		lightning_timer=randf_range(6.0,13.5); lightning_flash=0.28
		if g.sun: g.sun.light_energy=3.0
	elif lightning_flash>0.0:
		lightning_flash=maxf(0.0,lightning_flash-dt)
		if g.sun: g.sun.light_energy=lerpf(base_sun_energy,3.0,lightning_flash/0.28)
	var ship=g.ship
	if ship:
		if absf(ship.pos.z)>CANYON_HALF_Z:
			ship.pos.z=clampf(ship.pos.z,-CANYON_HALF_Z,CANYON_HALF_Z); ship.lin_vel.z*=-0.35
		if ship.pos.x<-50.0:
			ship.pos.x=-50.0; ship.lin_vel.x=maxf(0.0,ship.lin_vel.x)
		var heel=acos(clampf(ship.orient.y.y,-1.0,1.0))
		var storm_jerk=ship.ang_vel.length()
		var on_deck=0
		for c in containers:
			var cb:RigidBody3D=c.body
			if not is_instance_valid(cb): c.lost=true; continue
			var wy=ship.wave_height(cb.global_position.x,cb.global_position.z)
			if not c.lost and cb.global_position.y<wy-1.2:
				c.lost=true; ship.splash(cb.global_position,1.5); g.sound(3,cb.global_position)
			if c.lashed:
				var target_w=ship.hull.to_global(c.local_home)
				var snap=clock>2.0 and (heel>0.28 or storm_jerk>0.36 or ship.crash_cooldown>0.32)
				if snap:
					c.lashed=false
					for st in c.straps:
						if is_instance_valid(st): st.queue_free()
					c.straps.clear(); g.sound(0,cb.global_position)
					cb.linear_velocity+=ship.orient*Vector3(randf_range(-0.6,0.6),0.3,randf_range(-2.2,2.2))
				else:
					cb.global_position=target_w; cb.global_basis=ship.orient
					cb.linear_velocity=ship.lin_vel; cb.angular_velocity=ship.ang_vel
			else:
				if cb.global_position.y>wy:
					cb.linear_velocity+=Vector3(ship.orient.x.y,0,ship.orient.z.y)*-3.8*dt
			if not c.lost and is_on_ship(cb): on_deck+=1
		saved_count=on_deck
		flood_pct=compute_flood_pct(ship)
		var dist=Vector2(ship.pos.x-DEST_POS.x,ship.pos.z-DEST_POS.z).length()
		progress=clampf(1.0-dist/740.0,0.0,1.0)
		if not complete and not failed:
			if flood_pct>50.0:
				failed=true; title="СУДНО ЗАТОНУЛО (%.0f%% > 50%%)"%flood_pct; hint=""; goal=null
			elif dist<DEST_RADIUS:
				complete=true
				title="РЕЙС ЗАВЕРШЁН!"
				hint="Доставлено контейнеров: %d / %d  •  Затопление: %.0f%%"%[saved_count,CONTAINER_COUNT,flood_pct]
				progress=1.0; goal=null
		if int(clock*4.0)!=int((clock-dt)*4.0): update_hint()

func update_hint():
	if failed or complete: return
	if not g.driving_ship:
		title="ДОСТАВКА В ШТОРМ  •  %d/%d конт."%[saved_count,CONTAINER_COUNT]
		hint="Идите в рубку, нажмите «Управлять» и ведите «Север» к маяку!"
	else:
		title="К ПОРТУ  •  %d/%d конт.  •  Затоп.: %.0f%%"%[saved_count,CONTAINER_COUNT,flood_pct]
		hint="Плывите по буям мимо островов! Поражение при > 50%"

func draw_extra_hud(hud,info:Vector2):
	var p=info+Vector2(0,70)
	hud.panel(p,Vector2(246,68),Color("0c161dd9"),12)
	var danger=flood_pct>32.0
	var bar_col=Color("ff553a") if danger else Color("5cd7f1")
	hud.caption(p+Vector2(14,17),"Затопление: %.0f%% / 50%%"%flood_pct,14,bar_col if danger else Color("f3f2e9"),false)
	hud.draw_rect(Rect2(p+Vector2(14,28),Vector2(218,8)),Color("ffffff2a"))
	hud.draw_rect(Rect2(p+Vector2(14,28),Vector2(218*clampf(flood_pct/50.0,0.0,1.0),8)),bar_col)
	hud.caption(p+Vector2(14,52),"Контейнеры: %d / %d"%[saved_count,CONTAINER_COUNT],14,Color("ffc446"),false)
