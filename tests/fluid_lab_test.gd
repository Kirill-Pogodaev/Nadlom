extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var lab=load("res://fluid_lab.tscn").instantiate()
	lab.fluid_spacing=.29
	root.add_child(lab)
	await process_frame
	var solver=lab.solver
	var starting=solver.total_mass()
	var count=solver.particles.size()
	print("START particles=",count," mass=",starting)
	assert(count>=80)
	var initial=[]
	for body in lab.bodies: initial.append(body.position)
	var timings=[]
	for frame in 120:
		await physics_frame
		if frame%30==0: timings.append(solver.measured_ms)
	assert(solver.particles.size()==count)
	assert(absf(solver.total_mass()-starting)<.001)
	for p in solver.particles:
		assert(p.position.is_finite() and p.velocity.is_finite())
		assert(p.position.x>=solver.tank_min.x and p.position.x<=solver.tank_max.x)
		assert(p.position.y>=solver.tank_min.y and p.position.y<=solver.tank_max.y)
		assert(p.position.z>=solver.tank_min.z and p.position.z<=solver.tank_max.z)
	for i in lab.bodies.size(): print("BODY ",i," start=",initial[i]," end=",lab.bodies[i].position," angle=",lab.bodies[i].rotation)
	print("SOLVER_MS ",timings," last=",solver.measured_ms)
	print("FLUID_LAB_PASS")
	quit()
