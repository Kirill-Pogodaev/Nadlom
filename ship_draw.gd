extends Node3D
# Visuals rigidly attached to the intact ship. Physics and topology always
# use the original CollisionShape3D panels. Never put a door in this list.
const PAINT=preload("res://ship_batch.gdshader")
const ANCHORED=preload("res://anchored.gdshader")
const FIXED=preload("res://surface.gdshader")
const SECTION=6.0 # in hull coordinates
var rest:Transform3D
var last_pose:Transform3D
var paint_by_source={}
var paints:Array[ShaderMaterial]=[]
var owners={}
var last_eye=Vector3.INF
var safe_motion2:=0.
var previous_scale:=0.
var cube:=BoxMesh.new()
var tubes={}
var sight=preload("res://water_view.gd").new()
var exterior

class Slot:
	var original:MeshInstance3D
	var pose:Transform3D
	var page:MultiMeshInstance3D
	var index:=-1
	var watch:=-1
	var cutoff:=0.0
	var tint:=Color.WHITE
	var source_interpolation:int
	var source_notifications:bool

	# The original stays in the hierarchy for collision lookup, damage,
	# texture anchors and detach. Only the MultiMesh is drawn while parked.
	func park():
		source_interpolation=original.physics_interpolation_mode
		source_notifications=original.is_transform_notification_enabled()
		original.hide()
		original.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		original.set_notify_transform(false)

	func reveal():
		original.set_notify_transform(source_notifications)
		original.physics_interpolation_mode=source_interpolation
		original.show()
		original.reset_physics_interpolation()

class Page extends MultiMeshInstance3D:
	var active:Array[Slot]=[]
	var hull_box:AABB
	var shadow_mode:int
	var tinted:=false

	func insert(item:Slot):
		item.index=active.size()
		active.append(item)
		multimesh.set_instance_transform(item.index,item.pose)
		if tinted:multimesh.set_instance_color(item.index,item.tint)

	func erase(item:Slot):
		var last:Slot=active.pop_back()
		if last!=item:
			last.index=item.index
			active[item.index]=last
			multimesh.set_instance_transform(last.index,last.pose)
			if tinted:multimesh.set_instance_color(last.index,last.tint)
		item.index=-1
		multimesh.visible_instance_count=active.size()

var ranged:Array[Slot]=[]

# Materials are shared across cells of one ship only. For an anchored
# surface all rigid instances have the same world-to-rest transform.
func batch_material(source:Material)->Material:
	if not source is ShaderMaterial:return source
	if paint_by_source.has(source):return paint_by_source[source]
	var m=ShaderMaterial.new()
	m.shader=PAINT
	for info in FIXED.get_shader_uniform_list():
		var v=source.get_shader_parameter(info.name)
		if v!=null:m.set_shader_parameter(info.name,v)
	m.set_shader_parameter(&"world_to_rest",Transform3D.IDENTITY)
	paint_by_source[source]=m
	paints.append(m)
	return m

func tube_for(src:CylinderMesh)->CylinderMesh:
	var k=[src.radial_segments,src.cap_top,src.cap_bottom]
	if not tubes.has(k):
		var unit=CylinderMesh.new()
		unit.radial_segments=src.radial_segments
		# Straight sides, flat material. Normals and UVs vary linearly on
		# each side. Only redundant subdivisions along the axis disappear.
		unit.rings=0
		unit.top_radius=.5
		unit.bottom_radius=.5
		unit.height=1.
		unit.cap_top=src.cap_top
		unit.cap_bottom=src.cap_bottom
		tubes[k]=unit
	return tubes[k]

# Car meshes also stay rigid up to their first damage. Keep the local
# coordinate frame, visibility limits, and collision shape owners intact.
func build_car(car:CharacterBody3D):
	car.add_child(self)
	car.set_meta(&"rigid_draw",self)
	build({car:true},[],null,null,true)

