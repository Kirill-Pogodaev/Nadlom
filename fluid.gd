extends RefCounted
# Game-facing adapter for the same CPU PBF solver used by fluid_lab.tscn.
# Ship debris also samples the actual sea height used by ship.gd. Particle
# contacts and all large hull fragments retain their separate physical paths.
const Materials=preload("res://debris_material.gd")
const HEAD=33
const ROW=46
var deck=preload("res://deck_rest.gd").new()
const BOX=27
var ids=PackedInt64Array()
var slots={}
var runtime=PackedFloat32Array()
var blank=PackedFloat32Array()
var tick=0
var step_us=0
var deck_us=0
var apply_us=0
var pack_us=0
var buoy_us=0
var solves=0
var full_reference=false
var g
var solver
var rng=RandomNumberGenerator.new()

func _init(game):
	g=game
	rng.seed=Time.get_ticks_usec()
	solver=preload("res://fluid_solver.gd").new()
	solver.name="Local water simulation"
	solver.spacing=.13
	solver.iterations=[2,3,4][g.fluid_quality]
	solver.simulation_hz=g.fluid_hz
	solver.max_particles=g.fluid_particle_limit
	solver.tank_min=Vector3(-65,-25,-65)
	solver.tank_max=Vector3(65,30,65)
	solver.world_collisions=true
	solver.drain_y=-.25
	g.world.add_child(solver)
	solver.managed=true
	solver.wake_deck=wake_deck
	solver.query_debris=query_debris
	g.fracture.flow=self
	runtime.resize(HEAD)
	runtime.fill(0.)
	runtime[1]=1./60.
	runtime[3]=ProjectSettings.get_setting("physics/3d/default_gravity",9.8)
	blank.resize(ROW)
	blank.fill(0.)

func splash(at:Vector3,intensity:float):
	if g.sim_paused or intensity<=0.: return
	for i in clampi(roundi(intensity*9.),3,24):
		var a=rng.randf_range(0.,TAU)
		var side=Vector3(cos(a),0.,sin(a))
		var motion=side*rng.randf_range(.8,2.7)*intensity+Vector3.UP*rng.randf_range(1.7,5.2)*sqrt(intensity)
		solver.add_particle(at+Vector3.UP*.15+side*.08,motion)

func burst(at:Vector3,reach:float,strength:float):
	for p in solver.particles:
		var offset=p.position-at
		var distance=offset.length()
		if distance<reach and distance>.001:
			p.velocity+=offset/distance*(1.-distance/reach)*strength

func register_floater(body:RigidBody3D,size:Vector3):
	var id=body.get_instance_id()
	if slots.has(id):return
	var profile=Materials.profile(int(body.get_meta(&"bend_kind",0)),body)
	var at=runtime.size()
	slots[id]=ids.size()
	ids.append(id)
	solver.register_floater(body,size)
	runtime.append_array(blank)
	var volume=size.x*size.y*size.z
	if volume<=.14 and size[size.max_axis_index()]<=.68 and body.physics_interpolation_mode!=Node.PHYSICS_INTERPOLATION_MODE_ON:
		body.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_ON
		body.reset_physics_interpolation()
	write_vector(at,size*.5)
	runtime[at+3]=body.mass
	runtime[at+4]=Materials.DRAG[profile]
	runtime[at+5]=volume
	runtime[at+6]=size[size.max_axis_index()]
	runtime[at+7]=1000.*volume/body.mass
	runtime[at+9]=.12
	runtime[at+28]=body.linear_damp
	runtime[at+29]=body.angular_damp
	runtime[at+30]=body.physics_material_override.friction if body.physics_material_override else .82
	body.tree_exiting.connect(unregister.bind(id),CONNECT_ONE_SHOT)

