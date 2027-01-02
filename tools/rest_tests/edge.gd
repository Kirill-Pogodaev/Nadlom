extends "res://tools/deck_tests/test.gd"

func run():
	seed(627)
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
	var flap=g.fracture.fragment(s.hull.to_global(Vector3(1.,5.18,7.)),Vector3(.95,.12,.4),mat,0)
	flap.linear_velocity=Vector3.ZERO
	flap.angular_velocity=Vector3.ZERO
	flap.basis=Basis.IDENTITY
	var tail=s.plate(Vector3(2.,5.18,7.),Vector3(.53,.07,.29),"666666")
	s.release(tail,Vector3.ZERO)
	var fixture=g.scraps[-1]
	fixture.linear_velocity=Vector3.ZERO
	fixture.angular_velocity=Vector3.ZERO
	var no=chip(Vector3(-2,5.25,7.))
	no.set_meta(&"no_deck_rest",true)
	var slide=chip(Vector3(-1,5.25,7.))
	# Keep the slide measurable. At normal friction Jolt stops it
	# within a few ticks even if it is pushed again every frame.
	slide.physics_material_override=PhysicsMaterial.new()
	slide.physics_material_override.friction=0.
	var start=slide.position.x
	var tracked=false
	var base=s.hull.position
	for i in 60:
		var t=float(i)/60.
		s.hull.position=base+Vector3(0.,.08*sin(t*1.16),0.)
		s.lin_vel=Vector3(0.,.0928*cos(t*1.16),0.)
		slide.linear_velocity=Vector3(.09,slide.linear_velocity.y,0.)
		await advance(1)
		tracked=tracked or slide.freeze
	ok(flap.freeze,"flat dry fragment longer than 68 cm")
	ok(fixture.freeze,"single short fixture")
	ok(not no.freeze,"opt out")
	print("SLIDE ",slide.position.x-start)
	ok(not tracked and slide.position.x-start>.065,"drifting fragment never latched")
	s.remove_panel(floor)
	await advance(1)
	ok(not flap.freeze and not fixture.freeze,"both dynamic after support loss")
	print("FINAL ",checks," checks, failures ",bad)
	g.leave()
	g.free()
	for k in 6:await process_frame
	print("CLEAN ",get_node_count()," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(bad)
