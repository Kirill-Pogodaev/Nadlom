extends RefCounted

# A page is a draw batch, not a physical proxy. Every slot has its own live
# Jolt body. Pages grow by adding siblings without evicting any fragment.
const SIZE=64
var mesh=MultiMesh.new()
var view=MultiMeshInstance3D.new()
var ids=PackedInt64Array()
var scales=PackedFloat32Array()
var slots={}
var parked
var awake=0

func _init(world:Node3D,geometry:Mesh,mat:Material,resting:Dictionary):
	parked=resting
	mesh.mesh=geometry
	mesh.transform_format=MultiMesh.TRANSFORM_3D
	mesh.instance_count=SIZE
	mesh.visible_instance_count=0
	mesh.physics_interpolation_quality=MultiMesh.INTERP_QUALITY_HIGH
	view.multimesh=mesh
	view.material_override=mat
	view.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_ON
	world.add_child(view)
	# Keep the draw batch in world space even if its parent is transformed.
	view.top_level=true
	view.global_transform=Transform3D.IDENTITY
	RenderingServer.multimesh_set_physics_interpolated(mesh.get_rid(),true)
	ids.resize(SIZE)
	scales.resize(1+SIZE*3)
	scales[0]=0.

func snap_body(i:int,r:RigidBody3D,reset:bool):
	var t=r.global_transform
	var base=1+3*i
	t.basis=t.basis.scaled_local(Vector3(scales[base],scales[base+1],scales[base+2]))
	mesh.set_instance_transform(i,t)
	if reset:mesh.reset_instance_physics_interpolation(i)

func add(r:RigidBody3D,size:Vector3):
	var i=slots.size()
	var id=r.get_instance_id()
	slots[id]=i
	ids[i]=id
	scales[0]=i+1
	scales[3*i+1]=size.x
	scales[3*i+2]=size.y
	scales[3*i+3]=size.z
	mesh.visible_instance_count=i+1
	snap_body(i,r,true)
	awake+=1
	r.sleeping_state_changed.connect(sleep_changed.bind(r),CONNECT_DEFERRED)
	r.tree_exiting.connect(remove.bind(r),CONNECT_ONE_SHOT)

func sleep_changed(r):
	if not is_instance_valid(r):return
	var id=r.get_instance_id()
	if not slots.has(id):return
	if r.sleeping and not parked.has(r):
		snap_body(slots[id],r,false)
		parked[r]=true
		awake-=1
	elif not r.sleeping and parked.erase(r):
		awake+=1
		snap_body(slots[id],r,false)

func remove(r:RigidBody3D):
	var id=r.get_instance_id()
	if not slots.has(id):return
	var i:int=slots[id]
	if not parked.erase(r):awake-=1
	slots.erase(id)
	var last=slots.size()
	scales[0]=last
	if last>i:
		ids[i]=ids[last]
		slots[ids[i]]=i
		for j in 3:scales[1+i*3+j]=scales[1+last*3+j]
		var moved=instance_from_id(ids[i])
		if is_instance_valid(moved):snap_body(i,moved,true)
	mesh.visible_instance_count=last

func draw():
	if awake>0:
		ClassDB.class_call_static(&"SeverWater",&"debris_draw",scales,ids,mesh.get_instance_id())
