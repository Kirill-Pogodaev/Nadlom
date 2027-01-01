extends RefCounted

# A section is a work list, not a new physics body. Extra edges only decide
# what must be checked together. They never add a load-bearing connection.
var groups:Array[Dictionary]=[]
var section:Dictionary={}
var changed:Dictionary={}
var bridge:=-1
var ladders:Dictionary={}
# One supporting predecessor for each currently reachable member. A true
# value denotes direct ground contact or a special ladder/span decision.
# Losing an edge invalidates only the subtree whose proof used that edge.
var paths:Dictionary={}
var recheck:Dictionary={}
var serial:=0
var checked_parts:=0
var checked_sections:=0

func _tie(extra:Dictionary,nodes:Array):
	if nodes.size()<2:return
	var root=nodes[0]
	if not extra.has(root):extra[root]=[]
	for i in range(1,nodes.size()):
		var b=nodes[i]
		extra[root].append(b)
		if not extra.has(b):extra[b]=[]
		extra[b].append(root)

func build(g,f):
	groups.clear()
	section.clear()
	changed.clear()
	ladders.clear()
	bridge=-1
	serial=0
	var extra={}
	# One pier can drop a span on the far side. A ladder depends on the
	# nearest wall(s), even though rungs cannot hold the wall upright.
	var bridge_parts=f.pier.keys()+f.deck.keys()
	_tie(extra,bridge_parts)
	for l in g.ladders:_tie(extra,l[2]+f.rails.get(l[0],[]))
	var roots=[]
	paths.clear()
	recheck.clear()
	for b in g.parts:
		if not section.has(b):
			var id=groups.size()
			groups.append({})
			section[b]=id
			var todo=[b]
			while todo:
				var p=todo.pop_back()
				for n in g.parts[p]:
					if not section.has(n):
						section[n]=id
						todo.append(n)
				if extra.has(p):
					for n in extra[p]:
						if g.parts.has(n) and not section.has(n):
							section[n]=id
							todo.append(n)
		# Preserve original scene order for ties and multi-building events.
		groups[section[b]][b]=serial
		serial+=1
		if f.grounded(b):
			roots.append(b)
			paths[b]=true
	if bridge_parts:bridge=section.get(bridge_parts[0],-1)
	for l in g.ladders:
		for b in l[2]:
			if section.has(b):
				ladders[l[0]]=section[b]
				break
	# Keep any initially unsupported section pending until the first normal
	# collapse. Loading a level must not drop props or advance random state.
	f.flood(roots,paths)
	for b in g.parts:
		if not paths.has(b):_enqueue(b)

func _enqueue(b):
	var id=section[b]
	recheck[b]=groups[id][b]
	changed[id]=true

func replace(b,blocks:Array):
	var id=section.get(b,-1)
	if id<0:return
	for piece in blocks:
		section[piece]=id
		groups[id][piece]=serial
		serial+=1
		_enqueue(piece)

func forget(b,parts:Dictionary):
	var id=section.get(b,-1)
	if id<0:return
	changed[id]=true
	# Must run before unlink erases the physical adjacency list. The
	# existing graph also serves as a reverse index for the support tree.
	if paths.erase(b):
		var lost=[b]
		while lost:
			var parent=lost.pop_back()
			for child in parts[parent]:
				if is_same(paths.get(child),parent):
					paths.erase(child)
					_enqueue(child)
					lost.append(child)
	recheck.erase(b)
	groups[id].erase(b)
	section.erase(b)

func affected(g,f)->Dictionary:
	# Bridge and ladder tests have several simultaneous prerequisites.
	# Invalidate them as a unit, independent of the chosen support paths.
	if changed.has(bridge):
		for b in f.deck:
			paths.erase(b)
			_enqueue(b)
	for l in g.ladders:
		if not changed.has(ladders.get(l[0],-1)):continue
		for b in l[2]:
			if section.has(b):
				paths.erase(b)
				_enqueue(b)
	checked_parts=recheck.size()
	checked_sections=changed.size()
	var result=recheck
	recheck={}
	return result

func ordered(unsupported:Dictionary)->Dictionary:
	# Several updated groups can interleave by insertion order. Sort only
	# the unsupported nodes as the original flood would have seen them.
	if unsupported.size()<2:return unsupported
	var ids=unsupported.keys()
	ids.sort_custom(func(a,b):return unsupported[a]<unsupported[b])
	var result={}
	for b in ids:result[b]=true
	return result
