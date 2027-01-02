extends RefCounted
# Positions and velocities are local to the ship. Mass and impulses are SI.
const HEADER=64
const BOX=27
var state=PackedFloat32Array()
var paused_index
var sea_span=Vector2(-22.,22.)
var walls=PackedFloat32Array()
var capacity:int
var spacing:float
var parcel:float
var entered=0.
var mesh:MultiMesh
var renderer:MultiMeshInstance3D
var surface_mesh:ArrayMesh
var surface_node:MeshInstance3D
# Latest completed geometry, separate from the worker's next in-flight step.
# The viewport may skip upload, but never changes particle state or timing.
var deferred_upload=false
var pending_surface:Array=[]
var surface_bounds:=AABB()
var regions:=PackedVector3Array()
enum Surface { EMPTY, DRAW, OUTSIDE, BLOCKED }
const SURFACE_TEXT=["пусто","в кадре","за кадром","за стеной"]
var render_state:="пусто"
var surface_uploads:=0
var dirty=true
# The main thread can prepare static walls while the worker is running.
# Only the next _pack_colliders consumes them, keeping the old job intact.
var walls_prepared=false
var elapsed=0.
var bodies=[]
var debris_flow
var launch_ids=PackedInt64Array()
var last_us=0
var task_id=-1
# One overdue request can be serviced at the first free physics tick.
# Never put another solver job behind a running job on the shared grids.
var pending_step=false
var admit_from=-1
var work_state=PackedFloat32Array()
var work_mesh=[]
var work_bodies=[]
var work_dt=0.
var work_orient=Basis.IDENTITY
var work_us=0
var solve_us=0
var meter
var grid_failed=false
var work_walls_size=0
var queued_puts=[]
var queued_pumps=0
var thread_count=2
var count:int:
	get: return int(state[0])+queued_puts.size()
var drained:float:
	get: return state[10]

func _init(limit:int,d:float,iterations:int,rest_ratio:float=1.):
	capacity=limit
	spacing=d
	parcel=1000.*pow(d*rest_ratio*1.8,3.)
	state.resize(HEADER+capacity*7)
	state[1]=spacing
	state[3]=iterations
	state[5]=-9.81/1.8
	state[7]=limit
	state[47]=1.8

func attach(parent:Node3D):
	surface_mesh=ArrayMesh.new()
	surface_node=MeshInstance3D.new()
	surface_node.name="Капли"
	surface_node.mesh=surface_mesh
	var material=ShaderMaterial.new()
	material.shader=preload("res://native/drop.gdshader")
	surface_node.material_override=material
	surface_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(surface_node)

# Only legacy MultiMesh consumes transform rows. ArrayMesh uses the three
# arrays returned by the native mesher, so its state ends after the boxes.
func render_floats()->int:
	return capacity*12 if mesh and not surface_mesh else 0

# With only one worker, waiting for nested groups in the background
# solver can block the only thread that would execute their callbacks.
static var pool_limit=int(ProjectSettings.get_setting_with_override("threading/worker_pool/max_threads"))

static func worker_limit(requested:int)->int:
	if pool_limit==1 or pool_limit==0 or (pool_limit<0 and OS.get_processor_count()<=1):return 1
	if requested>0: return clampi(requested,1,8)
	# Keep some CPU time for the scene, Jolt and the renderer. The pool can
	# be smaller than this limit, and OS scheduling controls CPU placement.
	return clampi((OS.get_processor_count()+1)/2,1,4)

func set_capacity(new_cap:int):
	if new_cap<=capacity: return
	if task_id!=-1:
		_apply_completed()
	# The particle prefix stays in place. Rebuild colliders at the new offset.
	work_state=PackedFloat32Array()
	if state.resize(HEADER+new_cap*7)!=OK:return
	capacity=new_cap
	state[7]=float(capacity)
	state[8]=0.
	state[54]=0.
	dirty=true

