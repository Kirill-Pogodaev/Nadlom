extends Node3D
class_name FluidSolver

# CPU position-based fluids. Particles are data, never separate physics bodies.
class Particle:
	var position:Vector3
	var previous:Vector3
	var velocity:Vector3
	var mass:float
	func _init(p:Vector3,v:Vector3,m:float):
		position=p
		previous=p
		velocity=v
		mass=m

@export var spacing=.18
@export var iterations=3
@export var simulation_hz=30
@export var max_particles=450
@export var gravity=Vector3(0,-9.81,0)
@export var tank_min=Vector3(-2,0,-2)
@export var tank_max=Vector3(2,2,2)
@export var render_particles=true
@export var world_collisions=false
@export var drain_y=-INF
var particles:Array[Particle]=[]
var floaters=[]
var managed=false
var wake_deck:Callable
var query_debris:Callable
# Splash water has few drops but may share the scene with thousands of OBBs.
# Rebuild only when drops exist. Cells hold indices in registration order.
const BIN=2.4
var body_bins={}
var indexed_bounds=AABB()
var indexed=false
var lift_candidates=[]
var gentle={}
var last_contact_us=0
var last_lift_us=0
var grid={}
var mesh:MultiMesh
var display:MultiMeshInstance3D
var elapsed=0.0
var measured_ms=0.0
var total_mass_added=0.0
var total_mass_removed=0.0
var h=0.4
var rest_density=1000.0
var poly_factor=0.0
var grad_factor=0.0
var h2=0.0
const RHO=1000.0
const EPS=0.0001

func _ready():
	h=spacing*2.25
	h2=h*h
	poly_factor=315./(64.*PI*pow(h,9.))
	grad_factor=-45./(PI*pow(h,6.))
	if render_particles:
		var sphere=SphereMesh.new()
		sphere.radius=.5
		sphere.height=1.
		sphere.radial_segments=7
		sphere.rings=4
		mesh=MultiMesh.new()
		mesh.transform_format=MultiMesh.TRANSFORM_3D
		mesh.mesh=sphere
		mesh.instance_count=max_particles
		mesh.visible_instance_count=0
		display=MultiMeshInstance3D.new()
		display.name="Simulated water"
		display.multimesh=mesh
		var material=StandardMaterial3D.new()
		material.albedo_color=Color(.13,.48,.72,.69)
		material.roughness=.08
		material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		display.material_override=material
		display.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(display)

func particle_mass()->float:
	return RHO*spacing*spacing*spacing

func add_particle(at:Vector3,velocity=Vector3.ZERO,mass=-1.0)->bool:
	if particles.size()>=max_particles or not at.is_finite(): return false
	var m=particle_mass() if mass<0. else mass
	if m<=0.: return false
	particles.append(Particle.new(at,velocity,m))
	total_mass_added+=m
	return true

func fill_box(low:Vector3,high:Vector3)->int:
	var count=0
	var x=low.x
	while x<=high.x+EPS:
		var y=low.y
		while y<=high.y+EPS:
			var z=low.z
			while z<=high.z+EPS:
				if add_particle(Vector3(x,y,z)): count+=1
				z+=spacing
			y+=spacing
		x+=spacing
	return count

func remove_particle(index:int):
	if index<0 or index>=particles.size(): return
	total_mass_removed+=particles[index].mass
	particles.remove_at(index)

func total_mass()->float:
	var sum=0.0
	for p in particles: sum+=p.mass
	return sum

func register_floater(body:RigidBody3D,size:Vector3):
	var half=size*.5
	floaters.append({"body":body,"half":half,"radius":half.length()})

func _cell(point:Vector3)->Vector3i:
	return Vector3i(floori(point.x/h),floori(point.y/h),floori(point.z/h))

func _build_grid():
	grid.clear()
	for i in particles.size():
		var key=_cell(particles[i].position)
		if not grid.has(key): grid[key]=[]
		grid[key].append(i)

func _neighbors(point:Vector3)->Array:
	var found=[]
	var c=_cell(point)
	for x in range(-1,2):
		for y in range(-1,2):
			for z in range(-1,2):
				var bucket=grid.get(c+Vector3i(x,y,z))
				if bucket:found.append_array(bucket)
	return found

func _poly6(r2:float)->float:
	if r2>=h2: return 0.
	var q=h2-r2
	return poly_factor*q*q*q

func _grad(delta:Vector3)->Vector3:
	var r=delta.length()
	if r<EPS or r>=h: return Vector3.ZERO
	return grad_factor*(h-r)*(h-r)/r*delta

func _confine(p:Particle):
	var r=spacing*.43
	p.position=p.position.clamp(tank_min+Vector3.ONE*r,tank_max-Vector3.ONE*r)

func _splash_box()->AABB:
	var lo=particles[0].position
	var hi=lo
	for p in particles:
		lo=lo.min(p.position)
		hi=hi.max(p.position)
	return AABB(lo,hi-lo)

