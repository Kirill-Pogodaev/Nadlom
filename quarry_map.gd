extends RefCounted

const MACHINE=16
const SCENERY=32
const REQUIRED_ORE=6

const YELLOW="f2ae2e"
const COAL="242b30"
const STEEL="7c878d"
const RUST="9c4a33"
const ROCK_DARK="63615c"
const ROCK_LIGHT="8f8b81"
const ORE_COL="9b7b56"
const DIRT="7a664c"

var g
var root:Node3D
var title="КАРЬЕР"
var hint="Установите C4 на отмеченную стену забоя"
var progress=0.0
var complete=false
var failed=false
var goal=null

var blast_center=Vector3(-2.0,2.2,-20.0)
var blast_blocks=[]
var c4_placed=false
var c4_node:Node3D=null
var c4_timer=-1.0
var blasted=false
var c4_marker:Label3D=null
var c4_lamp:OmniLight3D=null

var ore_chunks=[]
var gravel_chips=[]
var carried:RigidBody3D=null

var truck:VehicleBody3D=null
var truck_cab_col:StaticBody3D=null
var truck_bed:AnimatableBody3D=null
var truck_tailgate:Node3D=null
var truck_tailgate_col:CollisionShape3D=null
var truck_wheels=[]
var driving=false
var truck_speed=0.0
var bed_angle=0.0
var bed_target=0.0
var bed_floor_y=1.32

var shredder_pos=Vector3(34.0,4.5,-16.0)
var switch_pos=Vector3(24.0,4.5,-11.0)
var shredder_on=false
var shredder_rotors=[]
var shredder_lamp_mat:StandardMaterial3D=null
var shredder_marker:Label3D=null
var crushed=0
var clock=0.0

func _init(game):
	g=game

func build():
	root=Node3D.new()
	root.name="QuarryMission"
	g.world.add_child(root)
	build_terrain()
	build_buildings_and_props()
	build_blast_face()
	build_shredder()
	build_truck()
	build_rim_scenery()
	goal=Vector3(blast_center.x,blast_center.y,-18.0)
	g.pitch=-.04
	g.camera.rotation.x=g.pitch
	g.player.rotation.y=-0.65
	g.cam_dist=11.5
	update_hint()

func mbox(parent,p,s,c,k=0,layer=MACHINE,visible=true):
	var b=StaticBody3D.new()
	b.collision_layer=layer
	b.collision_mask=0
	parent.add_child(b)
	b.position=p
	if visible: g.mesh(b,Vector3.ZERO,s,c,k)
	g.shape(b,s)
	return b

func glb(parent,asset_name:String,pos:Vector3,rot_y:float=0.0,sc:Vector3=Vector3.ONE):
	var scene=load("res://assets/nadlom/"+asset_name+".glb")
	if not scene: return null
	var n=scene.instantiate()
	n.position=pos
	n.rotation.y=rot_y
	n.scale=sc
	parent.add_child(n)
	return n

# Recursively attach EXACT trimesh StaticBody3D colliders to every MeshInstance3D in a GLB!
func add_trimesh_colliders(node:Node,layer:int=1):
	if node is MeshInstance3D and node.mesh!=null:
		var sb=StaticBody3D.new()
		sb.collision_layer=layer
		sb.collision_mask=0
		node.add_child(sb)
		var col=CollisionShape3D.new()
		col.shape=node.mesh.create_trimesh_shape()
		sb.add_child(col)
	for ch in node.get_children():
		add_trimesh_colliders(ch,layer)

