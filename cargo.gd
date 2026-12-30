extends RefCounted

const YELLOW="efaa2d"
const OCHRE="b77522"
const LIGHT="ffd263"
const IRON="222e36"
const STEEL="838b90"
const RED="b53624"
const AXIS=-2.02

func build(ship):
	var g=ship.g
	var art=g.art
	# Pedestal and slewing ring. The cab sits beside the jib, facing the bow.
	var foot=ship.plate(Vector3(6.9,2.08,-1.65),Vector3(1.7,.16,1.64),IRON)
	for x in [-.71,.71]:
		for z in [-.67,.67]: art.round_part(foot,x,.102,z,.121,.07,STEEL)
	var base=drum(ship,Vector3(6.9,2.8,-1.65),1.03,1.28,OCHRE)
	for y in [-.55,.55]: art.round_part(base,0,y,0,1.23,.14,YELLOW)
	var ring=drum(ship,Vector3(6.9,3.55,-1.65),1.53,.22,IRON)
	art.round_part(ring,0,0,0,1.59,.065,STEEL)
	ship.plate(Vector3(6.72,3.79,-1.65),Vector3(2.2,.26,1.78),OCHRE)
	var ballast=ship.plate(Vector3(6.09,4.32,-1.65),Vector3(.88,.81,1.7),YELLOW)
	art.box(ballast,-.45,0,0,.03,.52,1.36,IRON)
	for i in 4: art.box(ballast,-.48,.117*i-.177,0,.073,.049,1.29,STEEL)
	for s in [-1,1]:
		for j in [-1,0,1]:
			art.box(ballast,j*.24,0,.857*s,.12,.58,.021,IRON).rotation.z=-.42
	var cab=ship.plate(Vector3(7.11,4.16,-1.14),Vector3(.99,.48,.72),YELLOW)
	art.box(cab,0,0,.376,.57,.084,.04,IRON)
	var windows=ship.plate(Vector3(7.11,4.84,-1.14),Vector3(.97,.88,.71),"254456")
	for x in [-.46,.46]:
		for z in [-.33,.33]: art.box(windows,x,0,z,.081,.9,.085,YELLOW)
	art.box(windows,-.04,0,.36,.04,.89,.036,STEEL)
	var roof=ship.plate(Vector3(7.13,5.34,-1.14),Vector3(1.15,.12,.82),YELLOW)
	art.round_part(roof,-.28,.09,0,.177,.083,IRON)
	art.round_part(roof,-.28,.197,0,.128,.145,"ffa631",0,5)
	jib(ship)
	# Keep a lane between the two aft stacks leading to the gap in the rail.
	crate(ship,Vector3(2.52,2.49,-1.57),.95,"a3693c")
	crate(ship,Vector3(3.59,2.49,-1.59),.95,"bb824a")
	crate(ship,Vector3(-9.65,2.49,-1.28),1.13,"b67745")
	crate(ship,Vector3(-9.65,3.47,-1.28),1.06,"9a6339")
	crate(ship,Vector3(-7.49,2.49,-1.28),1.13,"bf8b5a")
	for x in [-10.55,-7.56]:
		var barrel=drum(ship,Vector3(x,2.49,.18),.69,.98,RED if x< -9 else "287a81")
		art.round_part(barrel,0,0,0,.7,.27,"eadbb6")
		for y in [-.46,-.19,.19,.46]:
			art.round_part(barrel,0,y,0,.725,.046,IRON)
		art.round_part(barrel,.16,.5,.067,.123,.039,STEEL)

func drum(ship,p,d,h,color,axle=false):
	var b=ship.plate(p,Vector3(d,d,h) if axle else Vector3(d,h,d),color)
	b.get_child(0).hide()
	ship.g.art.round_part(b,0,0,0,d,h,color,1 if axle else 0)
	return b

# Girders and rigging run in vertical planes parallel to the keel.
func girder(ship,p,q,w,d,color):
	var v=q-p
	var b=ship.plate((p+q)*.5,Vector3(v.length(),w,d),color)
	b.rotation.z=atan2(v.y,v.x)
	return b

func jib(ship):
	var art=ship.g.art
	var hinge=Vector3(7.09,4.18,AXIS)
	var crown=Vector3(6.05,6.42,AXIS)
	var end=Vector3(11.42,7.36,AXIS)
	var direction=hinge.direction_to(end)
	var normal=Vector3(-direction.y,direction.x,0)
	var span=hinge.distance_to(end)
	var pivot=drum(ship,hinge,.55,.72,IRON,true)
	var winch=drum(ship,crown,.41,.72,OCHRE,true)
	var sheave=drum(ship,end,.53,.73,IRON,true)
	girder(ship,crown,Vector3(5.82,4.67,AXIS),.17,.35,YELLOW)
	girder(ship,crown,Vector3(6.98,4.23,AXIS),.17,.35,OCHRE)
	for s in [-1,1]:
		art.round_part(pivot,0,0,s*.369,.24,.046,STEEL,1)
		art.round_part(winch,0,0,s*.369,.21,.046,IRON,1)
		art.round_part(sheave,0,0,s*.377,.365,.053,YELLOW,1)
		art.round_part(sheave,0,0,s*.411,.14,.032,STEEL,1)
		var offset=Vector3(0,0,s*.229)
		girder(ship,crown+offset+Vector3.UP*.15,end+offset+Vector3.UP*.19,.043,.043,IRON)
		# Two spans per side. Each set of zigzag braces belongs to its lower chord.
		for i in 2:
			var p=hinge+direction*span*.5*i+offset
			var q=p+direction*span*.5
			girder(ship,p+normal*.22,q+normal*.22,.102,.107,LIGHT)
			var rail=girder(ship,p-normal*.22,q-normal*.22,.12,.107,YELLOW)
			var dx=span/8.
			for j in 4:
				var tie=art.box(rail,(j-1.5)*dx,.22,0,Vector2(dx,.44).length(),.064,.066,YELLOW)
				tie.rotation.z=atan2(.44,dx)*(1 if j%2==0 else -1)
	for i in 3:
		var link=ship.plate(hinge.lerp(end,.5*i),Vector3(.145,.535,.59),OCHRE)
		link.rotation.z=atan2(direction.y,direction.x)
	var hook_at=Vector3(end.x,4.79,AXIS)
	for s in [-1,1]:
		var offset=Vector3(.147*s,0,0)
		girder(ship,end+offset,hook_at+offset,.041,.041,IRON)
	var hook=ship.plate(hook_at,Vector3(.432,.48,.26),YELLOW)
	for s in [-1,1]: art.round_part(hook,0,.027,s*.135,.246,.033,IRON,1)
	art.round_part(hook,0,-.309,0,.146,.16,STEEL)
	var path=[Vector3(0,-.35,0),Vector3(-.14,-.47,0),Vector3(-.14,-.62,0),
		Vector3(0,-.73,0),Vector3(.14,-.66,0),Vector3(.185,-.516,0)]
	for i in path.size()-1: art.pipe(hook,path[i],path[i+1],.097,IRON)

func crate(ship,p,w,tint):
	var art=ship.g.art
	var b=ship.plate(p,Vector3(w,.98,.98),tint,1)
	for s in [-1,1]:
		art.box(b,s*(w*.5-.088),0,0,.103,1.,1.02,"784b2f",1)
		for y in [-.408,.408]: art.box(b,0,y,.503*s,w-.26,.097,.04,"d99e61",1)
		var brace=art.box(b,0,0,.503*s,Vector2(w-.31,.7).length(),.091,.04,"d99e61",1)
		brace.rotation.z=s*atan2(.7,w-.31)