func _index_floaters():
	body_bins.clear()
	lift_candidates.clear()
	gentle.clear()
	indexed=floaters.size()>=24
	if not indexed:return
	indexed_bounds=_splash_box().grow(h*2.)
	var low=indexed_bounds.position
	var high=indexed_bounds.end
	var nearby=PackedFloat32Array()
	if query_debris.is_valid():nearby=query_debris.call(low,high,h)
	var count=int(nearby[0]) if nearby.size()>0 else floaters.size()
	for k in count:
		var j=int(nearby[8+k]) if nearby.size()>0 else k
		var item=floaters[j]
		var body:RigidBody3D=item.body
		if not is_instance_valid(body):continue
		var c=body.global_position
		var distance=c.distance_squared_to(c.clamp(low,high))
		# _height_and_flow only sees particles in the 27 cells around
		# a corner sample. Along each axis these are less than 2h away.
		var reach:float=item.radius+h+.0001
		var margin:float=item.radius*.52+3.465*h+.0001
		if distance<=margin*margin:lift_candidates.append(item)
		if distance>reach*reach:continue
		var r=Vector3.ONE*reach
		var lo=Vector3i(((c-r).max(low)/BIN).floor())
		var hi=Vector3i(((c+r).min(high)/BIN).floor())
		for x in range(lo.x,hi.x+1):
			for y in range(lo.y,hi.y+1):
				for z in range(lo.z,hi.z+1):
					var key=Vector3i(x,y,z)
					if not body_bins.has(key):body_bins[key]=[]
					body_bins[key].append(j)

func _defer_ripple(body:RigidBody3D,impulse:Vector3,offset:Vector3):
	# A shower can add up to a real impact, so threshold the vector sum
	# (including torque) only once, after all contacts and corner samples.
	if not gentle.has(body):gentle[body]=[Vector3.ZERO,Vector3.ZERO]
	var sum=gentle[body]
	sum[0]+=impulse
	sum[1]+=offset.cross(impulse)

func _resolve_ripples():
	for body in gentle:
		if not is_instance_valid(body):continue
		var sum=gentle[body]
		if sum[0].length()>body.mass*.065 or sum[1].length()>body.mass*.009:
			if body.freeze and wake_deck.is_valid():wake_deck.call(body)
			if body.freeze:continue
			body.apply_central_impulse(sum[0])
			body.apply_torque_impulse(sum[1])
	gentle.clear()

func _collide_floaters(p:Particle,dt:float):
	var radius=spacing*.43
	var use_bins=indexed and indexed_bounds.has_point(p.position)
	var key=Vector3i((p.position/BIN).floor())
	var bucket=body_bins.get(key,[]) if use_bins else floaters
	var cursor=0
	while cursor<bucket.size():
		var index:int=bucket[cursor] if use_bins else cursor
		cursor+=1
		var item=floaters[index]
		var body=item.body
		if not is_instance_valid(body): continue
		var half:Vector3=item.half
		if body.global_position.distance_squared_to(p.position)>pow(item.radius+h,2.): continue
		var local=body.to_local(p.position)
		var close=local.clamp(-half,half)
		var delta=local-close
		var length=delta.length()
		if length>=radius: continue
		var normal=Vector3.ZERO
		if length>EPS: normal=delta/length
		else:
			var margin=half-local.abs()
			var axis=margin.min_axis_index()
			normal[axis]=1. if local[axis]>=0. else -1.
			length=-margin[axis]
		var move_local=normal*(radius-length)
		var move_world=body.global_basis*move_local
		p.position+=move_world
		# Equal and opposite impulse, bounded for a stable mobile timestep.
		var impulse=-move_world*p.mass/maxf(dt,.01)*.025
		var at=p.position-body.global_position
		if managed and (body.freeze or (body.sleeping and item.radius<.59)):_defer_ripple(body,impulse.limit_length(.12),at)
		else:body.apply_impulse(impulse.limit_length(.12),at)
		# A projection can cross a cell or even the initial query box.
		# Continue in the new cell strictly after the current collider.
		if use_bins:
			var next=Vector3i((p.position/BIN).floor())
			if not indexed_bounds.has_point(p.position):
				use_bins=false
				bucket=floaters
				cursor=index+1
			elif next!=key:
				key=next
				bucket=body_bins.get(key,[])
				cursor=bucket.bsearch(index+1)

func _height_and_flow(point:Vector3)->Vector4:
	# Particle-derived local free surface and mean flow near a buoyancy sample.
	var level=-INF
	var motion=Vector3.ZERO
	var weight=0.0
	for idx in _neighbors(point):
		var p=particles[idx]
		var dx=Vector2(p.position.x-point.x,p.position.z-point.z)
		var d=dx.length()
		if d>h*1.35: continue
		var w=maxf(.01,1.-d/(h*1.35))
		level=maxf(level,p.position.y+spacing*.5)
		motion+=p.velocity*w
		weight+=w
	if weight>0.: motion/=weight
	return Vector4(level,motion.x,motion.y,motion.z)

