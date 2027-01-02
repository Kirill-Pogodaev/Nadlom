extends RefCounted

# Small chips that actually rest on an intact floor follow the hull's rigid
# motion. Their scene parent, shape owners, draw slots and fluid ids never
# change. The contact certificate references a panel, not a renumberable RID
# shape index. Units are metres and seconds in the world frame.
# Three samples over 100 ms dry / four over 150 ms wet at 60 Hz.
# Admit solver jitter, but reject drift across the whole observation window.
const STRIDE=3
const DRY_DWELL=.09
const WET_DWELL=.14
const PLATE_DWELL=.19
const SPEED2=.12*.12
const SPIN2=.32*.32
const MAX_DRIFT2=.005*.005
const RELEASE_COOLDOWN=.45
const CONTACT_DRIFT2=.018*.018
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
# A shape index is a hint, never a support certificate. The hull can have
# thousands of shapes. Avoid shape_find_owner's linear scan on every probe.
var _owners:Dictionary[int,int]={}
var _hull_id:int=0
var unsupported:Array[int]=[]
# Snapshot for the current physics tick. No references to the ship or its shapes.
var _origin:Vector3
var _linear:Vector3
var _angular:Vector3
var _splash_y:float

class Support:
	var chip:RigidBody3D
	var panel:CollisionShape3D
	var anchor:Transform3D
	var support_pose:Transform3D
	var since:float
	var freeze_mode:int
	var side:float
	var parent_id:int=0
	var children:Dictionary
	# Ship-local positions of neighbours already touching this body when it
	# was still dynamic. Never add a new contact to a frozen support.
	var neighbours:Dictionary[int,Vector3]
	var dwell:float

func _unlink(id:int,slot:Support):
	if slot.parent_id:
		var parent:Support=held.get(slot.parent_id)
		if parent:parent.children.erase(id)
	# Only ids, never retained bodies or mutable fluid slot indices. A
	# tree_exiting callback may run during teardown or a physics query.
	for child in slot.children:unsupported.append(child)
	held.erase(id)

func forget(id:int):
	var slot:Support=held.get(id)
	if slot:_unlink(id,slot)
	candidates.erase(id)
	cooldown.erase(id)

static func velocity(ship,p:Vector3)->Vector3:
	return ship.lin_vel+ship.ang_vel.cross(p-ship.hull.global_position)

func wake(flow,chip:RigidBody3D):
	if held.is_empty():return
	var id=chip.get_instance_id()
	var slot:Support=held.get(id)
	if not slot:return
	_release(flow,id,slot)
	_release_unsupported(flow)

func _release_unsupported(flow):
	while not unsupported.is_empty():
		var id:int=unsupported.pop_back()
		var slot:Support=held.get(id)
		if slot:_release(flow,id,slot)

func _release(flow,id:int,slot:Support):
	var chip=slot.chip
	var ship=flow.g.ship
	var at=flow.HEAD+flow.ROW*flow.slots[id]
	var water=flow.runtime[at+32]==2.
	var impulse=Vector3.ZERO
	var torque=Vector3.ZERO
	if water:
		impulse=Vector3(flow.runtime[at+16],flow.runtime[at+17],flow.runtime[at+18])
		torque=Vector3(flow.runtime[at+19],flow.runtime[at+20],flow.runtime[at+21])
	flow.runtime[at+32]=0.
	flow.runtime[at+45]=0.
	for k in range(16,22):flow.runtime[at+k]=0.
	flow.runtime[at+8]=0.
	flow.runtime[at+9]=.20
	flow.runtime[at+26]=0.
	flow.runtime[at+27]=0.
	_unlink(id,slot)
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

# A stack has one path down to a real panel. Only an already bound
# immutable box can support a new chip, so a cycle cannot form.
func _supports_center(base:RigidBody3D,p:Vector3,up:Vector3)->bool:
	var col=base.get_child(0)
	if not col is CollisionShape3D or col.disabled or not col.shape is BoxShape3D:return false
	var local=col.to_local(p)
	var dir=col.global_basis.transposed()*up
	var axis=dir.abs().max_axis_index()
	if absf(dir[axis])<.985:return false
	var half:Vector3=col.shape.size*.5
	if local[axis]*signf(dir[axis])<half[axis]:return false
	for k in 3:
		if k!=axis and absf(local[k])>=half[k]-.005:return false
	return true