func put(p:Vector3,v:Vector3)->bool:
	if count>=capacity: return false
	if task_id!=-1:
		queued_puts.append([p,v])
		return true
	if paused_index:paused_index=null
	var start=HEADER+int(state[0])*7
	write_vector(state,start,p)
	write_vector(state,start+3,v)
	state[start+6]=parcel
	state[0]+=1.
	entered+=state[start+6]
	return true

static func write_vector(data:PackedFloat32Array,start:int,p:Vector3):
	data[start]=p.x
	data[start+1]=p.y
	data[start+2]=p.z

static func read_vector(data:PackedFloat32Array,start:int)->Vector3:
	return Vector3(data[start],data[start+1],data[start+2])

func position(idx:int)->Vector3:
	return read_vector(state,HEADER+idx*7)

func body_box(data:PackedFloat32Array,t:Transform3D,size:Vector3,mass=0.,v=Vector3.ZERO):
	var start=data.size()
	data.resize(start+BOX)
	write_vector(data,start,t.origin)
	write_vector(data,start+3,size*.5)
	write_vector(data,start+6,t.basis.x)
	write_vector(data,start+9,t.basis.y)
	write_vector(data,start+12,t.basis.z)
	write_vector(data,start+15,v)
	data[start+18]=mass
	data[start+25]=0.
	data[start+26]=0.

func _clear_empty():
	# No future job is guaranteed when the last particle is removed.
	if count!=0:return
	paused_index=null
	for i in range(12,40):state[i]=0.
	state[43]=-1000.
	state[44]=0.
	state[55]=0.
	state[59]=0.
	queued_pumps=0
	admit_from=-1
	pending_step=false
	if surface_mesh:_clear_surface()
	if mesh:mesh.visible_instance_count=0

func _check_grid()->bool:
	if state[11]>=0.:
		grid_failed=false
		return true
	dirty=true
	if not grid_failed:push_error("Water collision grid exhausted")
	grid_failed=true
	if state[52]>0.:
		var first=clampi(int(state[50]),0,int(state[0]))
		admit_from=mini(admit_from,first) if admit_from>=0 else first
	if count==0:_clear_empty()
	return false

func _pack_colliders(start:int,moving:PackedFloat32Array):
	state[8]=(walls.size()+moving.size())/BOX
	state[54]=walls.size()/BOX
	state[60]=1. if render_floats()==0 else 0.
	# Keep the particle prefix and unchanged walls, then bulk-copy the new
	# moving boxes instead of assigning 27 script values for every body.
	state.resize(start if dirty else start+walls.size())
	state[53]=1. if dirty else 0.
	if dirty:
		state.append_array(walls)
		dirty=false
		walls_prepared=false
	state.append_array(moving)
	if render_floats():state.resize(state.size()+render_floats())

func integrate(dt:float,moving:PackedFloat32Array=PackedFloat32Array()):
	var begin=Time.get_ticks_usec()
	var start=HEADER+capacity*7
	state[2]=dt
	_pack_colliders(start,moving)
	if admit_from>=0:
		state[50]=mini(admit_from,int(state[0]))
		state[52]=1.
		admit_from=-1
	paused_index=null
	state=ClassDB.class_call_static(&"SeverWater",&"solve",state)
	entered-=state[51]
	if queued_pumps>0:
		var take=mini(queued_pumps,int(state[0]))
		queued_pumps=0
		if take>0:
			state[0]-=float(take)
			if admit_from>=0:admit_from=mini(admit_from,int(state[0]))
	if not _check_grid():return
	if count==0:_clear_empty()
	if surface_mesh:
		if count:
			_set_surface(ClassDB.class_call_static(&"SeverWater",&"surface",state))
	elif mesh:
		mesh.visible_instance_count=count
		if count: mesh.buffer=state.slice(start+walls.size()+moving.size())
	last_us=Time.get_ticks_usec()-begin

