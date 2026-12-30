extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var game=load("res://main.gd").new()
	root.add_child(game)
	await process_frame
	game.start(3)
	assert(game.ship.panels.size()>100)
	var solver=game.fluid.solver
	game.fluid.splash(Vector3(4.,2.,4.),1.0)
	var added=solver.total_mass_added
	assert(solver.particles.size()>0)
	for frame in 60: await physics_frame
	assert(solver.total_mass_added>=added)
	assert(absf(solver.total_mass()-(solver.total_mass_added-solver.total_mass_removed))<.01)
	print("SHIP_FLUID_PASS count=",solver.particles.size()," solver_ms=",solver.measured_ms," panels=",game.ship.panels.size())
	quit()
