extends RefCounted

var g
var title=""
var hint=""
var progress=0.
var complete=false
var failed=false
var goal=null
var ended=false
var elapsed=0.
var models={}
var slots=[]
var selected=0
var fire_name=""
var stats=""

# Near the original, very large AABB the renderer chooses its full mesh.
# Draw those same triangles in bounded tiles. Outside that band hand back
# to the original mesh, including its imported distance LOD chain.
var backdrop:MeshInstance3D
var tiles:Node3D
var nearby_bounds:AABB
var previous_eye:=Vector3.INF

func _init(game):
	g=game
	g.time_mode=0
	g.camera.far=215.
	g.get_world_3d().environment.fog_density=.006

func spawn(key,parent=null):
	if not models.has(key):
		models[key]=load("res://assets/ridge/"+key+".glb")
	var n=models[key].instantiate()
	(parent if parent else g.world).add_child(n)
	return n

func scenery(key):
	var n=spawn(key)
	for child in n.get_children():
		if child.name.begins_with("Solid"):
			var shape=child.mesh.create_trimesh_shape()
			shape.backface_collision=true
			var body=StaticBody3D.new()
			child.add_child(body)
			var col=CollisionShape3D.new()
			col.shape=shape
			body.add_child(col)
	if key in ["field","mine"]:_attach_scenery(n,key)
	return n

func _attach_scenery(root:Node3D,key:String):
	var path="res://assets/ridge/tiles/"+key+".scn"
	if not ResourceLoader.exists(path):return
	var original=root.get_node_or_null("Forest" if key=="mine" else "Field")
	if not original is MeshInstance3D or not original.visible:return
	var group=load(path).instantiate()
	if original.mesh.surface_get_array_index_len(0)!=group.get_meta(&"indices",-1):
		group.free()
		return
	var mat=original.get_active_material(0)
	for piece in group.get_children():
		piece.material_override=mat
		piece.cast_shadow=original.cast_shadow
		piece.layers=original.layers
	group.transform=original.transform
	group.hide()
	root.add_child(group)
	backdrop=original
	tiles=group
	nearby_bounds=backdrop.global_transform*backdrop.get_aabb()
	_update_scenery()

func _update_scenery():
	var eye=g.camera.global_position
	if eye==previous_eye:return
	previous_eye=eye
	var near=nearby_bounds.grow(5. if tiles.visible else 3.).has_point(eye)
	if tiles.visible==near:return
	tiles.visible=near
	backdrop.visible=not near

func fragment(piece,vel):
	var b=RigidBody3D.new()
	g.world.add_child(b)
	var aabb=piece.get_aabb()
	b.global_transform=piece.global_transform.translated_local(aabb.get_center())
	piece.reparent(b,true)
	g.shape(b,aabb.size.max(Vector3.ONE*.09)*.89)
	b.collision_layer=4
	b.collision_mask=1
	b.linear_velocity=vel
	b.angular_velocity=Vector3(randf_range(-4,4),randf_range(-5,5),randf_range(-4,4))
	b.create_tween().tween_interval(8.).finished.connect(b.queue_free)
	return b

func burst(p,r=1.):
	g.sound(6,p)
	g.flash(p,10*r)
	for j in 13:
		var d=Vector3(randf_range(-1.,1.),randf(),randf_range(-1.,1.))
		g.puff(p+d*r*.4,"ff8d25" if j<6 else "534739",r*randf_range(1.,2.8),d*r*3.,.46 if j<6 else 2.,j<6)

func tick(dt):
	if tiles:_update_scenery()
	elapsed+=dt
	g.hud.queue_redraw()

func select(i):
	selected=i

func on_fire():
	return true

func action():
	return ""

func interact():
	pass

func finish(win,message,detail=""):
	if ended:return
	ended=true
	complete=win
	failed=not win
	g.active=false
	g.page_id=-4
	g.world.process_mode=Node.PROCESS_MODE_DISABLED
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	g.clear_ui()
	g.center_menu()
	var bg=g.rect(-2000,-2000,5280,4720,"ffffff")
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://result.gdshader")
	bg.material=mat
	var c="79efbf" if win else "ff9161"
	var label=g.txt(130,201,g.MAPS[g.level].to_upper(),22,c)
	label.size.x=1020
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label=g.txt(130,238,message,51)
	label.size.x=1020
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label=g.txt(130,326,detail,22,"d2dbdf")
	label.size.x=1020
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	g.btn(342,412,286,"Заново",g.load_map.bind(g.level),true)
	g.btn(652,412,286,"Меню",g.leave)

