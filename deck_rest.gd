extends RefCounted

# Small chips that actually rest on an intact floor follow the hull's rigid
# motion. Their scene parent, shape owners, draw slots and fluid ids never
# change. The contact certificate references a panel, not a renumberable RID
# shape index. Units are metres and seconds in the world frame.
const STRIDE=6
const DWELL=.175
const SPEED2=.065*.065
const SPIN2=.16*.16
const RELEASE_COOLDOWN=.45
var enabled=false
var held={}
var candidates={}
var cooldown={}
var clock:=0.
var previous_v:Vector3
var have_velocity=false
var inhibit_until:=0.
var releases:=0
var topology_changed:=false

class Support:
	var chip:RigidBody3D
	var panel:CollisionShape3D
	var anchor:Transform3D
	var support_pose:Transform3D
	var since:float
	var freeze_mode:int
	var side:float

func forget(id:int):
	held.erase(id)
	candidates.erase(id)
	cooldown.erase(id)

static func velocity(ship,p:Vector3)->Vector3:
	return ship.lin_vel+ship.ang_vel.cross(p-ship.hull.global_position)

func wake(flow,chip:RigidBody3D):
	if held.is_empty():return
	var id=chip.get_instance_id()
	var slot:Support=held.get(id)
	if not slot:return
	var ship=flow.g.ship
	var at=flow.HEAD+flow.ROW*flow.slots[id]
	var water=flow.runtime[at+32]==2.
	var impulse=Vector3.ZERO
	var torque=Vector3.ZERO
	if water:
		impulse=Vector3(flow.runtime[at+16],flow.runtime[at+17],flow.runtime[at+18])
		torque=Vector3(flow.runtime[at+19],flow.runtime[at+20],flow.runtime[at+21])
	flow.runtime[at+32]=0.
	for k in range(16,22):flow.runtime[at+k]=0.
	flow.runtime[at+8]=0.
	flow.runtime[at+9]=.20
	flow.runtime[at+26]=0.
	flow.runtime[at+27]=0.
	held.erase(id)
	cooldown[id]=clock+RELEASE_COOLDOWN
	releases+=1
	chip.freeze=false
	chip.freeze_mode=slot.freeze_mode
	chip.sleeping=false
	chip.linear_velocity=velocity(ship,chip.global_position)
	chip.angular_velocity=ship.ang_vel
	if water:
		chip.apply_central_impulse(impulse)
		chip.apply_torque_impulse(torque)

func _panel(r:RigidBody3D,ship,up:Vector3,side:float)->CollisionShape3D:
	if r.get_contact_count()==0:return null
	var ds=PhysicsServer3D.body_get_direct_state(r.get_rid())
	if not ds:return null
	for i in ds.get_contact_count():
		if ds.get_contact_collider_object(i)!=ship.hull:continue
		if ds.get_contact_local_normal(i).dot(up)<.965:continue
		if (ds.get_contact_local_position(i)-r.global_position).dot(up)>=-.008:continue
		var shape=ds.get_contact_collider_shape(i)
		if shape<0:continue
		var panel=ship.hull.shape_owner_get_owner(ship.hull.shape_find_owner(shape))
		if not panel is CollisionShape3D or not ship.panels.has(panel) or panel.disabled:continue
		if not panel.shape is BoxShape3D or panel.basis.y.y<.985:continue
		var size:Vector3=panel.shape.size
		if size.y>=minf(size.x,size.z):continue
		# A stationary shard bridging an edge may tip over. Only support
		# contacts opposite the load on the same broad face are valid.
		var local=panel.to_local(r.global_position)
		if absf(local.x)>=size.x*.5-.005 or absf(local.z)>=size.z*.5-.005:continue
		if side*local.y<size.y*.5:continue
		return panel
	return null

