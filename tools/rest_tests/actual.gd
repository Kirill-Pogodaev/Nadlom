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
	g.quality=1
	g.fluid_quality=1
	g.fluid_threads=2
	g.fluid_hz=30
	g.fluid_particle_limit=320
	g.start(3)
	s=g.ship
	flow=g.fluid
	deck=flow.deck
	for j in 10:await physics_frame
	seed(2314)
	s.damage(s.hull.to_global(Vector3(0.,2.8,0.)),4.7,Vector3.ZERO,true)
	print("COUNT ",g.scraps.size()," panels ",s.panels.size())
	var ts=Time.get_ticks_usec()
	g.demo=false
	for i in 541:
		await physics_frame
		if i%120==60:
			var counts={}
			var slow=0
			for r in g.scraps:
				if not is_instance_valid(r):continue
				var name='active'
				if r.freeze:name='held'
				elif r.sleeping:name='sleep'
				elif r.linear_velocity.length()<.02 and r.angular_velocity.length()<.10:
					slow+=1
					var id=r.get_instance_id()
					name='no flow'
					if flow.slots.has(id):
						var a=flow.HEAD+flow.ROW*flow.slots[id]
						var d=flow.runtime
						if d[a+5]>.14:name='bulky'
						elif d[a+6]>.68:name='long'
						elif not r.has_meta('short_bend_box'):name='fixture'
						elif d[a+9]>0 or d[a+10]:name='locked'
						elif not r.get_contact_count():name='free'
						else:
							name='no up'
							var ds=PhysicsServer3D.body_get_direct_state(r.get_rid())
							for j in ds.get_contact_count():
								if ds.get_contact_local_normal(j).y<.965:continue
								var o=ds.get_contact_collider_object(j)
								if o is StaticBody3D:name='static'
								if o==s.hull:name='panel'
								if o is RigidBody3D:name='held base' if o.freeze else 'dynamic base'
				counts[name]=counts.get(name,0)+1
			print("AT ",i," time_us=",Time.get_ticks_usec()-ts," wet ",flow.snapshot()[1]," bodies ",g.scraps.size()," slow ",slow," ",counts)
			ts=Time.get_ticks_usec()
	g.leave()
	g.free()
	for k in 6:await process_frame
	print("CLEAN ",get_node_count()," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit()