func _float_bodies(dt:float):
	var candidates=lift_candidates if indexed and indexed_bounds.encloses(_splash_box()) else floaters
	for item in candidates:
		var body:RigidBody3D=item.body
		if not is_instance_valid(body) or body.freeze: continue
		var half:Vector3=item.half
		var volume=half.x*half.y*half.z*8.
		for sx in [-1.,1.]:
			for sz in [-1.,1.]:
				var offset=body.global_basis*Vector3(half.x*sx*.52,0.,half.z*sz*.52)
				var sample=body.global_position+offset
				var water=_height_and_flow(sample)
				if not is_finite(water.x): continue
				var lower=sample.y-half.y
				var submergence=clampf((water.x-lower)/(half.y*2.),0.,1.)
				if submergence<=0.: continue
				var force=Vector3.UP*(RHO*gravity.length()*volume*.25*submergence)
				var flow=Vector3(water.y,water.z,water.w)
				var relative=flow-body.linear_velocity-body.angular_velocity.cross(offset)
				force+=relative*minf(24.,RHO*volume*.7)*submergence
				var bounded=force.limit_length(body.mass*gravity.length()*.75)
				if managed and (body.freeze or (body.sleeping and item.radius<.59)):_defer_ripple(body,bounded*dt,offset)
				else:body.apply_force(bounded,offset)

func advance(dt:float):
	if particles.is_empty(): return
	var t=Time.get_ticks_usec()
	if not managed:floaters=floaters.filter(func(item): return is_instance_valid(item.body) and not item.body.is_queued_for_deletion())
	dt=minf(dt,1./20.)
	for p in particles:
		p.previous=p.position
		p.velocity+=gravity*dt
		p.position+=p.velocity*dt
		if world_collisions:
			var query=PhysicsRayQueryParameters3D.create(p.previous,p.position,1)
			var hit=get_world_3d().direct_space_state.intersect_ray(query)
			if hit:
				p.position=hit.position+hit.normal*spacing*.45
				p.velocity=p.velocity.slide(hit.normal)*.7
				if hit.collider is RigidBody3D:
					hit.collider.apply_impulse(-hit.normal*minf(1.,p.mass*.15),hit.position-hit.collider.global_position)
		_confine(p)
	_build_grid()
	var start=Time.get_ticks_usec()
	_index_floaters()
	last_contact_us=Time.get_ticks_usec()-start
	var neighbors=[]
	neighbors.resize(particles.size())
	for i in particles.size(): neighbors[i]=_neighbors(particles[i].position)
	for iteration in iterations:
		var lambdas=PackedFloat32Array()
		lambdas.resize(particles.size())
		for i in particles.size():
			var a=particles[i]
			var density=a.mass*_poly6(0.)
			var self_gradient=Vector3.ZERO
			var sum_gradient=0.0
			for j in neighbors[i]:
				if i==j: continue
				var b=particles[j]
				var d=a.position-b.position
				density+=b.mass*_poly6(d.length_squared())
				var grad=_grad(d)*b.mass/RHO
				self_gradient+=grad
				sum_gradient+=grad.length_squared()
			sum_gradient+=self_gradient.length_squared()
			lambdas[i]=-maxf(0.,density/RHO-1.)/(sum_gradient+.003)
		var changes=[]
		changes.resize(particles.size())
		for i in particles.size():
			var a=particles[i]
			var correction=Vector3.ZERO
			for j in neighbors[i]:
				if i==j: continue
				var b=particles[j]
				correction+=(lambdas[i]+lambdas[j])*_grad(a.position-b.position)*b.mass/RHO
			changes[i]=correction.limit_length(spacing*.4)
		start=Time.get_ticks_usec()
		for i in particles.size():
			particles[i].position+=changes[i]
			_confine(particles[i])
			_collide_floaters(particles[i],dt)
			_confine(particles[i])
		last_contact_us+=Time.get_ticks_usec()-start
	_build_grid()
	start=Time.get_ticks_usec()
	_float_bodies(dt)
	_resolve_ripples()
	last_lift_us=Time.get_ticks_usec()-start
	for p in particles:
		p.velocity=(p.position-p.previous)/dt
		p.velocity*=.995
		p.velocity=p.velocity.limit_length(18.)
	if is_finite(drain_y):
		for i in range(particles.size()-1,-1,-1):
			if particles[i].position.y<drain_y: remove_particle(i)
	_render()
	measured_ms=(Time.get_ticks_usec()-t)/1000.

func _render():
	if not mesh: return
	mesh.visible_instance_count=particles.size()
	for i in particles.size():
		var p=particles[i]
		mesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*spacing*.86),p.position))

func _physics_process(delta):
	elapsed+=delta
	var period=1.0/maxf(1.,simulation_hz)
	if elapsed>=period:
		advance(elapsed)
		elapsed=0.