func _candidate(flow,ship,j:int,up:Vector3,xf:Transform3D)->Support:
	var at=flow.HEAD+flow.ROW*j
	var data:PackedFloat32Array=flow.runtime
	if data[at+6]>.68 or data[at+5]>.14 or data[at+9]>0 or data[at+10]!=0.:return null
	# Floaters never qualify just because their vertical speed crossed zero.
	var side=1.
	if data[at+12]>0.:
		# Measure the load normal to the deck. A wet, light fragment can
		# only rest against the underside when buoyancy keeps it there.
		var load=Vector3(data[at+16],data[at+17]-data[3],data[at+18])
		var normal=load.dot(up)
		if data[at+7]>=1.:
			if normal<1. or data[at+15]>.30:return null
			side=-1.
		elif normal>-.6:return null
		if (load-up*normal).length_squared()>maxf(.64,(normal*data[at+30])**2):return null
	var r:RigidBody3D=flow.solver.floaters[j].body
	if not is_instance_valid(r) or r.freeze or r.sleeping or r.is_queued_for_deletion():return null
	if not r.has_meta(&"short_bend_box") or r.has_meta(&"no_deck_rest"):return null
	var p=r.global_position
	if (r.linear_velocity-velocity(ship,p)).length_squared()>SPEED2:return null
	if (r.angular_velocity-ship.ang_vel).length_squared()>SPIN2:return null
	if not ship.inside(p) and p.y<.41*ship.wave_amp+.55*ship.storm_mix+.6:return null
	var panel=_panel(r,ship,up*side,side)
	if not panel:return null
	var id=r.get_instance_id()
	var trial:Support=candidates.get(id)
	var pose=xf.affine_inverse()*r.global_transform
	if trial and trial.panel==panel and trial.side==side and pose.origin.distance_squared_to(trial.anchor.origin)<.000225 and pose.basis.y.dot(trial.anchor.basis.y)>.999:
		return trial
	trial=Support.new()
	trial.side=side
	trial.chip=r
	trial.panel=panel
	trial.support_pose=panel.transform
	trial.anchor=pose
	trial.since=clock
	return trial

func _bind(flow,j:int,id:int,slot:Support,xf:Transform3D):
	var r=slot.chip
	slot.anchor=xf.affine_inverse()*r.global_transform
	slot.freeze_mode=r.freeze_mode
	r.linear_velocity=Vector3.ZERO
	r.angular_velocity=Vector3.ZERO
	r.freeze_mode=RigidBody3D.FREEZE_MODE_KINEMATIC
	r.freeze=true
	var at=flow.HEAD+flow.ROW*j
	flow.runtime[at+32]=slot.side
	flow.write_vector(at+33,slot.anchor.basis.x)
	flow.write_vector(at+36,slot.anchor.basis.y)
	flow.write_vector(at+39,slot.anchor.basis.z)
	flow.write_vector(at+42,slot.anchor.origin)
	held[id]=slot
	candidates.erase(id)

func _impact(r:RigidBody3D,hull:Node3D)->Vector3:
	if r.get_contact_count()==0:return Vector3.ZERO
	var ds=PhysicsServer3D.body_get_direct_state(r.get_rid())
	if not ds:return Vector3.ZERO
	var total=Vector3.ZERO
	for i in ds.get_contact_count():
		var other=ds.get_contact_collider_object(i)
		if other==hull or not other is RigidBody3D or other.freeze:continue
		total+=ds.get_contact_impulse(i)
	return total if total.length_squared()>.085*.085*r.mass*r.mass else Vector3.ZERO

func update(flow,ship,dt:float):
	if not enabled:return
	clock+=dt
	var xf:Transform3D=ship.hull.global_transform.orthonormalized()
	var up=xf.basis.y
	var floor_angle:float=flow.g.player.floor_max_angle
	if up.y<=cos(floor_angle) or (have_velocity and ship.lin_vel.distance_squared_to(previous_v)>maxf(.12,dt*6.)**2):
		inhibit_until=clock+RELEASE_COOLDOWN
	previous_v=ship.lin_vel
	have_velocity=true
	var release_all=clock<inhibit_until or flow.full_reference
	if release_all or topology_changed:
		topology_changed=false
		for id in held.keys():
			var slot:Support=held[id]
			var panel=slot.panel
			if release_all or not is_instance_valid(panel) or not ship.panels.has(panel) or panel.disabled or panel.transform!=slot.support_pose:
				wake(flow,slot.chip)
	# C only returns slots whose frozen bodies might need a response.
	var k=int(flow.runtime[32])-1
	while k>=0:
		var at=flow.HEAD+flow.ROW*k
		var id:int=flow.ids[k]
		k=int(flow.runtime[at+45])-1
		var slot:Support=held.get(id)
		if not slot:continue
		var r=slot.chip
		var splash=not ship.inside(r.global_position) and r.global_position.y<=.41*ship.wave_amp+.55*ship.storm_mix+.6
		var impulse=_impact(r,ship.hull)
		if splash or flow.runtime[at+32]==2. or (slot.side<0 and (flow.runtime[7]<=0. or flow.runtime[at+15]>.36)) or not impulse.is_zero_approx():
			wake(flow,r)
			if not impulse.is_zero_approx():r.apply_central_impulse(impulse)
	if release_all or up.y<cos(maxf(.0,floor_angle-.08)):
		candidates.clear()
		return
	for j in range(flow.tick%STRIDE,flow.ids.size(),STRIDE):
		var id:int=flow.ids[j]
		if held.has(id):continue
		if cooldown.has(id):
			if clock<cooldown[id]:continue
			cooldown.erase(id)
		var trial=_candidate(flow,ship,j,up,xf)
		if not trial:candidates.erase(id)
		elif clock-trial.since>=DWELL:_bind(flow,j,id,trial,xf)
		else:candidates[id]=trial
