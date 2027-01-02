extends SceneTree
var g
var s
var flow
var deck
func _initialize():call_deferred("run")
func run():
	seed(627)
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	g.start(3)
	s=g.ship
	flow=g.fluid
	deck=flow.get("deck")
	var floor=s.plate(Vector3(0,5.,8.),Vector3(10.,.15,5.),"555555")
	for i in 4:await physics_frame
	var mat=StandardMaterial3D.new()
	var bodies=[]
	seed(44)
	for layer in 3:
		var j=187
		var b=g.fracture.fragment(s.hull.to_global(Vector3((j%25-12)*.29,5.205+layer*.23,8.+(j/25-7.5)*.28)),Vector3(.32,.23,.26),mat,[0,1,2,4,6][j%5])
		b.linear_velocity=Vector3.ZERO
		b.angular_velocity=Vector3.ZERO
		b.basis=Basis.IDENTITY
		bodies.append(b)
	var p
	var r=bodies[2]
	for page in g.fracture.live_pages:
		if page.slots.has(r.get_instance_id()):p=page
	if not p:
		quit(1)
		return
	var ix=p.slots[r.get_instance_id()]
	var before=s.hull.position
	var tracked=0
	var invalid=0
	var max_err=0.
	var start=Vector3.ZERO
	var end=Vector3.ZERO
	var interp=p.view.physics_interpolation_mode==Node.PHYSICS_INTERPOLATION_MODE_ON
	var prev=r.global_position
	var prev2=prev
	var maxpath=0.
	var maxafter=0.
	for i in 110:
		var t=float(i)/60.
		s.hull.position=before+Vector3(.022*sin(t),.08*sin(t*1.16),0.)
		s.lin_vel=Vector3(.022*cos(t),.0928*cos(t*1.16),0.)
		flow.step(1./60.)
		g.fracture.step_bending(1./60.)
		if r.freeze:
			var pose=p.mesh.get_instance_transform(ix)
			max_err=maxf(max_err,pose.origin.distance_to(r.global_position))
			if tracked>2:
				maxpath=maxf(maxpath,Geometry3D.get_closest_point_to_segment(pose.origin,prev,r.global_position).distance_to(pose.origin))
				maxafter=maxf(maxafter,Geometry3D.get_closest_point_to_segment(pose.origin,prev2,prev).distance_to(pose.origin))
			if i%6==0:print("POSE ",i," ",pose.origin," prev2 ",prev2," prev ",prev," phys ",r.global_position," interpolation ",Engine.get_physics_interpolation_fraction())
			if not tracked:start=pose.origin
			end=pose.origin
			tracked+=1
			if not pose.is_finite() or p.mesh.visible_instance_count<=ix:invalid+=1
		prev2=prev
		prev=r.global_position
		await physics_frame
	print("PATH prev-to-now ",maxpath," prev2-to-prev ",maxafter)
	print("VISUAL tracked=",tracked," error=",max_err," distance=",start.distance_to(end)," interp=",interp," invalid=",invalid)
	if tracked<20 or minf(maxpath,maxafter)>.0001 or start.distance_to(end)<.005 or not interp:invalid+=1
	g.leave()
	g.free()
	for k in 6:await process_frame
	print("CLEAN ",get_node_count()," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(invalid)
