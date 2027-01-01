extends RefCounted

# Same 192 x 192 cells, triangle diagonal and world-space shader. An entire
# 768/1800 m plane used to enter the vertex stage even for one shoreline.
# Share a single smaller grid and let Godot cull by camera and occluders.
const ACROSS=8
const STEPS=192/ACROSS

static func build(label:String,span:float,amplitude:float,material:ShaderMaterial)->Node3D:
	var root=Node3D.new()
	root.name=label
	var tile=PlaneMesh.new()
	var width=span/ACROSS
	tile.size=Vector2(width,width)
	tile.subdivide_depth=STEPS-1
	tile.subdivide_width=STEPS-1
	var box=AABB(Vector3(-width*.5,-amplitude,-width*.5),Vector3(width,2.*amplitude,width))
	for z in ACROSS:
		for x in ACROSS:
			var piece=MeshInstance3D.new()
			piece.mesh=tile
			piece.custom_aabb=box
			piece.position=Vector3((x+.5)*width-span*.5,0.,(z+.5)*width-span*.5)
			piece.material_override=material
			piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(piece)
	return root