func build_terrain():
	g.ground(Vector3(0,-0.45,0),Vector3(280,0.9,280),DIRT)
	g.ground(Vector3(-4,-0.04,4),Vector3(78,0.12,72),"857154")
	var terraces=[
		[Vector3(-46,2.4,6),Vector3(14,5.6,120),ROCK_DARK],
		[Vector3(-58,6.4,6),Vector3(14,13.6,136),ROCK_LIGHT],
		[Vector3(0,2.4,-40),Vector3(110,5.6,14),ROCK_DARK],
		[Vector3(0,6.4,-52),Vector3(126,13.6,14),ROCK_LIGHT],
		[Vector3(0,2.4,56),Vector3(110,5.6,14),ROCK_DARK],
		[Vector3(0,6.4,68),Vector3(126,13.6,14),ROCK_LIGHT],
		[Vector3(56,2.4,6),Vector3(14,5.6,128),ROCK_DARK],
		[Vector3(68,6.4,6),Vector3(14,13.6,144),ROCK_LIGHT],
	]
	for t in terraces:
		mbox(root,t[0],t[1],t[2],4,1,true)
	for x in range(-36,42,15):
		glb(root,"quarry_cliff_cluster",Vector3(x,2.6,-33.2),0.0,Vector3(1.15,1.25,1.0))
		glb(root,"quarry_cliff_cluster",Vector3(x,7.4,-44.5),PI,Vector3(1.25,1.7,1.1))
		glb(root,"quarry_cliff_cluster",Vector3(x,2.6,49.0),PI,Vector3(1.15,1.2,1.0))
	for z in range(-28,48,15):
		glb(root,"quarry_cliff_cluster",Vector3(-39.0,2.6,z),PI*0.5,Vector3(1.15,1.25,1.0))
		glb(root,"quarry_cliff_cluster",Vector3(-49.5,7.4,z),PI*0.5,Vector3(1.25,1.7,1.1))
		glb(root,"quarry_cliff_cluster",Vector3(49.0,2.6,z),-PI*0.5,Vector3(1.15,1.25,1.0))
	# Elevated shredder platform at y=4.5 with open 6.2×6.2 m drop pit directly under crusher
	mbox(root,Vector3(24.0,2.25,-16.0),Vector3(14.0,4.5,24.0),ROCK_DARK,4,1)
	mbox(root,Vector3(38.5,2.25,-16.0),Vector3(5.0,4.5,24.0),ROCK_DARK,4,1)
	mbox(root,Vector3(34.0,2.25,-24.5),Vector3(6.0,4.5,7.0),ROCK_DARK,4,1)
	mbox(root,Vector3(34.0,2.25,-7.5),Vector3(6.0,4.5,7.0),ROCK_DARK,4,1)
	mbox(root,Vector3(34.0,-3.6,-16.0),Vector3(10.0,0.4,10.0),COAL,4,1)
	# Seamless zero-lip haul ramp rising smoothly from y=0.0 (z=22.0) to y=4.5 (z=-4.0)
	var dz=26.0; var dy=4.5
	var slope_len=sqrt(dz*dz+dy*dy)
	var angle=atan2(dy,dz)
	var ramp=StaticBody3D.new()
	ramp.collision_layer=1; ramp.collision_mask=0
	root.add_child(ramp)
	var thick=0.50
	ramp.position=Vector3(22.0,dy*0.5-(thick*0.5)*cos(angle),9.0+(thick*0.5)*sin(angle))
	ramp.rotation.x=angle
	g.mesh(ramp,Vector3.ZERO,Vector3(10.6,thick,slope_len+1.2),"8b7556",4)
	g.shape(ramp,Vector3(10.6,thick,slope_len+1.2))
	for side in [-5.15,5.15]:
		g.mesh(ramp,Vector3(side,0.52,0),Vector3(0.36,0.65,slope_len),YELLOW,0)
	for i in 7:
		g.mesh(root,Vector3(-4.0+i*4.0,0.03,26.0),Vector3(1.8,0.04,0.45),YELLOW,0)