func slot_rect(h,i):
	var scale=h.sc("belt")
	return Rect2(h.belt+Vector2(248+154*(i-slots.size()*.5),0)*scale,Vector2(148,68)*scale)

func slot_touch(h,p):
	for i in slots.size():
		if slot_rect(h,i).has_point(p):
			select(i)
			return true
	return false

func draw_extra_hud(h,info):
	if stats!="":
		h.panel(info+Vector2(0,69),Vector2(290,43),h.INK,11)
		h.caption(info+Vector2(145,90),stats,17,h.SUN)
	for i in slots.size():
		var r=slot_rect(h,i)
		h.panel(r.position,r.size,h.SUN if selected==i else h.INK,11)
		h.caption(r.get_center(),("[%d] "%(i+1) if g.pc_mode else "")+slots[i],int(15*h.sc("belt")),h.INK if selected==i else h.MILK)
	var act=action()
	if act!="":
		var p=Vector2(h.size.x*.5,h.size.y-145)
		h.panel(p-Vector2(155,22),Vector2(310,44),h.SUN,12)
		h.caption(p,("[E] " if g.pc_mode else "")+act,19,h.INK)
	if g.pc_mode:
		var text="[Esc] Пауза    [E] Действие"
		if g.level==8:text+="    [ЛКМ] Огонь"
		if g.level==9:text="[WASD] Руль и газ    [Пробел] Тормоз"
		h.panel(Vector2(h.size.x-376,30),Vector2(352,42),h.INK,12)
		h.caption(Vector2(h.size.x-200,51),text,16)

# Blender exports the three local edge vectors of every breakable rectangular panel.
# Retain the silhouette, but feed the same oriented BoxMesh to the sedan cutter.
var paint={}
func machine(key):
	var instance=spawn(key)
	var car=CharacterBody3D.new()
	g.world.add_child(car)
	car.collision_layer=16
	car.collision_mask=1
	car.set_meta("sectioned",true)
	for part in instance.get_children():
		part.reparent(car)
		var data=part.get_meta("extras",{})
		if data.has("edges"):
			var e=data.edges
			var x=Vector3(e[0],e[1],e[2])
			var y=Vector3(e[3],e[4],e[5])
			var z=Vector3(e[6],e[7],e[8])
			var box=BoxMesh.new()
			box.size=Vector3(x.length(),y.length(),z.length())
			part.mesh=box
			part.basis=Basis(x.normalized(),y.normalized(),z.normalized())
			if not paint.has(data.tint):
				var surface=StandardMaterial3D.new()
				surface.albedo_color=Color(data.tint)
				surface.metallic=.34
				surface.roughness=.55
				paint[data.tint]=surface
			part.material_override=paint[data.tint]
		if key in ["cedar","bison"]:
			var skin=ShaderMaterial.new()
			skin.shader=preload("res://patina.gdshader")
			skin.set_shader_parameter("baked",not data.has("edges"))
			skin.set_shader_parameter("patterned",key=="bison")
			skin.set_shader_parameter("pivot",part.position)
			skin.set_shader_parameter("panel_basis",part.basis)
			if data.has("edges"):skin.set_shader_parameter("paint_tone",Color(data.tint))
			part.material_override=skin
		var zone=String(part.name).get_slice("Panel",0)
		part.set_meta("vehicle_zone","glass" if zone=="Glass" else zone)
		g.fracture.panel_shape(car,part)
	instance.free()
	return car

func impact(car,point,normal,radius,break_all=false):
	var first=g.scraps.size()
	g.fracture.damage_vehicle(car,point,normal,3,break_all,radius)
	for i in range(first,g.scraps.size()):
		var b=g.scraps[i]
		b.set_meta("no_bend",true)
		b.linear_velocity+=point.direction_to(b.position)*randf_range(1.,4.)
		b.angular_velocity+=g.fracture.spin(5.)
