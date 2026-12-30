extends SceneTree
var checks=0
var failures=0
var g
var s
func _initialize():call_deferred("run")
func check(v,note):
	checks+=1
	if not v:
		failures+=1
		print("FAIL ",note)
func compare(label):
	var idx=s.index
	var got=idx.components(s)
	var old=s.reference_components()
	var expected=[] if old.size()<2 else old
	check(got==expected,label+" components and DFS order")
	var walls=PackedFloat32Array()
	var leaves={}
	for entry in s.interior.doors:
		if is_instance_valid(entry.leaf):leaves[entry.leaf]=true
	for b in s.panels:
		if b.position.y<=2.3 and not leaves.has(b):s.hold.body_box(walls,b.transform,b.get_meta("size"))
	check(walls==idx.static_walls(s),label+" static wall packet")
	check(idx.slots.size()==s.panels.size(),label+" all active")
	print(label," groups ",old.size()," panels ",s.panels.size()," cells ",idx.cells.size())
func run():
	seed(1627)
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	g.start(3)
	s=g.ship
	compare("initial")
	var leaf=s.interior.doors[3].leaf
	leaf.position.z+=1.3
	compare("sliding door")
	var a=s.plate(Vector3(1.,11.,0.),Vector3.ONE,"ffffff")
	var b=s.plate(Vector3(2.,11.,0.),Vector3.ONE,"ffffff",6)
	var c=s.plate(Vector3(3.,11.,0.),Vector3.ONE,"ffffff")
	var d=s.plate(Vector3(4.,11.,0.),Vector3.ONE,"ffffff")
	d.rotation.x=.4
	compare("separate groups with glass")
	check(s.index.components(s).size()==3,"glass leaf")
	var outside=s.plate(Vector3(36.,5.,0.),Vector3.ONE,"ffffff")
	compare("out of range fallback")
	s.remove_panel(outside)
	for part in [a,b,c,d]:s.remove_panel(part)
	var cases=0
	for i in 36:
		var r=[.10,.44,1.9,3.8][i%4]
		var at=Vector3(randf_range(-22.,22.),randf_range(-1.6,4.2),randf_range(-5.,5.))
		var nearby=s.index.nearby(s,at,r)
		var prev=-1
		for p in nearby:
			if s.index.slots[p]<=prev:failures+=1
			prev=s.index.slots[p]
		for p in s.panels:
			var sz=p.get_meta("size")*.5
			var q=p.transform.affine_inverse()*at
			if q.distance_to(q.clamp(-sz,sz))<=r:
				check(nearby.has(p),"broad phase")
				cases+=1
	print("exact overlap cases ",cases)
	var h=s.hold
	for i in 22000:
		var j=(i*1877)%5700
		h.put(Vector3((j%150-74.5)*.239,-1.32+(i/5700)*.22,(j/150-18.5)*.236),Vector3.ZERO)
	h.step_async(s,1./30.)
	var ticket=h.task_id
	var ids=h.launch_ids.duplicate()
	s.damage(s.hull.to_global(Vector3(1.25,1.28,5.095)),.18,Vector3.FORWARD,false)
	s.refresh_portals()
	check(h.task_id==ticket and ticket!=-1 and h.launch_ids==ids,"pending worker left intact")
	check(h.walls_prepared and h.dirty,"snapshot ready")
	h._apply_completed()
	h.step_async(s,1./30.)
	h._apply_completed()
	check(h.state[54]==h.walls.size()/h.BOX and h.state[11]>=0 and not h.dirty,"new walls in next step")
	compare("worker and cut")
	var old_n=s.panels.size()
	for i in 3:
		s.damage(s.hull.to_global(Vector3(-9.+i*8.,-.55,4.98)),2.8,Vector3.FORWARD,true)
		s.refresh_portals()
	compare("repeated damage")
	check(s.panels.size()!=old_n and s.portals.any(func(p):return not p[4]),"openings")
	var tmp=[]
	for i in range(s.panels.size()/2+80):tmp.append(s.plate(Vector3(0.,13.,0.),Vector3.ONE,"ffffff"))
	s.index.sync(s)
	for p in tmp:s.remove_panel(p)
	compare("compaction")
	check(s.index.panels.size()==s.panels.size(),"no stale rows")
	s.patch(s.hull.to_global(Vector3(-9.,-.55,5.)),Vector3.BACK)
	s.refresh_portals()
	check(s.index.patches.size()==1,"patch indexed")
	compare("patch")
	g.debris_meter.freeze(g.scraps,g.fluid)
	print("DIAG ",g.debris_meter.lines[-1])
	check(g.debris_meter.lines[-1].contains("Разрушение ×4"),"damage telemetry")
	g.leave()
	g.free()
	for k in 6:await process_frame
	print("RESULT checks=",checks," failures=",failures," orphans=",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(failures)