func build_buildings_and_props():
	# Central sculpted rocky mesa WITH EXACT TRIMESH COLLISION (player/truck CANNOT walk inside!)
	var mesa=glb(root,"quarry_mesa",Vector3(2.0,0.0,6.5),0.45,Vector3(0.85,0.85,0.85))
	if mesa: add_trimesh_colliders(mesa,1)
	# Lattice jib crane beside blast zone
	var crane=glb(root,"quarry_crane",Vector3(-19.5,0.0,-22.0),-0.55)
	if crane: mbox(root,Vector3(-19.5,5.0,-22.0),Vector3(4.5,10.0,4.5),COAL,0,MACHINE,false)
	# Dispatch office (enterable, furnished!)
	g.room(Vector3(-29,0,12),10,8,4,1,"9c7b56",4)
	g.slab(Vector3(-29,4,12),10,8,4,ROCK_DARK)
	g.furniture(Vector3(-26,0,12.8),0)
	g.furniture(Vector3(-22,0,16.2),2)
	g.label3(Vector3(-24,4.55,20.2),"КАРЬЕР-04",0.82,YELLOW)
	# Repair canopy shed + explosive fuel barrels
	for x in [-27,-17]:
		for z in [-8,2]:
			g.block(Vector3(x,2.2,z),Vector3(0.35,4.4,0.35),STEEL,0,true)
	g.slab(Vector3(-28,4.3,-9),12,12,0,RUST)
	for bx in [-25.2,-23.6,-22.0]:
		var barrel=g.block(Vector3(bx,0.95,-5.5),Vector3(0.85,1.9,0.85),g.RED,7,true)
		g.art.box(barrel,0,0.2,0,0.88,0.16,0.88,g.WHITE)
	for cx in [-20.5,-19.0]:
		g.block(Vector3(cx,0.65,-5.8),Vector3(1.3,1.3,1.3),"b68a52",1,true)
	# Twin grounded mining excavators
	glb(root,"quarry_excavator",Vector3(10.5,0.0,-19.5),0.58)
	mbox(root,Vector3(10.5,1.4,-19.5),Vector3(3.2,2.8,5.2),COAL,0,1,false)
	glb(root,"quarry_excavator",Vector3(-28.0,0.0,-22.5),-0.65)
	mbox(root,Vector3(-28.0,1.4,-22.5),Vector3(3.2,2.8,5.2),COAL,0,1,false)
	# Twin gravel storage silos
	glb(root,"quarry_silo",Vector3(34.0,4.5,-28.0))
	mbox(root,Vector3(34.0,9.5,-28.0),Vector3(5.2,10.0,5.2),COAL,0,1,false)
	glb(root,"quarry_silo",Vector3(41.5,4.5,-28.0))
	mbox(root,Vector3(41.5,9.5,-28.0),Vector3(5.2,10.0,5.2),COAL,0,1,false)
	# Crushed gravel mounds
	var mound=MeshInstance3D.new()
	var mm=CylinderMesh.new()
	mm.top_radius=0.8; mm.bottom_radius=5.8; mm.height=4.8; mm.radial_segments=14
	mound.mesh=mm
	mound.material_override=g.surface("concrete_wall_004",2.8,"8e7d65",1.0,0.95,1.1)
	mound.position=Vector3(50.5,2.2,-16.0)
	root.add_child(mound)
	add_trimesh_colliders(mound,1)
	var mound2=mound.duplicate()
	mound2.position=Vector3(-12.0,1.6,34.0)
	mound2.scale=Vector3(0.9,0.7,0.9)
	root.add_child(mound2)
	add_trimesh_colliders(mound2,1)
	for jx in [-6.0,0.0,6.0]:
		g.block(Vector3(jx,0.55,30.0),Vector3(2.4,1.1,0.65),ROCK_LIGHT,4,true)
	for p in [Vector3(-12,0,-14),Vector3(10,0,-11),Vector3(15,0,28),Vector3(-15,0,26)]:
		var pole=g.block(p+Vector3.UP*4.0,Vector3(0.24,8.0,0.24),COAL,0,true)
		g.art.box(pole,0,3.8,0.5,1.4,0.35,0.45,COAL)
		g.art.box(pole,0,3.65,0.72,1.2,0.22,0.12,"ffebb3",5)
		g.light(p+Vector3(0,7.5,1.2),"ffe6b8",16,1.3)
	for rx in [-18.0,-15.6]:
		var reel=g.block(Vector3(rx,0.85,20.0),Vector3(1.4,1.7,1.4),"8a623c",1,true)
		reel.get_child(0).hide()
		g.mesh(reel,Vector3(0,0,0),Vector3(1.5,1.0,1.5),"8a623c",1,1).rotation.z=PI*0.5
		g.mesh(reel,Vector3(0,0,0),Vector3(0.9,1.08,0.9),COAL,0,1).rotation.z=PI*0.5
	for cz in [18.0,10.0,2.0]:
		g.block(Vector3(15.2,0.42,cz),Vector3(0.45,0.84,0.45),"ff6a22",0,true)
	for x in range(18,30,3):
		mbox(root,Vector3(x,5.0,-27.4),Vector3(0.14,1.0,0.14),YELLOW,0,MACHINE)
	mbox(root,Vector3(24.0,5.4,-27.4),Vector3(13.0,0.12,0.12),YELLOW,0,MACHINE)

func build_blast_face():
	var tones=["8a7b63","7a705f","94846a","6f675b"]
	var rng=RandomNumberGenerator.new()
	rng.seed=4499
	for row in 4:
		for col in 6:
			var px=-5.75+col*1.5
			var py=0.75+row*1.5
			var pz=-20.0+rng.randf_range(-0.22,0.22)
			var b=g.block(Vector3(px,py,pz),Vector3(1.52,1.52,2.2),tones[rng.randi()%tones.size()],4,true)
			b.set_meta("panel",true)
			b.set_meta("blast_ore",true)
			blast_blocks.append(b)
	for col in 7:
		var back=g.block(Vector3(-6.5+col*1.5,3.2,-23.5),Vector3(1.6,6.4,3.0),ROCK_DARK,4,true)
		back.set_meta("panel",true)
	for side in [-1,1]:
		g.mesh(root,Vector3(blast_center.x+side*3.2,blast_center.y,-18.45),Vector3(0.18,4.6,0.12),YELLOW,5)
	for dy in [-2.2,2.2]:
		g.mesh(root,Vector3(blast_center.x,blast_center.y+dy,-18.45),Vector3(6.5,0.18,0.12),YELLOW,5)
	c4_marker=Label3D.new()
	root.add_child(c4_marker)
	c4_marker.position=Vector3(blast_center.x,blast_center.y+4.2,-18.2)
	c4_marker.text="▼ ЗОНА C4"
	c4_marker.font_size=64; c4_marker.pixel_size=0.015
	c4_marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	c4_marker.modulate=Color(YELLOW); c4_marker.outline_size=6
	c4_lamp=g.light(Vector3(blast_center.x,1.5,-17.5),"ffaa22",12,2.2)