func collide_with_ship(ship)->PackedFloat32Array:
	var moving=PackedFloat32Array()
	var leaves={}
	for entry in ship.interior.doors:
		if not is_instance_valid(entry.leaf) or not ship.panels.has(entry.leaf): continue
		leaves[entry.leaf]=true
		body_box(moving,entry.leaf.transform,entry.leaf.get_meta("size"))
	if dirty and not walls_prepared:
		walls.clear()
		for b in ship.panels:
			if leaves.has(b) or b.position.y>2.3: continue
			body_box(walls,b.transform,b.get_meta("size"))
	bodies.clear()
	debris_flow=null
	launch_ids=PackedInt64Array()
	var adapter=ship.g.fluid
	if adapter is Object and adapter.has_method("pack_debris"):
		debris_flow=adapter
		launch_ids=adapter.ids.duplicate()
		return adapter.pack_debris(moving,ship.hull)
	# Legacy lab scenes provide plain dictionaries without the game adapter.
	var inv=ship.hull.global_transform.affine_inverse()
	for pair in ship.g.fluid.solver.floaters:
		if not is_instance_valid(pair.body): continue
		var body:RigidBody3D=pair.body
		var t=inv*body.global_transform
		if absf(t.origin.y)>2.4 or absf(t.origin.x)>22.5 or absf(t.origin.z)>5.4: continue
		t.basis=t.basis.orthonormalized()
		bodies.append([body,moving.size()])
		body_box(moving,t,pair.half*2./1.8,body.mass,inv.basis*body.linear_velocity)
	return moving

func step(ship,dt):
	var hull=ship.hull
	var b=hull.global_basis
	write_vector(state,4,b.inverse()*Vector3.DOWN*9.81)
	write_vector(state,40,hull.to_local(ship.g.player.global_position))
	var cam_local=hull.to_local(ship.g.camera.global_position) if ship.g.camera else Vector3(0,99,0)
	write_vector(state,56,cam_local)
	write_vector(state,46,Vector3(b.x.y,b.y.y,b.z.y))
	state[49]=hull.global_position.y-ship.wave_height(hull.global_position.x,hull.global_position.z)
	integrate(dt,collide_with_ship(ship))
	if grid_failed:return
	var orientation=b.orthonormalized()
	if debris_flow:debris_flow.apply_debris(state,orientation,launch_ids)
	for entry in bodies:
		var body=entry[0]
		var ofs=HEADER+capacity*7+walls.size()+entry[1]
		var force=read_vector(state,ofs+19)
		if force.length_squared()<.00001: continue
		body.apply_central_impulse(orientation*force.limit_length(body.mass*dt*24.))
		body.apply_torque_impulse(orientation*read_vector(state,ofs+22).limit_length(body.mass*dt*3.))

func _clear_surface():
	pending_surface=[]
	surface_bounds=AABB()
	regions=PackedVector3Array()
	render_state=SURFACE_TEXT[Surface.EMPTY]
	if surface_mesh.get_surface_count():surface_mesh.clear_surfaces()

func _set_surface(data:Array):
	if data.size()<3 or data[2].is_empty():
		_clear_surface()
		return
	pending_surface=data
	regions=data[3] if data.size()==4 else PackedVector3Array()
	if regions.size()>=2 and deferred_upload:
		surface_bounds=AABB(regions[0],regions[1]-regions[0]).grow(.001)
	else:
		present_surface(Surface.DRAW)
		surface_bounds=surface_mesh.get_aabb()

func touches_surface(box:AABB)->bool:
	if not box.intersects(surface_bounds):return false
	if regions.size()<4:return true
	for i in range(2,regions.size(),2):
		var lo=regions[i]
		var hi=regions[i+1]
		if box.intersects(AABB(lo,hi-lo)):return true
	return false

func present_surface(reason:Surface):
	render_state=SURFACE_TEXT[reason]
	var show_surface=reason==Surface.DRAW
	if show_surface and not pending_surface.is_empty():
		var arrays=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=pending_surface[0]
		arrays[Mesh.ARRAY_NORMAL]=pending_surface[1]
		arrays[Mesh.ARRAY_INDEX]=pending_surface[2]
		surface_mesh.clear_surfaces()
		surface_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		pending_surface=[]
		surface_uploads+=1
	if surface_node.visible!=show_surface:surface_node.visible=show_surface