func _invalidate_owners():
	_owners.clear()

func _panel_for_shape(hull:CollisionObject3D,shape:int)->CollisionShape3D:
	var key:int=_owners.get(shape,-1)
	if key>=0 and hull.shape_owner_get_shape_count(key)==1 and hull.shape_owner_get_shape_index(key,0)==shape:
		return hull.shape_owner_get_owner(key) as CollisionShape3D
	key=hull.shape_find_owner(shape)
	if key<0:return null
	var col=hull.shape_owner_get_owner(key) as CollisionShape3D
	if col:_owners[shape]=key
	return col

func _on_panel(p:Vector3,ship,hull:CollisionObject3D,side:float,panels:Dictionary,shape:int)->CollisionShape3D:
	var panel:CollisionShape3D=panels.get(shape)
	if not panel:
		var owner=_panel_for_shape(hull,shape)
		if not owner is CollisionShape3D or not ship.panels.has(owner) or owner.disabled:return null
		if not owner.shape is BoxShape3D or owner.basis.y.y<.985:return null
		# Exclude sliding door leaves and slender uprights.
		var extent:Vector3=owner.shape.size
		if extent.y>=minf(extent.x,extent.z) and minf(extent.x,extent.z)<.20:return null
		panels[shape]=owner
		panel=owner
	var size:Vector3=panel.shape.size
	# A stationary shard bridging an edge may tip over. Only support
	# contacts opposite the load on the same broad face are valid.
	var local=panel.to_local(p)
	if absf(local.x)>=size.x*.5-.005 or absf(local.z)>=size.z*.5-.005:return null
	if side*local.y<size.y*.5:return null
	return panel

func _support(r:RigidBody3D,p:Vector3,ship,up:Vector3,side:float,panels:Dictionary)->Node3D:
	var ds=PhysicsServer3D.body_get_direct_state(r.get_rid())
	if not ds:return null
	var base:RigidBody3D
	var hull:CollisionObject3D=ship.hull
	var last_shape:=-1
	var last_base:RigidBody3D
	for i in ds.get_contact_count():
		if ds.get_contact_local_normal(i).dot(up)<.965:continue
		if (ds.get_contact_local_position(i)-p).dot(up)>=-.008:continue
		var other=ds.get_contact_collider_object(i)
		# Filter each contact first. The remaining centre/face tests are
		# identical for multiple contact points on the same support.
		if other!=hull:
			if base or other==last_base or not other is RigidBody3D or not other.freeze or other.is_queued_for_deletion():continue
			last_base=other
			var lower:Support=held.get(other.get_instance_id())
			if lower and lower.side==side and _supports_center(other,p,up):base=other
			continue
		var shape=ds.get_contact_collider_shape(i)
		if shape<0 or shape==last_shape:continue
		last_shape=shape
		var panel=_on_panel(p,ship,hull,side,panels,shape)
		if panel:return panel
	return base