func build_shredder():
	var sp=shredder_pos
	glb(root,"quarry_shredder",sp)
	for sx in [-3.4,3.4]:
		for sz in [-3.4,3.4]:
			mbox(root,sp+Vector3(sx,3.0,sz),Vector3(0.55,6.0,0.55),COAL,0,MACHINE,false)
	var hopper_walls=[
		[Vector3(0,1.45,-3.15),Vector3(6.6,2.85,0.35),0.28],
		[Vector3(0,1.45,3.15),Vector3(6.6,2.85,0.35),-0.28],
		[Vector3(3.15,1.55,0),Vector3(0.35,3.0,6.5),0.0],
	]
	for hw in hopper_walls:
		var wb=StaticBody3D.new()
		wb.collision_layer=MACHINE; wb.collision_mask=0
		root.add_child(wb)
		wb.position=sp+hw[0]
		if absf(hw[2])>.01: wb.rotation.x=hw[2]
		g.shape(wb,hw[1])
	mbox(root,sp+Vector3(-3.35,0.45,0),Vector3(0.54,0.9,7.2),YELLOW,0,MACHINE,false)
	shredder_rotors.clear()
	for side in [-1,1]:
		var rotor=Node3D.new()
		root.add_child(rotor)
		rotor.position=sp+Vector3(0,-0.35,side*1.25)
		g.mesh(rotor,Vector3.ZERO,Vector3(1.5,5.6,1.5),STEEL,0,1).rotation.z=PI*0.5
		for ti in 8:
			var ang=float(ti)*TAU/8.0
			for tx in [-2.0,-1.0,0.0,1.0,2.0]:
				var tooth=g.mesh(rotor,Vector3(tx,cos(ang)*0.82,sin(ang)*0.82),Vector3(0.45,0.38,0.38),YELLOW,0)
				tooth.rotation.x=ang
		shredder_rotors.append(rotor)
	var sign_p=g.label3(sp+Vector3(-3.55,5.9,0),"ШРЕДЕР",0.72,YELLOW)
	sign_p.rotation.y=-PI*0.5
	var booth=mbox(root,switch_pos+Vector3(0,0.95,0),Vector3(1.4,1.9,1.1),STEEL,0,MACHINE)
	g.art.box(booth,0,0.2,0.57,1.0,0.65,0.08,COAL)
	for di in 3:
		g.art.box(booth,-0.28+di*0.28,0.3,0.62,0.18,0.14,0.04,["ff4433","ffc446","40f088"][di],5)
	g.art.box(booth,0.0,-0.08,0.64,0.12,0.34,0.14,YELLOW)
	var lamp_mesh=MeshInstance3D.new()
	var lm=SphereMesh.new()
	lm.radius=0.26; lm.height=0.52
	lamp_mesh.mesh=lm
	shredder_lamp_mat=StandardMaterial3D.new()
	shredder_lamp_mat.albedo_color=Color("ff3b28")
	shredder_lamp_mat.emission_enabled=true
	shredder_lamp_mat.emission=Color("ff3b28")
	shredder_lamp_mat.emission_energy_multiplier=3.0
	lamp_mesh.material_override=shredder_lamp_mat
	lamp_mesh.position=switch_pos+Vector3(0,2.25,0)
	root.add_child(lamp_mesh)
	shredder_marker=Label3D.new()
	root.add_child(shredder_marker)
	shredder_marker.position=switch_pos+Vector3(0,3.15,0)
	shredder_marker.text="ПУСК ШРЕДЕРА"
	shredder_marker.font_size=56; shredder_marker.pixel_size=0.013
	shredder_marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	shredder_marker.modulate=Color("ff5533"); shredder_marker.outline_size=5

