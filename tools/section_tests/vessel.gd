extends SceneTree
# Headless regression check for the port. No player action is simulated.
var errors=[]
var ncheck=0
var types={}
var first_discrepancy=true

func _initialize():
	call_deferred("run")

func check(ok:bool,what:String):
	ncheck+=1
	if not ok:
		if not types.has(what):print("FAIL ",what)
		types[what]=types.get(what,0)+1
		errors.append(what)

func shown(n):
	return is_instance_valid(n) and n is MeshInstance3D and n.is_visible_in_tree() and n.layers!=0 and n.mesh!=null

func at(ship,where):
	for b in ship.panels:
		if b.position.distance_squared_to(where)<.00001:return b
	return null

func frames(n):
	for j in n:await physics_frame

func verify_slots(vessel,cam):
	var batches=vessel.draws
	var active=0
	var all_slots=0
	batches._process(0.)
	var eye=cam.get_camera_transform().origin
	for panel in batches.owners:
		check(is_instance_valid(panel) and vessel.panels.has(panel),"dangling owner")
		var primary=panel.get_child(0)
		var primary_hidden=false
		for slot in batches.owners[panel]:
			var n=slot.original
			check(n.get_parent()==panel and not n.visible,"source duplication")
			if n==primary:primary_hidden=true
			var distance=eye.distance_to(n.global_position)
			var near=n.visibility_range_end==0. or distance<n.visibility_range_end
			if absf(distance-n.visibility_range_end)>.0001:
				if first_discrepancy and near!=(slot.index>=0):
					print("RANGE example ",eye," ",distance," ",n.visibility_range_end," ",n.global_position," ",vessel.hull.to_global(slot.pose.origin)," ",slot.index," vs ",batches.last_eye)
					first_discrepancy=false
				check(near==(slot.index>=0),"distance cutoff")
			if slot.watch>=0:check(batches.ranged[slot.watch]==slot,"invalid range watch")
			if slot.index>=0:
				check(slot.page.active[slot.index]==slot,"invalid active index")
				var current=slot.page.multimesh.get_instance_transform(slot.index)
				if not current.is_equal_approx(slot.pose) and not types.has("stale instance transform"):print("TRANSFORM example ",current," vs ",slot.pose)
				check(current.is_equal_approx(slot.pose),"stale instance transform")
				active+=1
			all_slots+=1
		check(batches.contains(panel,primary)==primary_hidden,"primary detection")
	var total_visible=0
	for page in batches.get_children():
		check(page.multimesh.visible_instance_count==page.active.size(),"stale GPU count")
		total_visible+=page.active.size()
	check(active==total_visible,"orphan slot")
	print("SLOTS ",all_slots," active=",active," ranged=",batches.ranged.size()," owners=",batches.owners.size()," groups=",batches.get_child_count()," paints=",batches.paints.size())