func _worker_solve():
	var begin=Time.get_ticks_usec()
	work_state=ClassDB.class_call_static(&"SeverWater",&"solve",work_state)
	solve_us=Time.get_ticks_usec()-begin
	var cnt=int(work_state[0])
	if cnt>0 and work_state[11]>=0.:
		ClassDB.class_call_static(&"SeverWater",&"surface_prep",work_state)
		var n_cores=clampi(thread_count,1,8)
		if n_cores>1:
			var gid=WorkerThreadPool.add_group_task(func(i): ClassDB.class_call_static(&"SeverWater",&"surface_slice",work_state,i,n_cores),n_cores,n_cores,true,"SeverWaterSlices")
			WorkerThreadPool.wait_for_group_task_completion(gid)
		else:
			ClassDB.class_call_static(&"SeverWater",&"surface_slice",work_state,0,1)
		work_mesh=ClassDB.class_call_static(&"SeverWater",&"surface_finish_bounded",work_state)
	else:
		work_mesh=[]
	work_us=Time.get_ticks_usec()-begin

func _apply_completed():
	WorkerThreadPool.wait_for_task_completion(task_id)
	task_id=-1
	state=work_state
	paused_index=null
	if queued_puts.size()>0:
		# The inlet test must also cover drops that arrived during solve().
		admit_from=int(state[0])
		var batch=queued_puts
		queued_puts=[]
		for item in batch:
			if int(state[0])>=capacity: break
			var start=HEADER+int(state[0])*7
			write_vector(state,start,item[0])
			write_vector(state,start+3,item[1])
			state[start+6]=parcel
			state[0]+=1.
			entered+=parcel
	entered-=state[51]
	if queued_pumps>0:
		var take=mini(queued_pumps,int(state[0]))
		queued_pumps=0
		if take>0:
			state[0]-=float(take)
			if admit_from>=0:admit_from=mini(admit_from,int(state[0]))
	if not _check_grid():
		work_bodies.clear()
		work_mesh=[]
		return
	if count==0:
		_clear_empty()
		work_mesh=[]
	if surface_mesh and count:_set_surface(work_mesh)
	if debris_flow:debris_flow.apply_debris(state,work_orient,launch_ids)
	for entry in work_bodies:
		var body=entry[0]
		if not is_instance_valid(body): continue
		var ofs=HEADER+capacity*7+work_walls_size+entry[1]
		var force=read_vector(state,ofs+19)
		if force.length_squared()<.00001: continue
		body.apply_central_impulse(work_orient*force.limit_length(body.mass*work_dt*24.))
		body.apply_torque_impulse(work_orient*read_vector(state,ofs+22).limit_length(body.mass*work_dt*3.))
	work_bodies.clear()
	work_mesh=[]
	last_us=work_us
	if meter:meter.record(last_us,solve_us,state[62],int(state[63]))

func step_async(ship,dt):
	if task_id!=-1:
		if not WorkerThreadPool.is_task_completed(task_id):
			pending_step=true
			return
		_apply_completed()
	pending_step=false
	if admit_from>=0:
		state[50]=mini(admit_from,int(state[0]))
		state[52]=1.
		admit_from=-1
	if count==0: return
	var hull=ship.hull
	var b=hull.global_basis
	write_vector(state,4,b.inverse()*Vector3.DOWN*9.81)
	write_vector(state,40,hull.to_local(ship.g.player.global_position))
	var cam_local=hull.to_local(ship.g.camera.global_position) if ship.g.camera else Vector3(0,99,0)
	write_vector(state,56,cam_local)
	write_vector(state,46,Vector3(b.x.y,b.y.y,b.z.y))
	state[49]=hull.global_position.y-ship.wave_height(hull.global_position.x,hull.global_position.z)
	var moving=collide_with_ship(ship)
	var start=HEADER+capacity*7
	state[2]=dt
	_pack_colliders(start,moving)
	thread_count=worker_limit(ship.g.fluid_threads)
	# Snapshot before launch. The main thread can keep reading state while the
	# worker updates its own copy. Never alias PackedFloat32Array by assignment.
	state[61]=float(thread_count)
	work_state=state.duplicate()
	work_bodies=bodies.duplicate()
	work_dt=dt
	work_orient=b.orthonormalized()
	work_walls_size=walls.size()
	work_mesh=[]
	if meter:meter.launch(thread_count)
	task_id=WorkerThreadPool.add_task(_worker_solve,true,"SeverWaterStep")

