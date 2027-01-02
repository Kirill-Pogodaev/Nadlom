extends SceneTree
var g
var s
var c
var checks=0
var bad=0
func _initialize():call_deferred("run")
func check(flag:bool,label:String):
	checks+=1
	if not flag:bad+=1
	print("CHECK ",label," ",flag)
func eye(p):
	c.global_position=s.hull.to_global(p)
	g.update_immersion()
	return g.underwater
func run():
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	g.quality=1
	g.fluid_quality=1
	g.fluid_threads=2
	g.fluid_particle_limit=320
	g.start(3)
	s=g.ship
	c=g.camera
	c.top_level=true
	var h=s.hold
	for j in 400:h.put(Vector3(2.+(j%8)*.26,-1.23+(j/80)*.245,2.50+((j/8)%10)*.254),Vector3.ZERO)
	var dry=Vector3(-3.,-.9,3.8)
	var wet=Vector3(3.,-.85,3.8)
	for way in 2:
		var start=dry if not way else wet
		var goal=wet if not way else dry
		eye(start)
		h.step_async(s,1./30.)
		g.toggle_sim_pause()
		check(h.task_id==-1 and eye(start)==bool(way),"pause entered and solver joined")
		check(eye(goal)!=bool(way),"immersion follows camera")
		g.toggle_sim_pause()
		check(eye(goal)!=bool(way),"no flash while awaiting solver")
		h.step_async(s,1./30.)
		h._apply_completed()
		check(eye(goal)!=bool(way) and not h.paused_index,"new reply and no index")
	s.x_min_hull=5.
	s.update_sea()
	check(eye(wet) and g.sea_boundary.mode==2 and h.sea_span.x==5.,"shortened hull restores sea")
	g.leave()
	g.free()
	for k in 6:await process_frame
	print("FINAL ",checks," checks, failures ",bad," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(bad)
