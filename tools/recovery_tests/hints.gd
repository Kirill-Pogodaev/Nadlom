extends SceneTree
# Compare the batched hint and unfiltered path on the exact same live contacts.
class AuditDeck:
	extends "res://deck_rest.gd"
	var rejected=0
	var single=0
	var fallback=0
	var errors=0
	func _candidate(flow,ship,j:int,up:Vector3,inv:Transform3D,panels:Dictionary)->Support:
		var at=flow.HEAD+flow.ROW*j+45
		var hint=flow.runtime[at]
		var fast=super._candidate(flow,ship,j,up,inv,panels)
		if hint==0.:
			fallback+=1
			return fast
		if hint<0.:rejected+=1
		else:single+=1
		flow.runtime[at]=0.
		var slow=super._candidate(flow,ship,j,up,inv,{})
		flow.runtime[at]=hint
		if (slow==null)!=(fast==null) or (slow and fast and (slow.parent_id!=fast.parent_id or slow.panel!=fast.panel or slow.side!=fast.side)):
			errors+=1
		return fast
func _initialize():call_deferred("run")
func run():
	var g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.quality=1
	g.fluid_threads=2
	g.start(3)
	var d=AuditDeck.new()
	d.enabled=true
	g.fluid.deck=d
	var s=g.ship
	for i in 300:
		if i in [20,36,54,170,201]:
			seed(104+i)
			s.damage(s.hull.to_global(Vector3((i%13)*.75-4.,2.,(i%3)*1.8-1.6)),4.6,Vector3.ZERO,true)
		if i==127:
			for k in 4300:
				s.hold.put(Vector3((k%30-14.5)*.24,-1.34+.23*(k/900),(k/30%30-14.5)*.24),Vector3.ZERO)
		await process_frame
	print("AUDIT rejects=",d.rejected," unique=",d.single," ambiguous=",d.fallback," mismatch=",d.errors," held=",d.held.size())
	var good=d.errors==0 and d.rejected>0 and d.single>0 and d.fallback>0
	g.leave()
	g.free()
	for k in 5:await process_frame
	print("FINAL ",int(not good)," failures orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(int(not good))