func build_truck():
	# Real Godot VehicleBody3D physics! Naturally pitches on ramps, compresses suspension,
	# and tips realistically off concrete ledges under gravity & inertia!
	truck=VehicleBody3D.new()
	truck.name="DumpTruck"
	truck.collision_layer=64
	truck.collision_mask=1
	truck.mass=7200.0
	truck.center_of_mass_mode=RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	truck.center_of_mass=Vector3(0,0.68,0.10)
	truck.linear_damp=0.18
	truck.angular_damp=0.45
	truck.continuous_cd=true
	root.add_child(truck)
	truck.position=Vector3(-12.5,0.22,16.0)
	truck.rotation=Vector3.ZERO
	# Two clean chassis colliders: front cab (strictly in front of bed) + low frame rails (strictly UNDER bed floor y=1.32!)
	g.shape(truck,Vector3(2.65,2.05,2.05),Vector3(0,1.42,-2.25))
	g.shape(truck,Vector3(2.35,0.46,4.00),Vector3(0,0.88,1.02))
	glb(truck,"quarry_truck_cab",Vector3.ZERO)
	# 6 real VehicleWheel3D nodes (front axle steers, all 6 powered 6x6 mining drivetrain!)
	truck_wheels.clear()
	for sx in [-1.32,1.32]:
		for wz in [-2.12,1.08,2.52]:
			var wnode=VehicleWheel3D.new()
			wnode.position=Vector3(sx,0.72,wz)
			wnode.wheel_radius=0.66
			wnode.wheel_rest_length=0.22
			wnode.wheel_friction_slip=3.4
			wnode.suspension_travel=0.32
			wnode.suspension_stiffness=42.0
			wnode.suspension_max_force=65000.0
			wnode.damping_compression=4.2
			wnode.damping_relaxation=5.0
			wnode.wheel_roll_influence=0.24
			wnode.use_as_steering=(wz<0.0)
			wnode.use_as_traction=true
			truck.add_child(wnode)
			glb(wnode,"quarry_truck_wheel",Vector3.ZERO,0.0 if sx>0 else PI)
			truck_wheels.append(wnode)
	# Solid cab collider mirror on layer 16 so player walks solidly against the truck!
	truck_cab_col=StaticBody3D.new()
	truck_cab_col.collision_layer=MACHINE
	truck_cab_col.collision_mask=0
	root.add_child(truck_cab_col)
	g.shape(truck_cab_col,Vector3(2.7,2.0,2.0),Vector3(0,1.25,-2.25))
	# Hinged dump bed on layer 16 with CLEAN flush floor collider at y=-0.02
	truck_bed=AnimatableBody3D.new()
	truck_bed.sync_to_physics=false
	truck_bed.collision_layer=MACHINE
	truck_bed.collision_mask=0
	root.add_child(truck_bed)
	glb(truck_bed,"quarry_truck_bed",Vector3.ZERO)
	var bed_cols=[
		[Vector3(0,-0.02,-2.08),Vector3(2.96,0.18,4.10)], # floor flush with steel deck!
		[Vector3(-1.42,0.72,-2.05),Vector3(0.18,1.32,4.10)],
		[Vector3(1.42,0.72,-2.05),Vector3(0.18,1.32,4.10)],
		[Vector3(0,0.78,-4.08),Vector3(2.96,1.56,0.18)],
	]
	for bc in bed_cols:
		g.shape(truck_bed,bc[1],bc[0])
	# Solid rear tailgate collider (blocks ore while driving; opens automatically when bed lifts!)
	truck_tailgate_col=CollisionShape3D.new()
	var tg_box=BoxShape3D.new()
	tg_box.size=Vector3(2.86,1.24,0.24)
	truck_tailgate_col.shape=tg_box
	truck_tailgate_col.position=Vector3(0,0.70,0.0)
	truck_bed.add_child(truck_tailgate_col)
	truck_tailgate=Node3D.new()
	truck_tailgate.position=Vector3(0,1.28,0.0)
	truck_bed.add_child(truck_tailgate)
	g.mesh(truck_tailgate,Vector3(0,-0.58,0.0),Vector3(2.78,1.08,0.16),RUST,0)
	sync_bed_transform()

func sync_bed_transform():
	if not truck: return
	if truck_cab_col:
		truck_cab_col.global_transform=truck.global_transform
	if truck_bed:
		var pivot_w=truck.to_global(Vector3(0,bed_floor_y,3.10))
		# +bed_angle lifts the front (-Z) of the dump bed UP toward the sky!
		var tilt=Basis(Vector3.RIGHT,bed_angle)
		truck_bed.global_basis=truck.global_basis*tilt
		truck_bed.global_position=pivot_w
	if truck_tailgate:
		# Gravity swings hinged tailgate backward/open as bed lifts upward
		truck_tailgate.rotation.x=-bed_angle*1.15
	if truck_tailgate_col:
		truck_tailgate_col.disabled=bed_angle>deg_to_rad(10.0)

func build_rim_scenery():
	var rng=RandomNumberGenerator.new()
	rng.seed=4404
	for i in 42:
		var ang=float(i)*TAU/42.0
		var r=rng.randf_range(64.0,88.0)
		var px=cos(ang)*r; var pz=sin(ang)*r+6.0
		var h=rng.randf_range(8.0,15.0)
		var b=g.block(Vector3(px,13.2+h*.5,pz),Vector3(0.45,h,0.45),"5f4030",8)
		g.art.pine(b,h,rng.randi())
	# Solid decorative ore boulders near blast floor
	for i in 12:
		var bp=Vector3(rng.randf_range(-32,-12),0.65,rng.randf_range(-30,-25))
		var bnode=glb(root,"quarry_ore",bp,rng.randf()*TAU,Vector3.ONE*rng.randf_range(1.6,2.8))
		if bnode: add_trimesh_colliders(bnode,1)

func spawn_blasted_ore():
	g.boom(blast_center,6.8)
	var rng=RandomNumberGenerator.new()
	rng.seed=8841
	for i in 10:
		var sc=rng.randf_range(0.95,1.22)
		var chunk=RigidBody3D.new()
		chunk.name="OreChunk%d"%i
		chunk.mass=48.0
		chunk.collision_layer=4
		chunk.collision_mask=1|4|MACHINE
		chunk.linear_damp=0.25
		chunk.angular_damp=0.45
		chunk.set_meta("no_bend",true)
		chunk.set_meta("indestructible_cargo",true)
		root.add_child(chunk)
		chunk.position=blast_center+Vector3(rng.randf_range(-4.0,4.0),rng.randf_range(0.9,3.0),rng.randf_range(2.6,6.8))
		glb(chunk,"quarry_ore",Vector3.ZERO,rng.randf()*TAU,Vector3.ONE*sc)
		g.shape(chunk,Vector3.ONE*(0.72*sc))
		chunk.linear_velocity=Vector3(rng.randf_range(-2.6,2.6),rng.randf_range(1.8,4.2),rng.randf_range(2.2,5.6))
		chunk.angular_velocity=Vector3(rng.randf_range(-2,2),rng.randf_range(-2,2),rng.randf_range(-2,2))
		chunk.set_meta("ore_chunk",true)
		chunk.set_meta(&"debris_profile",preload("res://debris_material.gd").STONE)
		ore_chunks.append(chunk)
		g.scraps.append(chunk)

