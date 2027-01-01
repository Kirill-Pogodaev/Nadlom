extends SceneTree
# Run after importing the source GLBs. Use -- rooms for rigid furniture.
# godot --headless --path . -s res://tools/bake_ship.gd
const MODELS=["ship_anchor","ship_container","ship_container_blue","ship_container_teal","ship_container_ochre","ship_funnel_cowl","ship_lifeboat","bookcase","armchair"]
const ROOMS=["kitchen_suite","wardrobe","dining_set","sideboard","floor_lamp"]
const TARGET="res://assets/ship_draw/"

func _initialize():
	if DirAccess.make_dir_recursive_absolute(TARGET)!=OK:
		quit(1)
		return
	for code in (ROOMS if "rooms" in OS.get_cmdline_user_args() else MODELS):
		if not bake(code):
			push_error("Unsupported fixture "+code+". Keep using its original GLB.")
			quit(1)
			return
	quit()

# The supported authoring scenes consist of rigid, unanimated sibling meshes.
# Parts with individual LOD chains stay independent at their original origins.
func bake(code:String)->bool:
	var source=load("res://assets/"+code+".glb").instantiate()
	var result=Node3D.new()
	result.name=source.name
	result.transform=source.transform
	var batches={}
	var n_lod=0
	for part in source.get_children():
		if not part is MeshInstance3D or part.get_child_count()!=0 or not part.visible or not part.scale.is_equal_approx(Vector3.ONE):return false
		var mesh=part.mesh
		if not mesh is ArrayMesh or mesh.get_surface_count()!=1 or mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES or mesh.get_blend_shape_count()!=0:return false
		var surface=RenderingServer.mesh_get_surface(mesh.get_rid(),0)
		var mat=part.get_active_material(0)
		if surface.is_empty() or not mat is StandardMaterial3D:return false
		var key=[mat,part.layers,part.cast_shadow,mesh.surface_get_format(0)]
		if mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
			key.append(part) # independent glass sorting and unchanged origin
		elif not surface.get("lods",[]).is_empty():
			key.append(part)
			n_lod+=1
		if not batches.has(key):batches[key]=[]
		batches[key].append(part)
	var total=0
	for key in batches:
		var pieces:Array=batches[key]
		var current:MeshInstance3D=pieces[0].duplicate()
		if pieces.size()>1:
			var st=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var vertices=0
			var indices=0
			for part in pieces:
				st.append_from(part.mesh,0,part.transform)
				vertices+=part.mesh.surface_get_array_len(0)
				indices+=part.mesh.surface_get_array_index_len(0)
			var merged=st.commit()
			if merged.surface_get_array_len(0)!=vertices or merged.surface_get_array_index_len(0)!=indices:return false
			merged.surface_set_material(0,key[0])
			# Keep the depth pass free of normal and tangent fetches.
			var arrays=merged.surface_get_arrays(0)
			var depth=[]
			depth.resize(Mesh.ARRAY_MAX)
			depth[Mesh.ARRAY_VERTEX]=arrays[Mesh.ARRAY_VERTEX]
			depth[Mesh.ARRAY_INDEX]=arrays[Mesh.ARRAY_INDEX]
			var proxy=ArrayMesh.new()
			proxy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,depth)
			merged.shadow_mesh=proxy
			current.mesh=merged
			current.transform=Transform3D.IDENTITY
		total+=current.mesh.surface_get_array_index_len(0)
		result.add_child(current)
		current.owner=result
	var scene=PackedScene.new()
	var path=TARGET+code+".scn"
	if scene.pack(result)!=OK or ResourceSaver.save(scene,path,ResourceSaver.FLAG_COMPRESS|ResourceSaver.FLAG_BUNDLE_RESOURCES)!=OK:return false
	print(code," ",source.get_child_count()," -> ",result.get_child_count()," surfaces, ",n_lod," LOD meshes, ",total/3," triangles")
	source.free()
	result.free()
	return true
