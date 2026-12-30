extends SceneTree
var g
var s
var flow
var deck
var mat=StandardMaterial3D.new()
var checks=0
var bad=0
func _initialize():call_deferred("run")
func ok(flag:bool,what:String):
	checks+=1
	if not flag:bad+=1
	print("CHECK ",what," ",flag)
func chip(p:Vector3,kind=0,size=.28):
	var b=g.fracture.fragment(s.hull.to_global(p),Vector3.ONE*size,mat,kind)
	b.linear_velocity=Vector3.ZERO
	b.angular_velocity=Vector3.ZERO
	b.basis=Basis.IDENTITY
	return b
func advance(n:int):
	for i in n:
		await physics_frame
		flow.step(1./60.)
		g.fracture.step_bending(1./60.)
func run():
	seed(32)
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	g.start(3)
	s=g.ship
	flow=g.fluid
	deck=flow.deck
	await advance(3)
	var floor=s.plate(Vector3(0,5.,7.),Vector3(10.,.15,3.),"555555")
	var b=chip(Vector3(0,5.25,7.))
	var c=chip(Vector3(1,5.25,7.))
	var d=chip(Vector3(-2,5.25,7.))
	var hit=chip(Vector3(2,5.25,7.))
	var big=chip(Vector3(3,5.5,7.),0,.8)
	var wet=chip(Vector3(3.,.55,1.44))
	var ice=chip(Vector3(3.55,.55,1.44),1)
	for i in 12:
		await advance(6)
		var st=PhysicsServer3D.body_get_direct_state(b.get_rid())
		print("ICE ",s.hull.to_local(ice.position)," ",ice.freeze," ",ice.sleeping," ",ice.get_contact_count()," ",deck.candidates.has(ice.get_instance_id())," TRACE ",i*6+6," ",deck.held.size()," held / ",deck.candidates.size()," trial pos ",s.hull.to_local(b.position)," vel ",b.linear_velocity," contacts ",st.get_contact_count()," sleep ",b.sleeping," wet ",wet.freeze," ",s.hull.to_local(wet.position))
		if i==2 and st.get_contact_count():print("CONTACT ",st.get_contact_local_normal(0)," ",st.get_contact_local_position(0)," ",st.get_contact_collider_object(0)," idx ",st.get_contact_collider_shape(0))
	ok(b.freeze and c.freeze and d.freeze,"supported chips bind")
	ok(not big.freeze,"large dynamic")
	ok(wet.freeze and ice.freeze,"hold dry")
	g.toggle_sim_pause()
	g.toggle_sim_pause()
	ok(b.freeze and deck.held.has(b.get_instance_id()),"pause keeps support")
	var anchor=s.hull.to_local(b.position)
	for i in 15:
		s.hull.position.x+=.001
		s.lin_vel=Vector3(.06,0,0)
		await advance(1)
	ok(s.hull.to_local(b.position).distance_to(anchor)<.001 and b.freeze and not b.sleeping,"pose follows hull")
	var h=s.hold
	for j in 396:
		h.put(Vector3(2.45+(j%10)*.22,.47+(j/100)*.22,.89+((j/10)%10)*.22),Vector3.ZERO)
	h.step_async(s,1./30.)
	h._apply_completed()
	print("WATER ",h.count," boxes ",h.state[8]-h.state[54]," signal ",flow.runtime[flow.HEAD+flow.slots[ice.get_instance_id()]*flow.ROW+32])
	ok(h.state[8]-h.state[54]>=s.interior.doors.size()+2,"held water colliders")
	await advance(1)
	ok(not ice.freeze and wet.freeze,"buoyant wakes, dense stays")
	flow.wake_deck(c)
	c.apply_central_impulse(Vector3.UP*c.mass*2.)
	await advance(1)
	ok(not c.freeze and c.linear_velocity.y>1.,"external impulse")
	var drop=chip(Vector3(2,6.,7.1),0,.38)
	drop.linear_velocity=Vector3(0.,-3.,0.)
	var bound=hit.freeze
	for k in 27:
		await advance(1)
		if bound and not hit.freeze:
			print("HIT tick ",k," v ",hit.linear_velocity)
			break
	ok(bound and not hit.freeze,"contact with falling chip")
	s.remove_panel(floor)
	await advance(1)
	ok(not d.freeze and not b.freeze,"support destroyed")
	var f=s.plate(Vector3(0,5.,-7.),Vector3(8.,.15,3.),"555555")
	var t=chip(Vector3(1,5.25,-7.))
	s.lin_vel=Vector3.ZERO
	await advance(70)
	ok(t.freeze,"second floor")
	var a=s.hull.to_local(t.position)
	s.hull.basis=Basis(Vector3.FORWARD,g.player.floor_max_angle-.015).scaled(Vector3.ONE*1.8)
	await advance(1)
	ok(t.freeze and s.hull.to_local(t.position).distance_to(a)<.001,"below player angle")
	s.ang_vel=Vector3(0,0,-.12)
	s.hull.basis=Basis(Vector3.FORWARD,g.player.floor_max_angle+.01).scaled(Vector3.ONE*1.8)
	await advance(1)
	ok(not t.freeze and t.angular_velocity.distance_to(s.ang_vel)<.001,"heel release")
	print("FINAL ",checks," checks, failures ",bad," rest=",deck.held.size()," releases=",deck.releases)
	g.leave()
	g.free()
	for k in 6:await process_frame
	print("CLEAN ",get_node_count()," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(bad)