func _candidate(flow,ship,j:int,up:Vector3,inv:Transform3D,panels:Dictionary)->Support:
	var at=flow.HEAD+flow.ROW*j
	var data:PackedFloat32Array=flow.runtime
	var hint:=int(data[at+45])
	if hint<0 or data[at+9]>0 or data[at+10]!=0.:return null
	var medium=data[at+6]>.68 or data[at+5]>.14
	# Keep the existing water solver's limits. Outside its small-chip
	# path there is no filtered force available to certify wet support.
	if medium and (data[at+12]>0. or data[at+6]>1.5 or data[at+5]>.28):return null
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
	if not is_instance_valid(r) or r.freeze or r.sleeping or r.is_queued_for_deletion() or r.get_contact_count()==0:return null
	var p=r.global_position
	if (r.linear_velocity-(_linear+_angular.cross(p-_origin))).length_squared()>SPEED2:return null
	if (r.angular_velocity-_angular).length_squared()>SPIN2:return null
	if r.has_meta(&"no_deck_rest"):return null
	if not r.has_meta(&"short_bend_box"):
		# A detached fixture also has a single centered proxy. Only use
		# boxes shorter than the minimum length for bending (1.35 m).
		if r.get_meta(&"category","")!="fixture" or data[at+6]>=1.35:return null
		var col=r.get_child(0)
		if not col is CollisionShape3D or not col.shape is BoxShape3D or col.disabled or col.position!=Vector3.ZERO:return null
	# Outside: exclude wave reach. Inside: exclude plates in a wet hold.
	# Avoid a hull transform when neither (or both) would reject the chip.
	var outside_reject:bool=p.y<_splash_y
	var inside_reject:bool=medium and data[7]>0.
	if outside_reject:
		if inside_reject or not ship.inside(p):return null
	elif inside_reject and ship.inside(p):return null
	var support:Node3D
	if hint>0:support=_on_panel(p,ship,ship.hull,side,panels,hint-1)
	else:support=_support(r,p,ship,up*side,side,panels)
	if not support:return null
	var parent_id=support.get_instance_id() if support is RigidBody3D else 0
	var panel:CollisionShape3D=held[parent_id].panel if parent_id else support
	var dwell=PLATE_DWELL if medium else (WET_DWELL if data[at+12]>0. else DRY_DWELL)
	var id=r.get_instance_id()
	var trial:Support=candidates.get(id)
	var pose=inv*r.global_transform
	if (trial and trial.parent_id==parent_id and trial.panel==panel and trial.side==side
			and trial.support_pose==panel.transform and trial.dwell==dwell
			and pose.origin.distance_squared_to(trial.anchor.origin)<MAX_DRIFT2
			and pose.basis.x.dot(trial.anchor.basis.x)>.9998 and pose.basis.y.dot(trial.anchor.basis.y)>.9998):
		return trial
	trial=Support.new()
	trial.side=side
	trial.parent_id=parent_id
	trial.dwell=dwell
	trial.chip=r
	trial.panel=panel
	trial.support_pose=panel.transform
	trial.anchor=pose
	trial.since=clock
	return trial

func _quiet_neighbour(r:RigidBody3D)->bool:
	return (r.has_meta(&"short_bend_box") or r.get_meta(&"category","")=="fixture") and (
			r.linear_velocity-(_linear+_angular.cross(r.global_position-_origin))).length_squared()<=SPEED2 and (
			r.angular_velocity-_angular).length_squared()<=SPIN2

func _bind(flow,j:int,id:int,slot:Support,inv:Transform3D):
	var r=slot.chip
	slot.anchor=inv*r.global_transform
	slot.freeze_mode=r.freeze_mode
	# An inclined shard can transmit its weight at a side contact every
	# single tick. Remember existing loads before Jolt changes the body mode.
	var ds=PhysicsServer3D.body_get_direct_state(r.get_rid())
	if ds:
		for i in ds.get_contact_count():
			var other=ds.get_contact_collider_object(i)
			if other is RigidBody3D and not other.freeze and _quiet_neighbour(other):
				slot.neighbours[other.get_instance_id()]=inv*other.global_position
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
	if slot.parent_id:held[slot.parent_id].children[id]=true
	held[id]=slot
	candidates.erase(id)

