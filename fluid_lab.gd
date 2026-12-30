extends Node3D
# Standalone water physics test. Run res://fluid_lab.tscn in Godot 4.8 Mobile.
var solver
var bodies=[]
@export var fluid_spacing=.20

func _ready():
	var environment=WorldEnvironment.new()
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color(.075,.11,.14)
	environment.environment=env
	add_child(environment)
	var lamp=DirectionalLight3D.new()
	lamp.rotation_degrees=Vector3(-50,-35,0)
	add_child(lamp)
	var camera=Camera3D.new()
	camera.position=Vector3(2.9,2.4,3.8)
	add_child(camera)
	camera.look_at(Vector3(0,.6,0))
	camera.current=true
	box(Vector3(0,-.1,0),Vector3(2.5,.2,1.9))
	for x in [-1.25,1.25]: box(Vector3(x,1,0),Vector3(.1,2.2,1.9))
	for z in [-.95,.95]: box(Vector3(0,1,z),Vector3(2.5,2.2,.1))
	solver=preload("res://fluid_solver.gd").new()
	solver.spacing=fluid_spacing
	solver.iterations=3
	solver.simulation_hz=30
	solver.max_particles=420
	solver.tank_min=Vector3(-1.19,.01,-.89)
	solver.tank_max=Vector3(1.19,1.95,.89)
	add_child(solver)
	solver.fill_box(Vector3(-.9,.15,-.6),Vector3(.9,.75,.6))
	for data in [[-0.7,1.],[0.,8.],[.7,28.]]:
		var body=RigidBody3D.new()
		body.name="Floater %s kg"%data[1]
		body.mass=data[1]
		body.linear_damp=1.5
		body.angular_damp=2.
		body.position=Vector3(data[0],.85,0.)
		add_child(body)
		var shape=CollisionShape3D.new()
		var box_shape=BoxShape3D.new()
		box_shape.size=Vector3(.32,.28,.32)
		shape.shape=box_shape
		body.add_child(shape)
		var visual=MeshInstance3D.new()
		var cube=BoxMesh.new()
		cube.size=box_shape.size
		visual.mesh=cube
		var color=StandardMaterial3D.new()
		color.albedo_color=Color(.8,.38,.16) if data[1]<10. else Color(.36,.44,.49)
		visual.material_override=color
		body.add_child(visual)
		solver.register_floater(body,box_shape.size)
		bodies.append(body)

func box(position:Vector3,size:Vector3):
	var wall=StaticBody3D.new()
	wall.position=position
	add_child(wall)
	var collider=CollisionShape3D.new()
	var shape=BoxShape3D.new()
	shape.size=size
	collider.shape=shape
	wall.add_child(collider)
	var view=MeshInstance3D.new()
	var cube=BoxMesh.new()
	cube.size=size
	view.mesh=cube
	var material=StandardMaterial3D.new()
	material.albedo_color=Color(.23,.27,.3)
	view.material_override=material
	wall.add_child(view)
