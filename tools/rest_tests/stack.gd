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
	var stacks=[]
	for i in 5:
		var stack=[]
		for j in 3:
			stack.append(chip(Vector3(i-2,5.20+j*.21,7.)))
		stacks.append(stack)
	var base=s.hull.position
	for i in 112:
		var t=float(i)/60.
		s.hull.position=base+Vector3(.022*sin(t),.08*sin(t*1.16),0.)
		s.lin_vel=Vector3(.022*cos(t),.0928*cos(t*1.16),0.)
		await advance(1)
	ok(deck.held.size()==15,"all five columns bound")
	for stack in stacks:
		var parent_id=0
		for r in stack:
			var slot=deck.held.get(r.get_instance_id())
			if not slot or slot.parent_id!=parent_id:bad+=1
			parent_id=r.get_instance_id()
	var a=stacks[0]
	var b=stacks[1]
	var c=stacks[2]
	var d=stacks[3]
	var e=stacks[4]
	flow.wake_deck(a[1])
	ok(a[0].freeze and not a[1].freeze and not a[2].freeze,"middle hit only releases middle and top")
	flow.wake_deck(b[0])
	ok(not b[0].freeze and not b[1].freeze and not b[2].freeze,"base hit releases all three immediately")
	flow.wake_deck(c[2])
	ok(c[0].freeze and c[1].freeze and not c[2].freeze,"top hit leaves both supports")
	var top_y=d[2].global_position.y
	d[1].queue_free()
	await advance(2)
	ok(d[0].freeze and not d[2].freeze and not is_instance_valid(d[1]),"loss of middle support")
	ok(e[0].freeze and e[1].freeze and e[2].freeze,"independent stack unaffected")
	await advance(8)
	ok(d[2].global_position.y<top_y-.03,"unsupported top falls")
	s.remove_panel(floor)
	await advance(1)
	ok(deck.held.is_empty() and not e[2].freeze,"panel removal releases all levels")
	var free_chip=chip(Vector3(0,7.,7.))
	await advance(10)
	ok(not free_chip.freeze and free_chip.linear_velocity.y<-.5,"no rest in midair")
	print("FINAL ",checks," checks, failures ",bad)
	g.leave()
	g.free()
	for k in 6:await process_frame
	print("CLEAN ",get_node_count()," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(bad)