func run_pending(ship,period:float):
	if pending_step and task_id==-1:
		state[50]=count
		state[52]=1.
		step_async(ship,period)

func pump(n:int)->int:
	if n<=0: return 0
	var removed=0
	while removed<n and queued_puts.size()>0:
		queued_puts.pop_back()
		removed+=1
	var left=n-removed
	if left>0:
		if task_id!=-1:
			var todo=mini(left,maxi(0,int(state[0])-queued_pumps))
			queued_pumps+=todo
			removed+=todo
		else:
			var take=mini(left,int(state[0]))
			if take>0:
				state[0]-=float(take)
				if admit_from>=0:admit_from=mini(admit_from,int(state[0]))
				removed+=take
	if task_id==-1 and count==0:_clear_empty()
	return removed

func remove_particles_in_aabb(box:AABB):
	if task_id!=-1:
		_apply_completed()
	var n=int(state[0])
	if n<=0: return
	var keep=0
	var removed_before_admit=0
	for i in n:
		var src=HEADER+i*7
		var p=Vector3(state[src],state[src+1],state[src+2])
		if box.has_point(p):
			if admit_from>=0 and i<admit_from: removed_before_admit+=1
			entered=maxf(0.,entered-state[src+6])
			continue
		if keep!=i:
			var dst=HEADER+keep*7
			for k in 7: state[dst+k]=state[src+k]
		keep+=1
	if admit_from>=0: admit_from-=removed_before_admit
	state[0]=float(keep)
	if keep==0:_clear_empty()
	dirty=true

func shutdown():
	pending_step=false
	if task_id!=-1:
		WorkerThreadPool.wait_for_task_completion(task_id)
		task_id=-1

func blast(center:Vector3,radius:float):
	for i in count:
		var delta=position(i)-center
		if delta.length_squared()>=radius*radius: continue
		var ofs=HEADER+7*i+3
		var impulse=(delta.normalized()+Vector3.UP*.45)*(1.-delta.length()/radius)*6.
		write_vector(state,ofs,read_vector(state,ofs)+impulse)

func still_water():
	if not paused_index or paused_index.link.size()!=int(state[0]):
		paused_index=preload("res://paused_water.gd").new(state)
	return paused_index

func camera_wet(p:Vector3,paused:bool,was_wet:bool)->bool:
	if state[0]<1.:return false
	if paused:
		return still_water().density(state,p)>(.24 if was_wet else .34)
	# state[55] is the eye density test from the last completed solve.
	# A maximum taken from a sparse column can include higher decks.
	return state[55]>.5

func nearby_surface(ship,world_point:Vector3)->float:
	var local=ship.hull.to_local(world_point)
	if ship.g.sim_paused:
		if state[0]<1.:return -INF
		return still_water().level(state,local,ship.hull.global_transform)
	if world_point.is_equal_approx(ship.g.player.global_position):
		var cached_p=read_vector(state,40)
		if local.distance_squared_to(cached_p)<0.35:
			return state[43] if state[44]>1. else -INF
	var highest=-INF
	var n=int(state[0])
	var step=maxi(1,n/450)
	var rad2=spacing*spacing*2.4
	var i=0
	while i<n:
		var p=position(i)
		var delta=p-local
		if absf(delta.y)<1.2 and delta.x*delta.x+delta.z*delta.z<rad2:
			highest=maxf(highest,ship.hull.to_global(p).y+spacing*.83)
		i+=step
	return highest
