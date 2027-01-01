extends RefCounted

# A plate is registered before its caller sets the final rotation, material and
# patch flag. Commit that batch at the next geometry query. Slots follow panel
# insertion order even across splits, so RNG and component tie breaks agree.
const ROW=7
var pending={}
var slots={}
var panels=[]
var bounds=PackedFloat32Array()
var cells={}
var wall_rows={}
var patches={}
var door_pose={}

# A single-component result certifies all untouched cells. Only edits record
# work. Cell coordinates, including border overlaps, use the same grown box
# as the exact search. Slot order is stable until compaction.
var certified_rows:=-1
var first_slot:=-1
var touched={}
var removed=PackedInt32Array()
var local_checks:=0
var full_checks:=0
var local_panels:=0

func _invalidate():
	certified_rows=-1
	first_slot=-1
	touched.clear()
	removed.clear()

func _certify():
	if first_slot<0:
		for b in slots:
			first_slot=slots[b]
			break
	certified_rows=panels.size()
	touched.clear()
	removed.clear()

func add(b):
	pending[b]=true

func _box(b)->AABB:
	var size:Vector3=b.get_meta(&"size")
	return (b.transform*AABB(-size*.5,size)).grow(.034)

func _erase_cells(f,box:AABB,index:int):
	for cell in f.keys(box):
		if certified_rows>=0:touched[cell]=true
		var bucket:Dictionary=cells[cell]
		bucket.erase(index)
		if bucket.is_empty():cells.erase(cell)

func remove(f,b):
	if pending.erase(b):return
	var index:int=slots.get(b,-1)
	if index<0:return
	# A glass panel at the start of the ordered traversal cannot carry
	# another panel. Let the original traversal choose a new root.
	if index==first_slot:_invalidate()
	elif index<certified_rows:removed.append(index)
	var box=_box(b)
	if door_pose.has(b):
		var size:Vector3=b.get_meta(&"size")
		box=(door_pose[b]*AABB(-size*.5,size)).grow(.034)
		door_pose.erase(b)
	_erase_cells(f,box,index)
	bounds[index*ROW+6]=-1.
	panels[index]=null
	slots.erase(b)
	wall_rows.erase(b)
	patches.erase(b)

func _write(f,b,index:int):
	var box=_box(b)
	var j=index*ROW
	for axis in 3:
		bounds[j+axis]=box.position[axis]
		bounds[j+3+axis]=box.end[axis]
	bounds[j+6]=1. if b.get_meta(&"kind")==6 else 0.
	for cell in f.keys(box):
		if certified_rows>=0:touched[cell]=true
		if not cells.has(cell):cells[cell]={}
		cells[cell][index]=true

func sync(ship):
	var f=ship.g.fracture
	# Compact in original order after extensive fragmentation. Do not retain
	# references to removed shapes, or let sparse rows accumulate indefinitely.
	if panels.size()>ship.panels.size()*1.5+64:
		_invalidate()
		panels.clear()
		slots.clear()
		bounds.clear()
		cells.clear()
		wall_rows.clear()
		patches.clear()
		door_pose.clear()
		pending=ship.panels.duplicate()
	for d in ship.interior.doors:
		var b=d.leaf
		if not is_instance_valid(b) or not ship.panels.has(b):continue
		if not door_pose.has(b):
			door_pose[b]=b.transform
		elif door_pose[b]!=b.transform:
			# The same slot has changed its old box. Recheck both sides at
			# the next damage event, never on a frame timer.
			_invalidate()
			var size:Vector3=b.get_meta(&"size")
			var old:AABB=door_pose[b]*AABB(-size*.5,size)
			_erase_cells(f,old.grow(.034),slots[b])
			_write(f,b,slots[b])
			door_pose[b]=b.transform
	if pending.is_empty():return
	bounds.resize((panels.size()+pending.size())*ROW)
	for b in pending:
		var index=panels.size()
		slots[b]=index
		panels.append(b)
		_write(f,b,index)
		if b.has_meta(&"flood_patch"):patches[b]=true
		if b.position.y<=2.3 and not door_pose.has(b):
			var row=PackedFloat32Array()
			ship.hold.body_box(row,b.transform,b.get_meta(&"size"))
			wall_rows[b]=row
	pending.clear()

func nearby(ship,at:Vector3,r:float)->Array:
	sync(ship)
	var candidates={}
	for cell in ship.g.fracture.keys(AABB(at,Vector3.ZERO).grow(r)):
		if cells.has(cell):candidates.merge(cells[cell])
	var ids=candidates.keys()
	ids.sort()
	var result=[]
	for index in ids:result.append(panels[index])
	return result

func _local_proof()->bool:
	if certified_rows<0:return false
	if touched.is_empty():return panels.size()==certified_rows and removed.is_empty()
	if removed.size()>64 or touched.size()>64:return false
	var neighbors={}
	for cell in touched:
		if cells.has(cell):neighbors.merge(cells[cell])
		if neighbors.size()>320:return false
	if neighbors.is_empty():return false
	var packet=PackedInt32Array([panels.size(),certified_rows,neighbors.size(),removed.size()])
	packet.append_array(PackedInt32Array(neighbors.keys()))
	packet.append_array(removed)
	if not ClassDB.class_call_static(&"SeverWater",&"panel_section",bounds,packet):return false
	local_checks+=1
	local_panels+=neighbors.size()
	_certify()
	return true

func components(ship)->Array:
	sync(ship)
	if slots.size()<2:
		_invalidate()
		return []
	if _local_proof():return []
	_invalidate()
	full_checks+=1
	var order:PackedInt32Array=ClassDB.class_call_static(&"SeverWater",&"panel_groups",bounds,panels.size())
	if order.is_empty():return ship.reference_components()
	if order[0]==1:
		_certify()
		return []
	var result=[]
	var group=[]
	for j in range(1,order.size()):
		var i=order[j]
		if i<0:
			group=[]
			result.append(group)
			i=~i
		group.append(panels[i])
	return result

func static_walls(ship)->PackedFloat32Array:
	sync(ship)
	var result=PackedFloat32Array()
	for b in wall_rows:result.append_array(wall_rows[b])
	return result