func unregister(id:int):
	deck.forget(id)
	if not slots.has(id):return
	var j:int=slots[id]
	var last=ids.size()-1
	# Swap removal, not a renumbering pass over every remaining body. The
	# worker has a separate launch-id snapshot and cannot address a new body.
	if j!=last:
		var moved=ids[last]
		ids[j]=moved
		slots[moved]=j
		solver.floaters[j]=solver.floaters[last]
		for k in ROW:runtime[HEAD+j*ROW+k]=runtime[HEAD+last*ROW+k]
	slots.erase(id)
	ids.resize(last)
	solver.floaters.pop_back()
	runtime.resize(HEAD+last*ROW)

func write_vector(at:int,v:Vector3):
	runtime[at]=v.x
	runtime[at+1]=v.y
	runtime[at+2]=v.z

func pose(origin:Vector3,b:Basis):
	runtime[0]=ids.size()
	write_vector(4,origin)
	write_vector(8,b.x)
	write_vector(11,b.y)
	write_vector(14,b.z)
	runtime[22]=1. if full_reference else 0.

func pack_debris(moving:PackedFloat32Array,hull:Node3D)->PackedFloat32Array:
	if ids.is_empty():return moving
	var start=Time.get_ticks_usec()
	pose(hull.global_position,hull.global_basis.orthonormalized())
	runtime[20]=float((int(runtime[20])+1)%12000000)
	runtime[21]=moving.size()/BOX
	# One allocation per batch. Final float contains the number of used rows
	# in floats, excluding the trailer itself. Doors retain their old offsets.
	moving.resize(moving.size()+BOX*ids.size()+1)
	moving=ClassDB.class_call_static(&"SeverWater",&"debris_pack",runtime,ids,moving)
	moving.resize(int(moving[-1]))
	pack_us+=Time.get_ticks_usec()-start
	return moving

func apply_debris(packet:PackedFloat32Array,orientation:Basis,launch:PackedInt64Array):
	if ids.is_empty() or launch.is_empty():return
	var start=Time.get_ticks_usec()
	pose(Vector3.ZERO,orientation)
	runtime[30]=launch.size()
	runtime=ClassDB.class_call_static(&"SeverWater",&"debris_apply",runtime,ids,packet,launch)
	apply_us+=Time.get_ticks_usec()-start
	buoy_us+=maxi(0,int(packet[9]))
	solves+=1

func query_debris(low:Vector3,high:Vector3,h:float)->PackedFloat32Array:
	runtime[0]=ids.size()
	var candidates=PackedFloat32Array([0.,low.x,low.y,low.z,high.x,high.y,high.z,h])
	candidates.resize(8+ids.size())
	return ClassDB.class_call_static(&"SeverWater",&"debris_query",runtime,ids,candidates)

func wake_deck(r:RigidBody3D):
	deck.wake(self,r)

func step(dt:float):
	step_us=0
	if ids.is_empty() or not g.ship or dt<=0.:return
	var start=Time.get_ticks_usec()
	var ship=g.ship
	tick=(tick+1)%12000000
	pose(ship.hull.global_position,ship.hull.global_basis.orthonormalized())
	runtime[1]=dt
	runtime[2]=tick
	runtime[7]=ship.hold.count
	runtime[17]=ship.wave_time
	runtime[18]=ship.wave_amp
	runtime[19]=ship.storm_mix
	runtime[29]=1./g.fluid_hz
	runtime[31]=ship.lin_vel.y
	if deck.enabled:
		runtime=ClassDB.class_call_static(&"SeverWater",&"debris_step_supported",runtime,ids,ship.hull.get_instance_id(),deck.STRIDE)
	else:
		runtime=ClassDB.class_call_static(&"SeverWater",&"debris_step",runtime,ids)
	var before_deck=Time.get_ticks_usec()
	deck.update(self,ship,dt)
	var end=Time.get_ticks_usec()
	deck_us+=end-before_deck
	step_us=end-start

func snapshot()->Array:
	if ids.is_empty():return [0,0,0,0,0,0,0]
	return [ids.size(),int(runtime[23]),int(runtime[24]),int(runtime[25]),int(runtime[26]),int(runtime[27]),int(runtime[28])]

# A controlled A/B reference for development builds.
func set_reference():
	if OS.is_debug_build():full_reference=true
