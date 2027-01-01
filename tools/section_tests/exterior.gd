extends SceneTree
# Check corners independently of the formula used by the renderer.
var checks=0
var failed=0
var rays=0
func check(ok:bool,what:String):
	checks+=1
	if not ok:
		if failed<5:printerr("FAIL ",what)
		failed+=1
func _initialize():call_deferred("run")
func rays_covered(e,eye:Vector3,walls:Array)->int:
	var count=0
	for d in e.details:
		check(is_instance_valid(d.node) and d.node.visible and d.node.cast_shadow==(e.ONLY if d.hidden else e.SHADOW),"detail state")
		if not d.hidden:continue
		count+=1
		var b:AABB=d.box
		for i in 8:
			var corner=b.get_endpoint(i)
			var dir=corner-eye
			var t=(signf(eye.z)*e.PLANE-eye.z)/dir.z
			var p=eye+dir*t
			var covered=false
			for wall:AABB in walls:
				if wall.has_point(p):
					covered=true
					break
			rays+=1
			check(t>0. and t<1. and covered,"a hidden corner has an unobstructed ray")
	check(count==e.hidden,"stale visibility count")
	return count
func run():
	var g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	g.quality=1
	g.start(3)
	var s=g.ship
	var d=s.draws
	var e=d.exterior
	var c=g.camera
	var start=c.global_transform
	var most=0
	var walls=e.blockers.values()
	for body in d.owners:
		for item in d.owners[body]:
			check(not item.original.visible and not item.original.is_transform_notification_enabled() and item.original.physics_interpolation_mode==Node.PHYSICS_INTERPOLATION_MODE_OFF,"park")
	for z in [-17.,-11.,-7.5,7.5,11.,17.]:
		for x in [-12.,-1.,6.,13.]:
			for y in [-.5,1.3,2.4]:
				var eye=Vector3(x,y,z)
				c.global_position=s.hull.to_global(eye)
				d._process(0.)
				d._process(0.)
				most=maxi(most,rays_covered(e,eye,walls))
				if e.hidden>0:
					# Every corner of the eye guard must also be covered.
					for j in 8:
						var p=AABB(eye-Vector3.ONE*.66,Vector3.ONE*1.32).get_endpoint(j)
						rays_covered(e,p,walls)
	check(most>0,"at least one covered detail")
	c.global_position=s.hull.to_global(Vector3(0.,1.4,1.))
	d._process(0.)
	check(e.hidden==0,"camera inside")
	c.global_transform=start
	d._process(0.)
	d._process(0.)
	var before=e.hidden
	check(before>0,"covered from pier")
	var mask=c.cull_mask
	c.cull_mask&=~1
	d._process(0.)
	check(e.hidden==0,"wall layer disabled")
	c.cull_mask=mask
	d._process(0.)
	check(e.hidden==before,"mask restored")
	c.projection=Camera3D.PROJECTION_ORTHOGONAL
	d._process(0.)
	check(e.hidden==0,"orthogonal projection")
	c.projection=Camera3D.PROJECTION_PERSPECTIVE
	d._process(0.)
	var near=c.near
	c.near=2.
	d._process(0.)
	check(e.hidden==0,"near plane")
	c.near=near
	d._process(0.)
	var old=e.blockers.size()
	seed(999)
	s.damage(s.hull.to_global(Vector3(1.25,1.28,5.095)),.18,Vector3.FORWARD,false)
	check(e.hidden==0 and old>e.blockers.size(),"cut immediately invalidates cover")
	d._process(0.)
	var after=rays_covered(e,s.hull.to_local(c.global_position),e.blockers.values())
	check(after<=before,"cut never increases occlusion")
	print("OCCLUSION max ",most," from pier ",before," after cut ",after," blockers ",old," -> ",e.blockers.size()," rays ",rays)
	g.leave()
	for i in 6:await process_frame
	g.start(0)
	var car=g.cars[0][0]
	check(car.has_meta(&"rigid_draw"),"car batched")
	if car.has_meta(&"rigid_draw"):
		var draws=car.get_meta(&"rigid_draw")
		var items=draws.owners[car].duplicate()
		var count=car.find_children("*","CollisionShape3D",true,false).size()
		g.fracture.damage_vehicle(car,car.position+Vector3.UP*15.,Vector3.RIGHT,1)
		check(not car.has_meta(&"rigid_draw") and not is_instance_valid(draws),"release batch")
		check(count>0 and car.find_children("*","CollisionShape3D",true,false).size()==count,"car collider intact")
		check(items.size()>0,"car has hidden originals")
		for item in items:
			check(item.original.visible and item.original.physics_interpolation_mode==item.source_interpolation and item.original.is_transform_notification_enabled()==item.source_notifications,"car originals restored")
		print("CAR restored ",items.size()," shapes ",count)
	g.leave()
	g.free()
	for i in 6:await process_frame
	check(get_node_count()==1 and Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)==0,"cleanup")
	print("DONE ",checks," checks, ",failed," failed")
	quit(1 if failed>0 else 0)