func run():
	RenderingServer.set_render_loop_enabled(false)
	var g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.quality=1
	g.pc_mode=false
	g.start(3)
	await frames(9)
	var ship=g.ship
	var total=ship.panels.size()
	check(total==1169 and ship.hold.count==0 and g.scraps.is_empty(),"intact dry port")
	var layout=[]
	for b in ship.panels:
		check(b is CollisionShape3D and b.get_parent()==ship.hull and b.shape and not b.disabled,"panel collision")
		check(b.get_child_count()>0 and b.get_child(0) is MeshInstance3D,"primary surface")
		layout.append([b.transform,b.get_meta("size"),b.get_meta("kind"),b.get_meta("skin")])
	print("INTACT panels=",total," layout=",hash(layout)," doors=",ship.interior.doors.size()," water=",ship.hold.count)
	var original_camera=g.camera.global_transform
	for where in [Vector3(4.5,3.62,13.),Vector3(80,5,-12.),Vector3(-12.,5.,-12.),Vector3(4.5,3.62,13.)]:
		g.camera.global_position=where
		verify_slots(ship,g.camera)
	g.camera.global_transform=original_camera
	var cap=at(ship,Vector3(-17.5,2.17,-2.8))
	var bow=at(ship,Vector3(21.75,.45,0))
	var bulb=at(ship,Vector3(21.5,-1.18,0))
	check(cap!=null and bow!=null and bulb!=null,"reference panels")
	var orig=cap.global_position
	var local=cap.transform
	var leaf=ship.interior.doors[0]
	check(shown(leaf.leaf.get_child(0)),"door not lost")
	ship.interior.toggle_door(leaf)
	ship.apply_impulse(ship.hull.global_position,Vector3(150000.,0,0))
	await frames(34)
	check(not leaf.open and is_equal_approx(leaf.leaf.position.z,leaf.closed_z),"door slides")
	check(shown(leaf.leaf.get_child(0)),"door visible when closed")
	check(cap.transform.is_equal_approx(local) and orig.distance_to(cap.global_position)>.002,"moves with ship")
	check(ship.panels.size()==total and g.scraps.is_empty() and ship.hold.count==0,"motion keeps dry ship intact")
	print("MOTION displacement=",orig.distance_to(cap.global_position)," door_z=",leaf.leaf.position.z)
	# Exercise a real material change on an existing wooden panel when available.
	var timber=null
	for b in ship.panels:
		if int(b.get_meta("kind"))==1 and b.global_position.y>.25 and b.position.x<14. and ship.draws.contains(b,b.get_child(0)):
			timber=b
			break
	if timber:
		g.ignite(timber)
		g.fire_age[timber]=1.9
		g.burn_step()
		check(shown(timber.get_child(0)) and timber.get_child(0).material_override==g.material("6e3c24",0),"material change")
		g.burning.erase(timber)
		g.fire_age.erase(timber)
	check(timber!=null and not ship.draws.owners.has(timber),"changed wood no longer instanced")
	print("MATERIAL fixture=",timber!=null)
	# Record a repair in the same scene, then remove it as a separate lifetime.
	ship.patch(ship.hull.to_global(Vector3(1.,4.7,1.)),Vector3.UP)
	var patch_plate=null
	for b in ship.panels:
		if b.has_meta("flood_patch"):patch_plate=b
	check(patch_plate!=null and ship.panels.size()==total+1 and ship.hold.dirty and ship.portals_dirty,"repair added")
	if patch_plate:
		ship.remove_panel(patch_plate)
		check(not ship.panels.has(patch_plate) and patch_plate.disabled,"repair removed")
	var children=cap.get_children()
	var transforms=[]
	for m in children:transforms.append(m.global_transform)
	ship.release(cap,cap.global_position)
	var detached=g.scraps.back()
	check(ship.panels.size()==total-1 and not ship.panels.has(cap) and cap.disabled,"cap detached")
	check(g.fluid.slots.has(detached.get_instance_id()),"detached body registered")
	for j in children.size():
		var m=children[j]
		check(m.get_parent()==detached and shown(m),"released visual "+str(j))
		check(m.global_transform.is_equal_approx(transforms[j]),"released pose "+str(j))
	print("RELEASE meshes=",children.size()," count=",ship.panels.size()," mass=",detached.mass)
	var bow_mesh=bow.get_child(0)
	var bulb_proxy=bulb.get_child(0)
	var bulb_detail=bulb.get_child(1)
	var fixture=null
	var positions={}
	for b in ship.panels:
		if b.position.x<=16.:continue
		for ch in b.get_children():
			if ch.has_meta(&"ship_fixture"):fixture=ch
			if ch is MeshInstance3D or ch.has_meta(&"ship_fixture"):
				positions[ch]=ch.global_transform
	var before=ship.panels.size()
	var expected=0
	for b in ship.panels:
		if b.position.x>16.:expected+=1
	ship.snap_hull(16.,ship.SCALE.x)
	check(ship.panels.size()==before-expected and ship.detached_hulls.size()==1,"bow section separated")
	var section=ship.detached_hulls[0][0]
	check(shown(bow_mesh) and bow_mesh.get_parent()==section,"section visible")
	check(not shown(bulb_proxy) and shown(bulb_detail) and bulb_detail.get_parent()==section,"hidden proxy preserved")
	check(fixture!=null and fixture.get_parent()==section and fixture.is_visible_in_tree(),"large section keeps nested assets")
	var max_delta=0.
	for m in positions:
		var old=positions[m]
		max_delta=maxf(max_delta,old.origin.distance_to(m.global_position))
		check(m.get_parent()==section and old.basis.is_equal_approx(m.global_basis) and old.origin.distance_to(m.global_position)<.0001,"detached details retain orientation and position")
	print("SNAP children=",positions.size()," max offset=",max_delta)
	verify_slots(ship,g.camera)
	await frames(3)
	check(not is_instance_valid(cap) and not is_instance_valid(bow) and not is_instance_valid(patch_plate),"queued panels freed")
	check(shown(bow_mesh) and shown(children[0]),"no deferred disappearance")
	print("SECTION cut=",expected," remaining=",ship.panels.size()," children=",section.get_child_count())
	var w=g.world
	var hull=ship.hull
	g.start(2)
	await frames(3)
	check(not is_instance_valid(hull) and not is_instance_valid(w) and not is_instance_valid(section) and not is_instance_valid(detached),"old nodes freed")
	check(not g.ship and not g.fluid,"dry map released ship")
	g.quality=2
	g.start(6)
	await frames(4)
	check(g.ship.draws.owners.size()>0,"storm ship")
	verify_slots(g.ship,g.camera)
	g.quality=0
	g.start(3)
	await frames(4)
	verify_slots(g.ship,g.camera)
	check(g.ship.panels.size()==total and g.ship.hold.count==0 and g.scraps.is_empty(),"clean restart")
	# A primary whose material was grouped later than its trim must split.
	ship=g.ship
	var difficult=0
	var subject=null
	for b in ship.draws.owners:
		var list=ship.draws.owners[b]
		if list[0].original==b.get_child(0) or not ship.draws.contains(b,b.get_child(0)):continue
		difficult+=1
		var sz:Vector3=b.get_meta("size")
		if b.get_meta("skin") and sz.y>.5 and b.global_position.y>0. and sz.length()>1. and not subject:subject=b
	check(subject!=null,"trim-first fixture")
	if subject:
		var original=subject.get_child(0)
		var prev=g.fracture.stats.cut
		var size=subject.get_meta("size")
		seed(684)
		ship.damage(subject.global_position,.5,Vector3.ZERO,false)
		check(g.fracture.stats.cut>prev and not ship.panels.has(subject),"primary split")
		check(not ship.draws.owners.has(subject) and original.visible,"original restored")
		var recovered=0
		for b in ship.panels:
			if not ship.draws.owners.has(b) and b.global_position.distance_to(subject.global_position)<size.length() and b.get_child(0).material_override==original.material_override and b.get_child(0).visible:recovered+=1
		check(recovered>0,"visible remnants")
		print("SPLIT trim-first panels=",difficult," size=",size," cuts=",g.fracture.stats.cut-prev," nearby visible=",recovered)
		verify_slots(ship,g.camera)
	g.leave()
	g.free()
	for j in 8:await process_frame
	check(get_node_count()==1,"scene tree clean")
	print("FAILURES ",types)
	print("REGRESSION checks=",ncheck," failures=",errors.size()," nodes=",get_node_count()," orphan=",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(0 if errors.is_empty() else 1)
