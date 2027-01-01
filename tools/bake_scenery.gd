extends SceneTree
# After GLB import run with godot --headless --path . -s res://tools/bake_scenery.gd
# Only static, opaque, vertex-coloured scenery without UVs or animation.
# The original model keeps the complete distant LOD chain and collision data.
const OUT="res://assets/ridge/tiles/"
func _initialize():
	if DirAccess.make_dir_recursive_absolute(OUT)!=OK:
		quit(1)
		return
	for p in [["mine","Forest",16.],["field","Field",32.]]:
		if not split(p[0],p[1],p[2]):
			push_error("Unsupported mesh "+p[1])
			quit(1)
			return
	quit()

func split(level:String,part:String,width:float)->bool:
	var source=load("res://assets/ridge/"+level+".glb").instantiate()
	var n=source.get_node(part)
	var base:ArrayMesh=n.mesh
	if base.get_surface_count()!=1 or base.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES or base.get_blend_shape_count()!=0:return false
	if n.get_child_count()!=0 or n.get_active_material(0).transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return false
	var a=base.surface_get_arrays(0)
	for i in range(4,Mesh.ARRAY_INDEX):
		if a[i]!=null:return false
	var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var colors:PackedColorArray=a[Mesh.ARRAY_COLOR]
	var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var tangents:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
	var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	if vertices.is_empty() or colors.size()!=vertices.size() or normals.size()!=vertices.size() or tangents.size()!=vertices.size()*4:return false
	var grid:Dictionary={}
	for i in range(0,indices.size(),3):
		var mid=(vertices[indices[i]]+vertices[indices[i+1]]+vertices[indices[i+2]])/3.
		var cell=Vector2i(floori(mid.x/width),floori(mid.z/width))
		if not grid.has(cell):grid[cell]=PackedInt32Array()
		for k in 3:grid[cell].append(indices[i+k])
	var root_node=Node3D.new()
	root_node.name=part+"Tiles"
	var total=0
	var used=0
	for key in grid:
		var old:PackedInt32Array=grid[key]
		var remap={}
		var v=PackedVector3Array()
		var c=PackedColorArray()
		var nr=PackedVector3Array()
		var tg=PackedFloat32Array()
		var ids=PackedInt32Array()
		for id in old:
			if not remap.has(id):
				remap[id]=v.size()
				v.append(vertices[id])
				c.append(colors[id])
				nr.append(normals[id])
				for k in 4:tg.append(tangents[id*4+k])
			ids.append(remap[id])
		var dst=[]
		dst.resize(Mesh.ARRAY_MAX)
		dst[Mesh.ARRAY_VERTEX]=v
		dst[Mesh.ARRAY_INDEX]=ids
		var shadow=ArrayMesh.new()
		shadow.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,dst)
		dst[Mesh.ARRAY_NORMAL]=nr
		dst[Mesh.ARRAY_COLOR]=c
		dst[Mesh.ARRAY_TANGENT]=tg
		var mesh=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,dst)
		mesh.shadow_mesh=shadow
		# Compare the actual stored geometry, not only the input data.
		var back=mesh.surface_get_arrays(0)
		if back[Mesh.ARRAY_VERTEX]!=v or back[Mesh.ARRAY_INDEX]!=ids:return false
		var child=MeshInstance3D.new()
		child.name="Tile_%d_%d"%[key.x,key.y]
		child.mesh=mesh
		root_node.add_child(child)
		child.owner=root_node
		total+=ids.size()
		used+=v.size()
	if total!=indices.size():return false
	root_node.set_meta(&"indices",total)
	root_node.set_meta(&"vertex_hash",hash(vertices))
	root_node.set_meta(&"index_hash",hash(indices))
	var scene=PackedScene.new()
	if scene.pack(root_node)!=OK or ResourceSaver.save(scene,OUT+level+".scn",ResourceSaver.FLAG_COMPRESS)!=OK:return false
	print(level," ",grid.size()," tiles, ",used," vertices from ",vertices.size(),", retained ",total/3," triangles")
	root_node.free()
	source.free()
	return true
