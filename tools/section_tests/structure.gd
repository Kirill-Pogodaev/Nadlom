extends SceneTree
# Direct local edits, then the ordinary support check. Same seed, order,
# locations and counts for both projects. Timing excludes checksums.
var g
var out
var bad=false
var modern=false
func _initialize():call_deferred("run")
func signature():
	var rows=[]
	for b in g.parts:rows.append([b.transform,b.get_meta("size"),b.get_meta("kind"),g.parts[b].size()])
	var props=[]
	for b in g.fracture.fixtures:props.append([b.transform,b.get_meta("size"),b.get_meta("kind")])
	var fallen=[]
	for r in g.scraps:
		if not is_instance_valid(r) or r.is_queued_for_deletion():continue
		fallen.append([r.transform,r.mass,r.linear_velocity,r.angular_velocity,r.get_meta("count",-1),r.get_meta("category","")])
	return hash([rows,props,g.ladders.size(),fallen,g.fracture.stats])
func event(level,k,label,targets):
	var f=g.fracture
	var before=g.parts.size()
	seed(8888+k*41+level)
	var t=Time.get_ticks_usec()
	for b in targets:
		if not is_instance_valid(b) or b.is_queued_for_deletion():continue
		if label=="foot" or label=="mount":
			f.drop_group([b],Vector3.DOWN,Vector3.ZERO,"section")
		else:
			f.cut(b,b.position,.18,Vector3.FORWARD)
	var m=Time.get_ticks_usec()
	var candidates=g.parts.size()
	g.collapse()
	var end=Time.get_ticks_usec()
	var checked=f.sections.checked_parts if modern else candidates
	var count=f.sections.checked_sections if modern else 1
	var state=signature()
	out.store_csv_line(PackedStringArray([level,k,label,before,g.parts.size(),f.fixtures.size(),g.scraps.size(),g.ladders.size(),m-t,end-m,candidates,checked,count,state]))
	out.flush()
	if k<=1 or label!="cut":print("PART ",level," ",k," ",label," parts ",before," -> ",g.parts.size()," affected ",checked," us ",end-m," hash ",state)
	if modern and f.sections.section.size()!=g.parts.size():bad=true
func run():
	modern=ResourceLoader.exists("res://support_sections.gd")
	out=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	out.store_line("map,i,event,before,after,props,scraps,ladders,edit_us,support_us,world,checked,sections,state")
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.quality=1
	g.pc_mode=false
	g.demo=true
	for level in [0,1,2,4,5]:
		g.start(level)
		var f=g.fracture
		var stock=[]
		for b in g.parts:
			if b.has_meta("panel") and not f.pier.has(b) and not f.deck.has(b) and b.get_meta("kind")!=6:stock.append(b)
		if stock.is_empty():stock=g.parts.keys()
		if modern:print("PARTITIONS ",level," groups ",f.sections.groups.size()," pending ",f.sections.changed.size())
		for i in 16:
			var first=stock[(53+i*127)%stock.size()]
			if i==12:
				event(level,i,"joint",[first,stock[(3+stock.size()/2)%stock.size()],stock[-1]])
			else:event(level,i,"cut",[first])
		if level==1:
			for id in 2:
				for p in f.pier:
					if f.pier[p]==id and p.position.y<1.:
						event(level,16+id,"foot",[p])
						break
		if not g.ladders.is_empty():
			var l=g.ladders[0]
			event(level,18,"mount",f.rails.get(l[0],[]).duplicate())
		var list=[]
		for obj in f.fixtures:
			if f.fixtures[obj].size()==1:
				list=f.fixtures[obj].duplicate()
				break
		if list:event(level,19,"mount",list)
		g.leave()
		for j in 4:await process_frame
	g.free()
	for j in 4:await process_frame
	print("DONE ",bad," orphan=",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	out.close()
	quit(1 if bad else 0)