func build(panels:Dictionary,doors:Array,hold,sea,vehicle:=false):
	sight.hold=hold
	sight.sea=sea
	name="CarDraw" if vehicle else "HullDraw"
	rest=global_transform
	last_pose=rest
	var moving={}
	for door in doors:moving[door.leaf]=door
	var groups={}
	for body in panels:
		if not vehicle:sight.register_wall(body,moving.get(body,{}),ANCHORED)
		if moving.has(body):continue
		for n in body.get_children():
			if not n is MeshInstance3D or not n.visible or n.get_child_count()!=0:continue
			if n.visibility_range_begin!=0 or n.visibility_range_end_margin!=0:continue
			var mat=n.material_override
			if mat is ShaderMaterial:
				if vehicle or mat.shader!=ANCHORED or not n.has_meta(&"texture_anchor"):continue
			elif not mat is StandardMaterial3D or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var shape:Mesh
			var size:Vector3
			var src=n.mesh
			if src is BoxMesh:
				shape=cube
				size=src.size
			elif src is CylinderMesh and mat is StandardMaterial3D and src.top_radius==src.bottom_radius and src.top_radius>0.:
				shape=tube_for(src)
				size=Vector3(2.*src.top_radius,src.height,2.*src.top_radius)
			else:continue
			var t:Transform3D=n.transform if vehicle else body.transform*n.transform
			# Tubes are more expensive than boxes. Separate the two sides
			# and the decks so one pipe does not keep a whole bay visible.
			var cell=Vector3i(roundi(t.origin.x/SECTION),0,0)
			if vehicle:cell=Vector3i.ZERO
			elif src is CylinderMesh:
				cell=Vector3i(roundi(t.origin.x/4.),floori(t.origin.y/3.),roundi(t.origin.z/3.))
			var paint=mat.get_meta(&"instance_tint",mat)
			var key=[cell,paint,shape,n.layers,n.cast_shadow,paint!=mat]
			if not groups.has(key):groups[key]=[]
			groups[key].append([body,n,t.scaled_local(size)])
	for key in groups:
		var items:Array=groups[key]
		if items.size()<2:
			# Keep individual culling for a solitary cylinder, with the
			# same straight walls as its instanced counterparts.
			if key[2] is CylinderMesh:
				var n:MeshInstance3D=items[0][1]
				var src:CylinderMesh=n.mesh
				var single=src.duplicate()
				single.rings=0
				n.mesh=single
			continue
		var page=Page.new()
		var mm=MultiMesh.new()
		mm.mesh=key[2]
		mm.transform_format=MultiMesh.TRANSFORM_3D
		page.tinted=key[5]
		mm.use_colors=page.tinted
		mm.instance_count=items.size()
		page.multimesh=mm
		page.material_override=batch_material(key[1])
		page.layers=key[3]
		page.cast_shadow=key[4]
		page.shadow_mode=key[4]
		var base_box:AABB=mm.mesh.get_aabb()
		page.hull_box=items[0][2]*base_box
		if page.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON:sight.pages.append(page)
		for in_page in items:
			var body=in_page[0]
			var item=Slot.new()
			item.original=in_page[1]
			if page.tinted:item.tint=item.original.material_override.albedo_color.srgb_to_linear()
			item.pose=in_page[2]
			item.page=page
			page.hull_box=page.hull_box.merge(item.pose*base_box)
			if not owners.has(body):owners[body]=[]
			owners[body].append(item)
			var radius=item.original.visibility_range_end
			if radius>0.:
				item.cutoff=radius
				item.watch=ranged.size()
				ranged.append(item)
			else:page.insert(item)
			item.park()
		mm.visible_instance_count=page.active.size()
		add_child(page)
	if not vehicle:
		exterior=preload("res://hull_visibility.gd").new()
		exterior.build(panels,moving,sight.walls)
	_process(0.)

# Entries are appended by material, not by their original sibling index.
# A hidden compound proxy was never batched and must still detach as a unit.
func contains(body,primary)->bool:
	if owners.has(body):
		for item:Slot in owners[body]:
			if item.original==primary:return true
	return false

# A changed panel returns to ordinary nodes before its children, material
# or ownership are changed. Swap removal leaves no invisible dummy slots.
func restore(body):
	if exterior:exterior.forget(body)
	sight.forget(body)
	if not owners.has(body):return
	for item:Slot in owners[body]:
		if item.watch>=0:
			var tail:Slot=ranged.pop_back()
			if tail!=item:
				tail.watch=item.watch
				ranged[item.watch]=tail
		if item.index>=0:item.page.erase(item)
		item.reveal()
	owners.erase(body)

func _process(_dt):
	var t=global_transform
	if not paints.is_empty() and t!=last_pose:
		var delta=rest*t.affine_inverse()
		for mat in paints:mat.set_shader_parameter(&"world_to_rest",delta)
		last_pose=t
	var cam=get_viewport().get_camera_3d()
	if sight.hold:sight.update(cam,t)
	if not cam:
		if exterior:exterior._reset()
		return
	if ranged.is_empty() and not exterior:return
	var eye=t.affine_inverse()*cam.get_camera_transform().origin
	# Within this distance no detail can have crossed its cutoff (triangle
	# inequality). Slot removal only makes the bound more conservative.
	var unit=t.basis.x.length()
	if exterior:exterior.update(cam,eye,unit)
	if ranged.is_empty():return
	if is_equal_approx(unit,previous_scale) and (eye==last_eye or eye.distance_squared_to(last_eye)<safe_motion2):return
	last_eye=eye
	previous_scale=unit
	var gap:=INF
	for item:Slot in ranged:
		var delta=eye.distance_to(item.pose.origin)*unit-item.cutoff
		gap=minf(gap,absf(delta))
		var near=delta<0.
		if near and item.index<0:
			item.page.insert(item)
			item.page.multimesh.visible_instance_count=item.page.active.size()
		elif not near and item.index>=0:
			item.page.erase(item)
	var limit=maxf(0.,gap-.0001)/unit
	safe_motion2=limit*limit