func _impact(slot:Support,hull:CollisionObject3D,xf:Transform3D,up:Vector3,weight_step:float)->Vector3:
	var r=slot.chip
	if r.get_contact_count()==0:return Vector3.ZERO
	var ds=PhysicsServer3D.body_get_direct_state(r.get_rid())
	if not ds:return Vector3.ZERO
	var total=Vector3.ZERO
	var last:RigidBody3D
	var resting:=false
	for i in ds.get_contact_count():
		var impulse=ds.get_contact_impulse(i)
		if impulse==Vector3.ZERO:continue
		var other=ds.get_contact_collider_object(i)
		if other==hull or not other is RigidBody3D or other.freeze:continue
		# Keep every new lateral hit and every strong or moving contact.
		# Only an unchanged preload can use the existing weight allowance
		# on an inclined contact. Motion is sampled once per contact pair.
		if impulse.length_squared()<=(weight_step*other.mass)**2:
			if other!=last:
				last=other
				resting=_quiet_neighbour(last)
			if resting:
				if ds.get_contact_local_normal(i).dot(up)<-.965:continue
				var id=other.get_instance_id()
				if slot.neighbours.has(id):
					var old:Vector3=xf*slot.neighbours[id]
					if old.distance_squared_to(other.global_position)<CONTACT_DRIFT2:continue
					slot.neighbours.erase(id)
		total+=impulse
	return total if total.length_squared()>.085*.085*r.mass*r.mass else Vector3.ZERO

func update(flow,ship,dt:float):
	if not enabled:return
	clock+=dt
	if not unsupported.is_empty():_release_unsupported(flow)
	var hull:CollisionObject3D=ship.hull
	if _hull_id!=hull.get_instance_id():
		_owners.clear()
		_hull_id=hull.get_instance_id()
		# A queued removal renumbers shapes later, on actual unparenting.
		if not hull.child_order_changed.is_connected(_invalidate_owners):
			hull.child_order_changed.connect(_invalidate_owners)
	if topology_changed:_owners.clear()
	var xf:Transform3D=hull.global_transform.orthonormalized()
	var up=xf.basis.y
	_origin=xf.origin
	_linear=ship.lin_vel
	_angular=ship.ang_vel
	_splash_y=.41*ship.wave_amp+.55*ship.storm_mix+.6
	var floor_angle:float=flow.g.player.floor_max_angle
	if up.y<=cos(floor_angle) or (have_velocity and _linear.distance_squared_to(previous_v)>maxf(.12,dt*6.)**2):
		inhibit_until=clock+RELEASE_COOLDOWN
	previous_v=_linear
	have_velocity=true
	var release_all=clock<inhibit_until or flow.full_reference
	if release_all or topology_changed:
		topology_changed=false
		for id in held.keys():
			var slot:Support=held.get(id)
			if not slot:continue
			var panel=slot.panel
			if release_all or not is_instance_valid(panel) or not ship.panels.has(panel) or panel.disabled or panel.transform!=slot.support_pose:
				wake(flow,slot.chip)
	# C only returns slots whose frozen bodies might need a response.
	var k=int(flow.runtime[32])-1
	var weight_step:float=3.*flow.runtime[3]*dt
	while k>=0:
		var at=flow.HEAD+flow.ROW*k
		var id:int=flow.ids[k]
		k=int(flow.runtime[at+45])-1
		var slot:Support=held.get(id)
		if not slot:continue
		var r=slot.chip
		var p=r.global_position
		var splash=p.y<=_splash_y and not ship.inside(p)
		var impulse=_impact(slot,hull,xf,up*slot.side,weight_step)
		if splash or flow.runtime[at+32]==2. or (slot.side<0 and (flow.runtime[7]<=0. or flow.runtime[at+15]>.36)) or not impulse.is_zero_approx():
			wake(flow,r)
			if not impulse.is_zero_approx():r.apply_central_impulse(impulse)
	if release_all or up.y<cos(maxf(.0,floor_angle-.08)):
		candidates.clear()
		return
	if held.size()==flow.ids.size():return
	# Hull shape indices can change whenever panels, doors or patches are
	# added or removed. Only reuse them inside this synchronous scan.
	var panels:Dictionary={}
	var inv=xf.affine_inverse()
	for j in range(flow.tick%STRIDE,flow.ids.size(),STRIDE):
		var id:int=flow.ids[j]
		if held.has(id):continue
		if cooldown.has(id):
			if clock<cooldown[id]:continue
			cooldown.erase(id)
		var trial=_candidate(flow,ship,j,up,inv,panels)
		if not trial:candidates.erase(id)
		elif clock-trial.since>=trial.dwell:_bind(flow,j,id,trial,inv)
		else:candidates[id]=trial
