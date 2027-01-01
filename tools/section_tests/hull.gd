extends SceneTree
# Confirm that the graph proof never hides an island. Include partial-cell
# replacements, glass, doors, long spans and an actual cross-section cut.
var g
var s
var n=0
var bad=0
func _initialize():call_deferred("run")
func check(v,label):
	n+=1
	if not v:
		bad+=1
		printerr("FAIL ",label)
func compare(label):
	var idx=s.index
	var got=idx.components(s)
	var old=s.reference_components()
	check(got==([] if old.size()<2 else old),label)
	check(idx.slots.size()==s.panels.size(),label+" slots")
func run():
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.quality=1
	g.pc_mode=false
	g.demo=true
	g.start(3)
	s=g.ship
	var idx=s.index
	compare("initial")
	var once=idx.full_checks
	for i in 120:s.step(1./60.)
	check(idx.full_checks==once and idx.local_checks==0,"no topology polling")
	var door=s.interior.doors[3].leaf
	var original=door.transform
	door.position.z+=.52
	compare("door")
	door.transform=original
	compare("return door")
	seed(3185)
	for i in 32:
		var x=float(i%16)*1.23-9.42
		var point=s.hull.to_global(Vector3(x,1.28 if i<16 else .62,5.095))
		s.damage(point,.18,Vector3.FORWARD,false)
		compare("plate "+str(i))
	check(idx.local_checks>0,"local proofs")
	print("EDIT checks ",idx.local_checks," local, ",idx.full_checks," global. Average candidates ",idx.local_panels/maxi(1,idx.local_checks)," live ",s.panels.size())
	# Add a supported arm, two terminal glass tiles and a distant isolated solid.
	var above=s.plate(Vector3(0.,7.35,0.),Vector3(.4,11.3,.4),"ffffff")
	var roots=[]
	for j in 18:roots.append(s.plate(Vector3(.5+j,13.,0.),Vector3(1.,.4,.4),"ffffff"))
	compare("spanning chain")
	var glass=s.plate(Vector3(18.5,13.,0.),Vector3(1.,.4,.4),"ffffff",6)
	compare("glass")
	var end=s.plate(Vector3(19.5,13.,0.),Vector3(1.,.4,.4),"ffffff")
	compare("glass is not a support")
	check(s.reference_components().size()>=2,"end detached")
	s.remove_panel(end)
	s.remove_panel(glass)
	compare("chain restored")
	s.remove_panel(roots[11])
	compare("distant break")
	check(s.reference_components().size()>=2,"cut island")
	for j in roots.size():
		if j!=11:s.remove_panel(roots[j])
	s.remove_panel(above)
	compare("clean")
	var split=0
	for b in s.panels.keys():
		var box=idx._box(b)
		if box.position.x<3.08 and box.end.x>2.92:
			s.remove_panel(b)
			split+=1
	compare("whole cross section")
	var parts=s.reference_components().size()
	check(parts>1,"section split")
	s.release_islands()
	compare("after release")
	print("SPLIT ",split," removed, ",parts," groups, ",s.panels.size()," retained")
	g.leave()
	g.free()
	for k in 6:await process_frame
	print("CHECKS ",n," errors=",bad," orphans=",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(1 if bad else 0)