func driving_active()->bool:
	return driving

func pause_bodies()->Array:
	var out=[]
	if is_instance_valid(truck): out.append(truck)
	for c in ore_chunks:
		if is_instance_valid(c): out.append(c)
	for gr in gravel_chips:
		if is_instance_valid(gr): out.append(gr)
	return out

func action()->String:
	if complete or failed: return ""
	if driving: return "Выйти"
	var p=g.player.global_position
	if carried!=null: return "Положить"
	if not c4_placed and not blasted and p.distance_to(Vector3(blast_center.x,blast_center.y,-18.0))<5.8:
		return "Ставить C4"
	if p.distance_to(switch_pos)<4.2:
		return "Выключить" if shredder_on else "Включить"
	if blasted:
		var ore=nearest_ore(p,3.6)
		if ore!=null: return "Взять"
	if truck and p.distance_to(truck.global_position)<5.0:
		return "Сесть"
	return ""

func secondary_action()->String:
	if driving: return "Опустить" if bed_target>0.1 else "Выгрузить"
	return ""

func secondary_interact():
	if not driving: return
	bed_target=0.0 if bed_target>0.1 else deg_to_rad(52.0)
	g.sound(8,truck.global_position)
	update_hint()

func nearest_ore(p:Vector3,max_d:float)->RigidBody3D:
	var best:RigidBody3D=null
	var best_d=max_d
	for c in ore_chunks:
		if not is_instance_valid(c) or c==carried: continue
		var d=p.distance_to(c.global_position)
		if d<best_d:
			best_d=d; best=c
	return best

func interact():
	if complete or failed: return
	var p=g.player.global_position
	if driving:
		driving=false
		if truck:
			truck.engine_force=0.0
			truck.brake=2200.0
			truck.steering=0.0
		var exit_p=truck.to_global(Vector3(-2.8,0.4,-1.2))
		if g.ray(truck.global_position+Vector3.UP,exit_p+Vector3.UP,[truck.get_rid(),truck_bed.get_rid(),truck_cab_col.get_rid()]):
			exit_p=truck.to_global(Vector3(2.8,0.4,-1.2))
		g.player.global_position=exit_p
		g.player.collision_layer=8
		if g.hand: g.hand.show()
		truck_speed=0.0; g.pitch=0.0; g.camera.rotation=Vector3.ZERO
		update_hint()
		return
	if carried!=null:
		# Drop straight down cleanly into the dump bed (never fling over the cab visor!)
		carried.linear_velocity=Vector3(0,-2.0,0)
		carried.angular_velocity*=0.2
		carried=null
		update_hint()
		return
	if not c4_placed and not blasted and p.distance_to(Vector3(blast_center.x,blast_center.y,-18.0))<5.8:
		c4_placed=true; c4_timer=3.0
		c4_node=Node3D.new()
		root.add_child(c4_node)
		c4_node.position=Vector3(blast_center.x,blast_center.y,-18.18)
		g.mesh(c4_node,Vector3.ZERO,Vector3(0.75,0.42,0.24),"495c3c",0)
		g.mesh(c4_node,Vector3(0.18,0.06,0.14),Vector3(0.18,0.18,0.06),"ff2a1f",5)
		g.mesh(c4_node,Vector3(-0.22,0.34,0.0),Vector3(0.04,0.35,0.04),COAL,0)
		g.sound(0,c4_node.position)
		if c4_marker: c4_marker.text="C4: 3.0"
		update_hint()
		return
	if p.distance_to(switch_pos)<4.2:
		shredder_on=not shredder_on
		var col=Color("40f088") if shredder_on else Color("ff3b28")
		if shredder_lamp_mat:
			shredder_lamp_mat.albedo_color=col; shredder_lamp_mat.emission=col
		if shredder_marker:
			shredder_marker.text="ШРЕДЕР ВКЛ" if shredder_on else "ПУСК ШРЕДЕРА"
			shredder_marker.modulate=col
		g.sound(8,switch_pos)
		update_hint()
		return
	if blasted:
		var ore=nearest_ore(p,3.6)
		if ore!=null:
			carried=ore; carried.sleeping=false
			g.sound(0,ore.global_position)
			update_hint()
			return
	if truck and p.distance_to(truck.global_position)<5.0:
		driving=true; g.flying=false
		g.cam_yaw=0.0; g.cam_pitch=0.34; g.cam_dist=12.0
		g.player.collision_layer=0; g.player.velocity=Vector3.ZERO
		if g.hand: g.hand.hide()
		update_hint()

