extends SceneTree
func _initialize(): call_deferred("run")

# Still-water test tank. Match hold.step()'s current camera and wave inputs.
class Tank:
	var hull:Node3D
	var panels={}
	var interior={"doors":[]}
	var g:Dictionary
	func wave_height(_x:float,_z:float)->float:return 0.

func run():
	var h=preload("res://hold.gd").new(4096,.32,3)
	h.state[45]=1.
	var hull=Node3D.new()
	root.add_child(hull)
	hull.scale=Vector3.ONE*1.8
	var player=Node3D.new()
	root.add_child(player)
	var pairs=[]
	var scene=Tank.new()
	scene.hull=hull
	scene.g={"player":player,"camera":null,"fluid":{"solver":{"floaters":pairs}}}
	for spec in [[Vector3(0,-.1,0),Vector3(6.,.2,4.)],[Vector3(3,1,0),Vector3(.1,6,4)],[Vector3(-3,1,0),Vector3(.1,6,4)],[Vector3(0,1,-2),Vector3(6,6,.1)],[Vector3(0,1,2),Vector3(6,6,.1)]]:
		var floor_body=StaticBody3D.new()
		root.add_child(floor_body)
		floor_body.position=spec[0]*1.8
		var box=CollisionShape3D.new()
		box.shape=BoxShape3D.new()
		box.shape.size=spec[1]*1.8
		floor_body.add_child(box)
		var wall=Node3D.new()
		hull.add_child(wall)
		wall.position=spec[0]
		wall.set_meta("size",spec[1])
		scene.panels[wall]=true
	for i in 17:
		for j in 5:
			for k in 11: h.put(Vector3(-2.58+i*.32,.15+j*.32,-1.6+k*.32),Vector3(.37,0,.18))
	for side in [-1,1]:
		var body=RigidBody3D.new()
		body.mass=180. if side<0 else 2100.
		var shape=CollisionShape3D.new()
		shape.shape=BoxShape3D.new()
		shape.shape.size=Vector3(1.26,.82,1.)
		body.add_child(shape)
		root.add_child(body)
		body.position=Vector3(side*2.,3.22,0)
		body.rotation.z=.16
		pairs.append({"body":body,"half":shape.shape.size*.5})
	for i in 240:
		if i%3==0: h.step(scene,.05)
		await physics_frame
		if i%60==59:
			for item in pairs: print(i," mass=",item.body.mass," p=",item.body.position," rot=",item.body.rotation)
	var light=pairs[0].body
	var heavy=pairs[1].body
	var ok=light.position.y>heavy.position.y+.4 and light.position.y<4. and light.rotation.is_finite() and absf(light.rotation.z-.16)>.01 and h.count==935
	print("FLOAT TEST ",ok)
	quit(0 if ok else 1)
