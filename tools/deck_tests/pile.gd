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
	for j in 395:
		var b=g.fracture.fragment(s.hull.to_global(Vector3((j%25-12)*.29,5.25,8.+(j/25-7.5)*.28)),Vector3(.32,.23,.26),mat,[0,1,2,4,6][j%5])
		b.linear_velocity=Vector3.ZERO
		b.angular_velocity=Vector3.ZERO
		b.basis=Basis.IDENTITY
		bodies.append(b)
	var us=[]
	var update=[]
	var invalid=0
	var maxdrift=0.
	var before=s.hull.position
	for i in 361:
		var t=float(i)/60.
		var y=.08*sin(t*1.16)
		s.hull.position=before+Vector3(.022*sin(t),y,0.)
		s.lin_vel=Vector3(.022*cos(t),.0928*cos(t*1.16),0.)
		var t0=Time.get_ticks_usec()
		flow.step(1./60.)
		g.fracture.step_bending(1./60.)
		var t1=Time.get_ticks_usec()
		await physics_frame
		var t2=Time.get_ticks_usec()
		if i>=61:
			us.append(t2-t0)
			update.append(t1-t0)
		if i%120==0:
			var asleep=0
			var fixed=0
			for r in bodies:
				if not is_instance_valid(r) or not r.global_transform.is_finite():invalid+=1
				elif r.freeze:
					fixed+=1
					maxdrift=maxf(maxdrift,(s.hull.global_transform.orthonormalized()*deck.held[r.get_instance_id()].anchor).origin.distance_to(r.global_position))
				elif r.sleeping:asleep+=1
			print("AT ",i," fixed=",fixed," asleep=",asleep," active=",395-asleep-fixed," invalid=",invalid," drift=",maxdrift," released=",deck.releases if deck else 0)
	us.sort()
	update.sort()
	print("BENCH n=",us.size()," avg=",us.reduce(func(a,b):return a+b)*.001/us.size()," med=",us[149]*.001," p95=",us[284]*.001," update med=",update[149]*.001)
	g.leave()
	g.free()
	for k in 6:await process_frame
	print("CLEAN ",get_node_count()," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(invalid)