func drive(dt:float,x:float,z:float):
	if not truck: return
	var braking=g.hud and g.hud.roles.values().has("jump")
	# Cab faces -Z; in Godot VehicleBody3D positive engine_force pushes +Z, so negate z!
	var fwd_spd=(-truck.global_basis.z).dot(truck.linear_velocity)
	truck_speed=fwd_spd
	if braking:
		truck.engine_force=0.0
		truck.brake=3200.0
	else:
		# Plenty of torque for 6x6 hill climbing up the quarry ramp while capping top speed cleanly!
		var force=-z*56000.0 if (z*fwd_spd<14.0) else 0.0
		truck.engine_force=force
		truck.brake=600.0 if absf(z)<0.05 else 0.0
	truck.steering=move_toward(truck.steering,clampf(-x*0.46,-0.48,0.48),dt*2.8)
	# Safety floor recovery if truck ever falls into void
	if truck.global_position.y<-12.0:
		truck.global_position=Vector3(-12.5,0.6,16.0)
		truck.linear_velocity=Vector3.ZERO
		truck.angular_velocity=Vector3.ZERO
		truck.rotation=Vector3.ZERO
	sync_bed_transform()
	if bed_angle<0.22:
		var bed_inv=truck_bed.global_transform.affine_inverse()
		for c in ore_chunks:
			if not is_instance_valid(c): continue
			var lp=bed_inv*c.global_position
			if absf(lp.x)<1.4 and lp.z>-4.05 and lp.z<-0.05 and lp.y>-0.1 and lp.y<1.6:
				c.linear_velocity=c.linear_velocity.lerp(truck.linear_velocity,minf(1.0,dt*4.5))
	g.player.global_position=truck.to_global(Vector3(0,2.2,-2.0))
	g.player.rotation.y=truck.rotation.y
	var focus=truck.global_position+Vector3.UP*2.4
	var yaw_only=truck.rotation.y
	var orbit=Basis(Vector3.UP,yaw_only+g.cam_yaw)*Basis(Vector3.RIGHT,-g.cam_pitch)
	var desired=focus+orbit.z*g.cam_dist
	var hit=g.ray(focus,desired,[truck.get_rid(),truck_bed.get_rid(),truck_cab_col.get_rid()])
	g.camera.global_position=focus.lerp(hit.position,0.85) if hit else desired
	g.camera.look_at(focus,Vector3.UP)

func loaded_count()->int:
	if not truck_bed: return 0
	var inv=truck_bed.global_transform.affine_inverse()
	var n=0
	for c in ore_chunks:
		if not is_instance_valid(c): continue
		var lp=inv*c.global_position
		if absf(lp.x)<1.5 and lp.z>-4.2 and lp.z<0.2 and lp.y>-0.1 and lp.y<2.0:
			n+=1
	return n

func step(dt:float):
	clock+=dt
	if truck:
		if not driving:
			truck.engine_force=0.0
			truck.brake=1400.0
		if truck.global_position.y<-12.0:
			truck.global_position=Vector3(-12.5,0.6,16.0)
			truck.linear_velocity=Vector3.ZERO
			truck.angular_velocity=Vector3.ZERO
			truck.rotation=Vector3.ZERO
		sync_bed_transform()
	if absf(bed_angle-bed_target)>0.002:
		bed_angle=move_toward(bed_angle,bed_target,dt*0.95)
		sync_bed_transform()
		if bed_angle>0.42:
			for c in ore_chunks:
				if is_instance_valid(c):
					var lp=truck_bed.global_transform.affine_inverse()*c.global_position
					if absf(lp.x)<1.5 and lp.z>-4.2 and lp.z<0.3 and lp.y>-0.1 and lp.y<2.0:
						c.sleeping=false
						c.linear_velocity+=truck_bed.global_basis.z*dt*5.5
	if c4_placed and not blasted:
		c4_timer-=dt
		if c4_marker: c4_marker.text="C4: %.1f"%maxf(0.0,c4_timer)
		if c4_timer<=0.0:
			blasted=true
			if is_instance_valid(c4_node): c4_node.queue_free()
			if c4_marker: c4_marker.visible=false
			if c4_lamp: c4_lamp.queue_free()
			spawn_blasted_ore()
			update_hint()
	if carried!=null:
		if not is_instance_valid(carried):
			carried=null
		else:
			var hold_p=g.camera.global_position-g.camera.global_basis.z*2.5+Vector3.DOWN*0.25
			carried.linear_velocity=(hold_p-carried.global_position)*12.0
			carried.angular_velocity*=0.82
			carried.sleeping=false
	if shredder_on:
		for i in shredder_rotors.size():
			shredder_rotors[i].rotate_x((1.0 if i==0 else -1.0)*dt*7.5)
		if not failed and not driving:
			var pp=g.player.global_position-shredder_pos
			if absf(pp.x)<3.1 and absf(pp.z)<3.1 and pp.y>-2.8 and pp.y<1.4:
				failed=true
				title="ВАС ПЕРЕМОЛОЛО В ШРЕДЕРЕ!"
				hint=""
				goal=null
				g.sound(3,g.player.global_position)
				for k in 14:
					g.puff(g.player.global_position,"cc2418",0.45,Vector3(randf_range(-2.2,2.2),randf_range(0.5,2.8),randf_range(-2.2,2.2)),0.75)
				return
		for i in range(ore_chunks.size()-1,-1,-1):
			var c:RigidBody3D=ore_chunks[i]
			if not is_instance_valid(c):
				ore_chunks.remove_at(i); continue
			var d=c.global_position-shredder_pos
			if absf(d.x)<3.6 and absf(d.z)<3.6 and d.y>-2.5 and d.y<2.6:
				var cp=c.global_position
				g.sound(3,cp)
				for k in 8:
					g.puff(cp,"a5947a",0.45,Vector3(randf_range(-1.8,1.8),randf_range(0.5,2.4),randf_range(-1.8,1.8)),0.7)
				for k in 4:
					var chip=RigidBody3D.new()
					chip.mass=6.0; chip.collision_layer=4; chip.collision_mask=1
					chip.set_meta("no_bend",true)
					root.add_child(chip)
					chip.position=Vector3(shredder_pos.x+randf_range(-1.3,1.3),shredder_pos.y-1.2,shredder_pos.z+randf_range(-1.0,1.0))
					glb(chip,"quarry_ore",Vector3.ZERO,randf()*TAU,Vector3.ONE*0.36)
					g.shape(chip,Vector3.ONE*0.28)
					chip.linear_velocity=Vector3(randf_range(-0.9,0.9),-3.2,randf_range(-0.9,0.9))
					gravel_chips.append(chip)
				ore_chunks.remove_at(i); g.scraps.erase(c); c.queue_free()
				crushed+=1
				if crushed>=REQUIRED_ORE:
					complete=true; goal=null
				update_hint()
	if int(clock*4.0)!=int((clock-dt)*4.0):
		update_hint()

