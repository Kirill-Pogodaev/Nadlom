extends SceneTree
# Confirm the offline inputs, and compare the multiset of indexed triangles
# in source order inside each cell. No hash-only acceptance for geometry.
func _initialize():call_deferred("run")
func run():
	var failures=0
	for cfg in [["mine","Forest",16.],["field","Field",32.]]:
		var key=cfg[0]
		var src=load("res://assets/ridge/"+key+".glb").instantiate()
		var original=src.get_node(cfg[1])
		var group=load("res://assets/ridge/tiles/"+key+".scn").instantiate()
		var arrays=original.mesh.surface_get_arrays(0)
		var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var ids:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		var nc:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var c:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
		var grid={}
		var w:float=cfg[2]
		if hash(v)!=group.get_meta(&"vertex_hash") or hash(ids)!=group.get_meta(&"index_hash"):failures+=1
		for i in range(0,ids.size(),3):
			var p=(v[ids[i]]+v[ids[i+1]]+v[ids[i+2]])/3.
			var xy=Vector2i(floori(p.x/w),floori(p.z/w))
			if not grid.has(xy):grid[xy]=PackedInt32Array()
			for k in 3:grid[xy].append(ids[i+k])
		var total=0
		var deviation=0.
		for tile in group.get_children():
			var coords=tile.name.split("_")
			var xy=Vector2i(int(coords[1]),int(coords[2]))
			var cell=grid[xy]
			grid.erase(xy)
			var data=tile.mesh.surface_get_arrays(0)
			var s=tile.mesh.shadow_mesh.surface_get_arrays(0)
			if s[Mesh.ARRAY_VERTEX]!=data[Mesh.ARRAY_VERTEX] or s[Mesh.ARRAY_INDEX]!=data[Mesh.ARRAY_INDEX]:failures+=1
			var index:PackedInt32Array=data[Mesh.ARRAY_INDEX]
			var pos:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
			var norm:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
			var col:PackedColorArray=data[Mesh.ARRAY_COLOR]
			if index.size()!=cell.size() or tile.transform!=Transform3D.IDENTITY:failures+=1
			for i in index.size():
				var j=index[i]
				var k=cell[i]
				if pos[j]!=v[k] or col[j]!=c[k]:failures+=1
				deviation=maxf(deviation,norm[j].distance_to(nc[k]))
			total+=index.size()
		if not grid.is_empty() or total!=ids.size() or deviation>.0002:failures+=1
		print("TILES ",key," count ",group.get_child_count()," triangles ",total/3," max normal error ",deviation," failures ",failures)
		src.free()
		group.free()
	quit(1 if failures else 0)