func update_hint():
	if failed: return
	if complete:
		title="КАРЬЕР — ГОТОВО!"
		hint="Измельчено породы: %d / %d. Можно разрушать дальше или выйти."%[crushed,REQUIRED_ORE]
		progress=1.0; goal=null; return
	if not c4_placed and not blasted:
		title="ШАГ 1 / 4  •  ПОДРЫВ"
		hint="Подойдите к отмеченной стене и нажмите «Ставить C4»"
		progress=0.05; goal=Vector3(blast_center.x,blast_center.y,-18.0); return
	if c4_placed and not blasted:
		title="ОТОЙДИТЕ!"
		hint="Детонация C4 через %.1f с"%maxf(0.0,c4_timer)
		progress=0.12; goal=Vector3(blast_center.x,blast_center.y,-18.0); return
	var loaded=loaded_count()
	progress=clampf(0.18+(float(loaded)*0.05+float(crushed)*0.135),0.18,0.99)
	if not shredder_on and (loaded>=REQUIRED_ORE or crushed>0 or (truck and truck.global_position.distance_to(shredder_pos)<22.0)):
		title="ШАГ 3 / 4  •  ШРЕДЕР"
		hint="Включите шредер на пульте! Измельчено: %d / %d"%[crushed,REQUIRED_ORE]
		goal=switch_pos; return
	if driving:
		if truck.global_position.distance_to(shredder_pos)<12.0:
			title="ШАГ 4 / 4  •  ВЫГРУЗКА"
			if not shredder_on:
				hint="Сначала выйдите [E] и включите шредер!"
				goal=switch_pos
			else:
				hint="Нажмите «Выгрузить» ([G])! В кузове: %d  •  Готово: %d/%d"%[loaded,crushed,REQUIRED_ORE]
				goal=shredder_pos
		else:
			title="ШАГ 3 / 4  •  ДОСТАВКА"
			hint="Поезжайте по пандусу к шредеру! В кузове: %d  •  Готово: %d/%d"%[loaded,crushed,REQUIRED_ORE]
			goal=shredder_pos
		return
	if carried!=null:
		title="ШАГ 2 / 4  •  ПОГРУЗКА"
		hint="Донесите обломок в кузов самосвала (в кузове: %d / %d)"%[loaded,REQUIRED_ORE]
		goal=truck.to_global(Vector3(0,1.6,1.0)) if truck else null; return
	if loaded+crushed<REQUIRED_ORE:
		title="ШАГ 2 / 4  •  ПОГРУЗКА"
		hint="Перенесите породу в самосвал: %d / %d  (готово: %d)"%[loaded+crushed,REQUIRED_ORE,crushed]
		var ore=nearest_ore(g.player.global_position,80.0)
		goal=ore.global_position if ore else (truck.global_position if truck else null)
	else:
		title="ШАГ 3 / 4  •  В САМОСВАЛ"
		hint="Садитесь в самосвал и везите породу к шредеру! (%d / %d)"%[crushed,REQUIRED_ORE]
		goal=truck.global_position if truck else shredder_pos
