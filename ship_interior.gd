extends RefCounted

# All coordinates are in the ship's unscaled rest frame. The parent hull
# carries these floors, doors and lamps when the vessel lists or sinks.
const PALE="d3d5c9"
const HULL="315a63"
const STEEL="667b7f"
const DARK="222e36"
const OCHRE="efa737"
const CREAM="f1e7c9"
const WOOD="8c563b"
const BLUE="3c7982"
const RED="bc4631"
const GLOW="ffd49d"
var ship
var art
var doors=[]
var ladders=[]
var lamps=[]

func build(vessel):
	ship=vessel
	art=ship.g.art
	decks()
	bulkheads()
	shafts()
	crew_quarters()
	galley()
	engine_room()
	workshop()
	stores()
	forecastle()
	corridor_trim()
	lighting()
	return self

func plate(p,s,c,k=0):
	return ship.plate(p,s,c,k)

func detail(parent,p,s,c,k=0):
	return art.box(parent,p.x,p.y,p.z,s.x,s.y,s.z,c,k)

func decks():
	# The inner face of the keel is the lower floor. The middle deck follows
	# the same stations as the sloping skin across the full 75.6 m cargo ship!
	for x in range(-22,22,2):
		var count=ship.sections(x)
		for j in count:
			var w=2./count
			var cx=x+w*(j+.5)
			var span=ship.beam(cx)-.025
			var edge=.78 if x in [-10,0] else 0.
			for side in ([-1,1] if edge>0 else [0]):
				var z=side*(edge+span)*.5
				var panel=plate(Vector3(cx,.31,z),Vector3(w,.14,span-edge if side else 2.*span),HULL)
				if count==1 and side>=0:
					detail(panel,Vector3(0,.076,1.44-z),Vector3(1.96,.012,.042),OCHRE)
					for xx in [-.91,.91]: detail(panel,Vector3(xx,.073,0),Vector3(.02,.01,panel.get_meta("size").z-.02),STEEL)

func bulkheads():
	for tier in 2:
		var floor_y=[-1.395,.38][tier]
		var ceiling=[.24,1.8][tier]
		var height=ceiling-floor_y
		var y=(floor_y+ceiling)*.5
		for x in [-10.,-6.,-2.,2.,6.,10.]:
			# Full-width bulkheads spanning port-to-starboard; tucked slightly inside the rounded bilge on tier 0!
			var bw=5.42 if tier==0 else 5.76
			var bz=-1.87 if tier==0 else -2.04
			var fw=2.54 if tier==0 else 2.88
			var fz=3.31 if tier==0 else 3.48
			var back=plate(Vector3(x,y,bz),Vector3(.14,height,bw),PALE)
			var front=plate(Vector3(x,y,fz),Vector3(.14,height,fw),PALE)
			for host in [back,front]:
				var length=host.get_meta("size").z
				for f in [-1,1]:
					detail(host,Vector3(f*.073,-height*.41,0),Vector3(.012,.13,length),HULL)
					detail(host,Vector3(f*.073,height*.34,0),Vector3(.012,.046,length),OCHRE)
			var open_z=2.65 if x==10. else 2.78
			var leaf=plate(Vector3(x+.15,y,open_z),Vector3(.114,height-.02,1.27),BLUE)
			for face in [-1,1]:
				detail(leaf,Vector3(face*.064,.23,0),Vector3(.02,.38,.46),DARK)
				detail(leaf,Vector3(face*.078,.23,0),Vector3(.012,.31,.38),"76acb6")
				for zz in [-.565,.565]: detail(leaf,Vector3(face*.063,0,zz),Vector3(.018,height-.12,.035),STEEL)
				var ring=ship.torus(leaf,Vector3(.109*face,-.16,-.29),.135,.018,OCHRE)
				ring.rotation.z=PI*.5
				for angle in [0.,PI*.5]: art.round_part(leaf,.109*face,-.16,-.29,.025,.26,OCHRE).rotation.x=angle
			var entry={"leaf":leaf,"x":x+.15,"y":y,"tier":tier,"open":true,"closed_z":1.44,"open_z":open_z}
			doors.append(entry)
		# The end compartments follow the hull. The five middle bays have
		# a separate cabin and a clear opening beside each ladder.
		for center in [-8.,-4.,0.,4.,8.]:
			var gap=center
			if center==-8.: gap=-9.
			if center==0.: gap=1.
			for ends in [[center-1.93,gap-.64],[gap+.64,center+1.93]]:
				var length=ends[1]-ends[0]
				var wall=plate(Vector3((ends[0]+ends[1])*.5,y,.71),Vector3(length,height,.13),PALE)
				detail(wall,Vector3(0,-height*.4,.068),Vector3(length,.18,.014),HULL)
				if length>1.:
					var names=["КАЮТА 1","КАЮТА 2","МОТОРНАЯ" if tier==0 else "КАМБУЗ","МАСТЕРСКАЯ","ТРЮМ"]
					detail(wall,Vector3(0,.19,.074),Vector3(.96,.23,.02),DARK)
					art.sign_text(wall,0,.19,.092,names[int((center+8)/4)],.113)

func shafts():
	for x in [-9.,1.]:
		# The upper deck has the same 2 x 1.3 m opening as the main deck.
		# No solid panel spans this shaft, so both internal floors can be reached.
		var lower=Vector3(x,-1.37,.05)
		var middle=Vector3(x,.39,.05)
		var upper=Vector3(x,2.02,.05)
		ladders.append({"base":lower,"top":middle,"x":x,"tier":0})
		ladders.append({"base":middle,"top":upper,"x":x,"tier":1})
		for xx in [-.43,.43]:
			var rail=plate(Vector3(x+xx,.47,-.48),Vector3(.055,3.73,.068),OCHRE)
			detail(rail,Vector3(0,1.57,0),Vector3(.13,.11,.12),DARK)
		for i in 13:
			var rung=plate(Vector3(x,-1.17+i*.285,-.48),Vector3(.84,.045,.086),STEEL)
			if i%3==0: detail(rung,Vector3(0,.03,.02),Vector3(.78,.018,.062),OCHRE)
		for y in [-1.38,.39,2.02]:
			for xx in [-.70,.70]:
				var outline=plate(Vector3(x+xx,y,.0),Vector3(.045,.07,1.48),OCHRE)
				outline.get_child(0).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func berth(x,y,z):
	var frame=plate(Vector3(x,y+.25,z),Vector3(1.58,.50,.79),WOOD,1)
	detail(frame,Vector3(0,.30,0),Vector3(1.48,.10,.73),"637e79",3)
	detail(frame,Vector3(-.50,.40,0),Vector3(.33,.10,.69),CREAM,3)
	for dx in [-.36,.36]:
		detail(frame,Vector3(dx,0,.398),Vector3(.69,.29,.023),"ae7649",1)
		detail(frame,Vector3(dx,.06,.43),Vector3(.15,.04,.045),DARK)
	return frame

func crew_quarters():
	for tier in 2:
		var y=[.38,-1.395][tier]
		var top_y=[1.8,.24][tier]
		var h=top_y-y
		for ox in [-8.,-4.]:
			# 4 beds per cabin: two double-decker bunk beds along the back wall
			# flanking the centered real porthole window.
			for side in [-1.,1.]:
				var bx=ox+side*1.12
				var bunk=berth(bx,y,-2.90)
				if h>1.35:
					for cx in [-.74,.74]:
						for cz in [-.35,.35]:
							detail(bunk,Vector3(cx,.44,cz),Vector3(.05,.88,.05),STEEL)
					detail(bunk,Vector3(0,.72,0),Vector3(1.56,.06,.78),WOOD,1)
					detail(bunk,Vector3(0,.79,0),Vector3(1.46,.08,.71),"597570",3)
					detail(bunk,Vector3(-.49*side,.86,0),Vector3(.31,.07,.65),CREAM,3)
					detail(bunk,Vector3(.32*side,.84,0),Vector3(.76,.04,.69),"8f4b39" if tier==0 else "416575",3)
					detail(bunk,Vector3(0,.87,.38),Vector3(1.52,.04,.04),STEEL)
					detail(bunk,Vector3(-.22*side,.96,.38),Vector3(.82,.03,.03),STEEL)
					for rx in [.50,.72]:
						detail(bunk,Vector3(rx*-side,.36,.40),Vector3(.03,.92,.03),OCHRE)
					for ry in [.18,.38,.58,.76]:
						detail(bunk,Vector3(.61*-side,ry,.40),Vector3(.22,.025,.03),STEEL)
				detail(bunk,Vector3(.28*side,.355,0),Vector3(.82,.035,.70),"4e6f7a" if tier==0 else "9c563d",3)
				# Side rug next to each bunk.
				detail(bunk,Vector3(0,-.24,.72),Vector3(1.20,.015,.54),"7a4c3b" if side<0. else "3d5d63",3)
			# Large locker pushed cleanly to the far right edge of the cabin.
			var locker=plate(Vector3(ox+1.62,y+.50,-.38),Vector3(.50,1.00,.62),STEEL)
			for yy in [-.22,.22]: detail(locker,Vector3(-.26,yy,0),Vector3(.025,.36,.52),BLUE)
			detail(locker,Vector3(-.274,.03,-.17),Vector3(.04,.17,.05),OCHRE)
			for j in 3: detail(locker,Vector3(-.265,.30-j*.04,0),Vector3(.012,.015,.38),DARK)
			# Wooden crew chest pushed cleanly against the right bulkhead (clear of bunk and locker).
			var chest=plate(Vector3(ox+1.56,y+.22,-1.56),Vector3(.54,.44,.88),WOOD,1)
			detail(chest,Vector3(0,.235,0),Vector3(.58,.04,.92),"a46c44",1)
			for cz in [-.32,.32]: detail(chest,Vector3(-.28,0,cz),Vector3(.03,.42,.05),DARK)
			detail(chest,Vector3(-.29,.08,0),Vector3(.03,.08,.12),OCHRE)
			# Wall shelf on right bulkhead above the chest (never touches bunks!).
			detail(chest,Vector3(.16,.68,0),Vector3(.22,.04,.86),WOOD,1)
			for b in 4:
				detail(chest,Vector3(.16,.76,-.24+b*.15),Vector3(.14,.12+(b%2)*.03,.09),[RED,BLUE,OCHRE,CREAM][b])
			# Study desk + stool + glowing lamp + logbook against the left bulkhead.
			var desk=plate(Vector3(ox-1.62,y+.36,-1.68),Vector3(.50,.72,.92),WOOD,1)
			detail(desk,Vector3(0,.375,0),Vector3(.54,.04,.96),"b0784e",1)
			for dz in [-.40,.40]: detail(desk,Vector3(0,-.04,dz),Vector3(.46,.64,.04),DARK)
			detail(desk,Vector3(-.10,.49,-.22),Vector3(.07,.20,.07),DARK)
			detail(desk,Vector3(-.10,.60,-.22),Vector3(.16,.09,.16),GLOW,5)
			detail(desk,Vector3(.06,.41,.10),Vector3(.18,.03,.24),CREAM)
			detail(desk,Vector3(.04,.43,-.06),Vector3(.06,.07,.06),RED)
			var stool=plate(Vector3(ox-1.10,y+.18,-1.68),Vector3(.34,.36,.34),DARK)
			detail(stool,Vector3(0,.19,0),Vector3(.38,.05,.38),BLUE)
			# Small crew table + rug in the open room center (clear of shaft at x=-9 in bay 1).
			var tx=ox+.32 if ox<-6. else ox-.05
			var ctable=plate(Vector3(tx,y+.22,-1.32),Vector3(.82,.44,.54),WOOD,1)
			detail(ctable,Vector3(0,.235,0),Vector3(.88,.04,.60),"be8b56",1)
			detail(ctable,Vector3(0,-.21,0),Vector3(1.18,.015,.92),"543f38",3)
			art.round_part(ctable,-.18,.265,-.08,.18,.02,CREAM)
			art.round_part(ctable,.16,.285,.08,.07,.07,OCHRE)
			# Cleanly placed Blender furniture inside the wider cargo-ship cabins (strictly clear of bunks & ladder shaft!).
			var cab_book=plate(Vector3(ox+1.50,y+.62,-4.42),Vector3(.88,1.24,.28),WOOD,1)
			cab_book.get_child(0).hide()
			ship.attach_fixture(cab_book,"bookcase",Vector3(0.,-.62,0.),PI,Vector3(.54,.54,.54))
			var cab_chair=plate(Vector3(ox-.92,y+.28,-4.28),Vector3(.55,.56,.52),WOOD,1)
			cab_chair.get_child(0).hide()
			ship.attach_fixture(cab_chair,"armchair",Vector3(0.,-.28,0.),PI,Vector3(.62,.62,.62))
			if ox>-6.:
				detail(desk,Vector3(.10,.70,.46),Vector3(.03,.34,.28),DARK)
				detail(desk,Vector3(.12,.70,.46),Vector3(.02,.28,.22),"9ec4cf",5)

func galley():
	var y=.38
	for x in [-.86,.66,3.53]:
		var cupboard=plate(Vector3(x,y+.406,-2.71),Vector3(1.36,.81,.82),CREAM)
		detail(cupboard,Vector3(0,.43,0),Vector3(1.40,.065,.88),STEEL)
		for dx in [-.30,.30]:
			detail(cupboard,Vector3(dx,0,.426),Vector3(.54,.65,.025),"ad8e64")
			detail(cupboard,Vector3(dx+.21,.06,.454),Vector3(.035,.13,.025),DARK)
		# Upper wall cabinets above galley counters.
		if x<2.:
			detail(cupboard,Vector3(0,.88,-.20),Vector3(1.34,.36,.40),CREAM)
			for dx in [-.32,.32]:
				detail(cupboard,Vector3(dx,.88,.01),Vector3(.58,.30,.02),BLUE)
	# Countertop microwave, coffee machine and sink basin.
	var hob=plate(Vector3(.66,y+.89,-2.71),Vector3(.74,.035,.61),DARK)
	for x in [-.20,.20]:
		for z in [-.15,.15]: art.round_part(hob,x,.037,z,.22,.025,STEEL)
	# Pot and frying pan on stove + overhead steel extractor hood.
	art.round_part(hob,-.20,.11,-.15,.19,.13,STEEL)
	art.round_part(hob,-.20,.18,-.15,.20,.02,DARK)
	art.round_part(hob,.20,.065,.15,.22,.045,DARK)
	detail(hob,Vector3(.38,.065,.15),Vector3(.22,.025,.035),DARK)
	detail(hob,Vector3(0,.70,-.08),Vector3(.92,.18,.68),STEEL)
	detail(hob,Vector3(0,.82,-.20),Vector3(.34,.18,.34),DARK)
	# Tall refrigerator at galley corner.
	var fridge=plate(Vector3(-1.66,y+.62,-2.71),Vector3(.58,1.24,.74),CREAM)
	detail(fridge,Vector3(0,.28,.39),Vector3(.54,.54,.03),"dfe4df")
	detail(fridge,Vector3(0,-.30,.39),Vector3(.54,.52,.03),"dfe4df")
	detail(fridge,Vector3(.21,.16,.42),Vector3(.03,.24,.03),STEEL)
	detail(fridge,Vector3(.21,-.18,.42),Vector3(.03,.24,.03),STEEL)
	var table=plate(Vector3(-.67,y+.22,-1.49),Vector3(1.17,.44,.61),WOOD,1)
	detail(table,Vector3(0,.235,0),Vector3(1.24,.04,.7),"be8b56",1)
	# Plates, cups and food tray on the galley table.
	for px in [-.34,.32]:
		art.round_part(table,px,.265,-.08,.22,.02,CREAM)
		art.round_part(table,px+.16,.285,.08,.07,.07,RED if px<0 else BLUE)
	detail(table,Vector3(0,.265,.12),Vector3(.34,.025,.24),STEEL)
	for x in [-1.3,-.05]:
		var seat=plate(Vector3(x,y+.155,-.84),Vector3(.45,.31,.43),BLUE)
		detail(seat,Vector3(0,.18,-.21),Vector3(.45,.31,.05),BLUE)
	# Food crate and trash bin.
	var bin=plate(Vector3(1.56,y+.23,-2.78),Vector3(.34,.46,.34),DARK)
	detail(bin,Vector3(0,.24,0),Vector3(.36,.04,.36),STEEL)

func engine_room():
	var y=-1.395
	for x in [-.96,.86,3.65]:
		var motor=plate(Vector3(x,y+.44,-1.85),Vector3(1.52,.88,1.14),DARK)
		for i in 5: detail(motor,Vector3(-.62+i*.31,.31,.60),Vector3(.105,.57,.07),STEEL)
		for z in [-.36,.36]:
			art.round_part(motor,0,.52,z,.29,.16,OCHRE)
			art.round_part(motor,.41,.53,z,.13,.11,BLUE)
		# Tall vertical exhaust stack rising toward ceiling + coolant pipes.
		art.round_part(motor,-.38,.86,-.28,.18,.82,STEEL)
		art.round_part(motor,-.38,1.02,-.28,.22,.08,RED)
		art.round_part(motor,.52,.66,-.34,.11,.52,BLUE)
		# Hazard stripe strip on motor base.
		detail(motor,Vector3(0,-.36,.58),Vector3(1.50,.08,.02),OCHRE)
		detail(motor,Vector3(0,-.36,-.58),Vector3(1.50,.08,.02),OCHRE)
	# Cylindrical coolant boiler tank + valves.
	var tank=plate(Vector3(-1.46,y+.55,-3.12),Vector3(.68,1.10,.68),BLUE)
	tank.get_child(0).hide()
	art.round_part(tank,0,0,0,.64,1.08,BLUE)
	for by in [-.32,.32]: art.round_part(tank,0,by,0,.68,.06,DARK)
	art.round_part(tank,0,.22,.35,.16,.04,CREAM,1)
	art.round_part(tank,0,.22,.37,.12,.02,"39c47e",1,5)
	var exhaust=plate(Vector3(0.,y+1.15,-3.40),Vector3(3.82,.18,.18),STEEL)
	for x in [-1.5,0.,1.5]:
		var valve=art.round_part(exhaust,x,0,.10,.34,.055,RED,1)
		valve.rotation.x=PI*.5
		art.round_part(exhaust,x+.55,0,.10,.15,.04,CREAM,1)
		art.round_part(exhaust,x+.55,0,.12,.11,.02,GLOW,1,5)
	# Safety floor grating strip along the engine walkway.
	detail(exhaust,Vector3(0,-1.135,2.55),Vector3(3.6,.018,.52),STEEL)
	for i in 12:
		detail(exhaust,Vector3(-1.65+i*.30,-1.123,2.55),Vector3(.03,.01,.50),OCHRE)
	var panel=plate(Vector3(5.88,y+.69,2.74),Vector3(.10,1.08,.65),BLUE)
	for r in 3:
		for c in 4:
			art.round_part(panel,.064,.34-r*.28,-.24+c*.16,.07,.027,GLOW if (r+c)%3 else OCHRE,1,5)
	detail(panel,Vector3(.07,-.38,0),Vector3(.08,.06,.56),RED)

func workshop():
	# Upper-deck workshop (bay 4, x = 2..6) with workbench, vise, tool chest and gas cylinders.
	var y=.38
	var bench=plate(Vector3(4.92,y+.41,-2.95),Vector3(1.56,.82,.64),WOOD,1)
	detail(bench,Vector3(0,.43,0),Vector3(1.62,.05,.70),"9b6a42",1)
	for lx in [-.68,.68]:
		detail(bench,Vector3(lx,-.06,0),Vector3(.08,.76,.56),DARK)
	# Vise and red toolbox on workbench + pegboard tool rack behind it.
	detail(bench,Vector3(-.52,.51,.18),Vector3(.18,.12,.22),BLUE)
	detail(bench,Vector3(.42,.52,-.04),Vector3(.38,.16,.22),RED)
	detail(bench,Vector3(.42,.61,-.04),Vector3(.18,.03,.04),STEEL)
	detail(bench,Vector3(0,.78,-.30),Vector3(1.48,.52,.04),DARK)
	for i in 6:
		detail(bench,Vector3(-.55+i*.22,.78,-.27),Vector3(.03,.28 if i%2 else .18,.025),STEEL)
	# Welding oxygen & acetylene cylinders strapped to bulkhead.
	var tanks=plate(Vector3(2.44,y+.54,-3.12),Vector3(.58,1.08,.36),BLUE)
	tanks.get_child(0).hide()
	art.round_part(tanks,-.13,0,0,.22,1.02,BLUE)
	art.round_part(tanks,.13,0,0,.22,.96,RED)
	for ty in [-.22,.22]: detail(tanks,Vector3(0,ty,.12),Vector3(.54,.04,.04),DARK)
	art.round_part(tanks,-.13,.54,0,.09,.10,OCHRE)
	art.round_part(tanks,.13,.51,0,.09,.10,OCHRE)
	# Red rolling tool cabinet.
	var chest=plate(Vector3(5.48,y+.38,-1.28),Vector3(.68,.76,.46),RED)
	for ry in [-.22,-.04,.14]:
		detail(chest,Vector3(0,ry,.24),Vector3(.60,.14,.025),"9e3221")
		detail(chest,Vector3(0,ry,.26),Vector3(.38,.02,.02),STEEL)
	detail(chest,Vector3(0,.40,0),Vector3(.70,.04,.48),DARK)

func stores():
	for y in [-1.395,.38]:
		for x in [6.96,8.64]:
			for z in [-2.52,-1.56]:
				var chest=plate(Vector3(x,y+.35,z),Vector3(1.12,.70,.70),WOOD,1)
				for xx in [-.47,.47]: detail(chest,Vector3(xx,0,.37),Vector3(.055,.60,.05),DARK)
				for yy in [-.30,.30]: detail(chest,Vector3(0,yy,.37),Vector3(1.11,.04,.05),DARK)
				# Pallet base & stacked box strap details.
				detail(chest,Vector3(0,-.32,0),Vector3(1.16,.06,.74),OCHRE)
				detail(chest,Vector3(0,.02,-.36),Vector3(1.11,.04,.03),DARK)
				if x>7.5 and z<-2.:
					detail(chest,Vector3(-.18,.53,0),Vector3(.52,.36,.48),CREAM)
					detail(chest,Vector3(.26,.49,.04),Vector3(.36,.28,.40),BLUE)
		# Tall steel shelving rack along aft hold wall.
		var rack=plate(Vector3(9.62,y+.58,-.35),Vector3(.42,1.16,1.28),STEEL)
		rack.get_child(0).hide()
		for rx in [-.18,.18]:
			for rz in [-.60,.60]:
				detail(rack,Vector3(rx,0,rz),Vector3(.04,1.14,.04),DARK)
		for sy in [-.38,0.,.38]:
			detail(rack,Vector3(0,sy,0),Vector3(.40,.03,1.24),STEEL)
		detail(rack,Vector3(0,-.20,-.28),Vector3(.32,.30,.38),OCHRE)
		detail(rack,Vector3(0,-.20,.26),Vector3(.30,.28,.34),RED)
		detail(rack,Vector3(0,.18,.12),Vector3(.30,.32,.44),BLUE)
	for x in [4.78,7.56,9.33]:
		var barrel=plate(Vector3(x,-.995,2.69),Vector3(.57,.80,.57),RED)
		barrel.get_child(0).hide()
		art.round_part(barrel,0,0,0,.57,.8,RED)
		for y in [-.29,.29]: art.round_part(barrel,0,y,0,.59,.07,DARK)
	# Extra blue drum in cargo bay.
	var drum2=plate(Vector3(8.18,-.995,2.78),Vector3(.54,.78,.54),BLUE)
	drum2.get_child(0).hide()
	art.round_part(drum2,0,0,0,.54,.78,BLUE)
	for dy in [-.26,.26]: art.round_part(drum2,0,dy,0,.56,.06,OCHRE)

func forecastle():
	var chart=plate(Vector3(10.13,1.10,-1.65),Vector3(.78,.72,.10),CREAM)
	detail(chart,Vector3(0,0,.06),Vector3(.71,.61,.018),"7ca4a7")
	for i in 4: detail(chart,Vector3(-.28+i*.19,-.15+i*.08,.079),Vector3(.15,.021,.012),DARK)
	chart.rotation.y=PI*.5
	for y in [-1.395,.38]:
		var locker=plate(Vector3(-13.51,y+.58,0),Vector3(.69,1.16,3.15),HULL)
		for k in range(-2,3):
			detail(locker,Vector3(.36,0,k*.61),Vector3(.028,1.06,.565),STEEL)
			detail(locker,Vector3(.39,-.02,k*.61-.2),Vector3(.04,.13,.033),OCHRE)
			for j in 3: detail(locker,Vector3(.38,.25+j*.057,k*.61),Vector3(.02,.02,.31),DARK)
		detail(locker,Vector3(.42,.42,-1.18),Vector3(.16,.38,.36),"e86a24")
		detail(locker,Vector3(.42,.42,1.18),Vector3(.16,.38,.36),"e86a24")
		# Populate the full AFT steering/generator room (x = -21..-14) so the stern is never empty!
		for gz in [-1.55,1.55]:
			var gen=plate(Vector3(-17.0,y+.56,gz),Vector3(2.4,1.12,1.15),BLUE if gz<0 else DARK)
			for i in 4: detail(gen,Vector3(-.85+i*.56,.25,.59),Vector3(.12,.55,.06),STEEL)
			detail(gen,Vector3(0,.62,0),Vector3(2.1,.16,.85),OCHRE)
		var stern_tank=plate(Vector3(-19.8,y+.72,0),Vector3(1.15,1.44,2.8),HULL)
		for sz in [-.9,0.,.9]: art.round_part(stern_tank,.60,.25,sz,.14,.04,OCHRE,1)
		for bx in [-14.8,-16.4]:
			var sb=plate(Vector3(bx,y+.42,-3.3),Vector3(.62,.84,.62),RED if bx<-15. else BLUE)
			sb.get_child(0).hide()
			art.round_part(sb,0,0,0,.60,.82,RED if bx<-15. else BLUE)
		# Populate the full FORWARD bow cargo hold & chain locker (x = 12..19) so the bow is never empty!
		var drum=plate(Vector3(12.65,y+.41,0),Vector3(.76,.82,1.08),DARK)
		for z in [-.43,.43]: art.round_part(drum,0,0,z,.79,.09,OCHRE,1)
		for j in 10: art.round_part(drum,0,0,-.35+j*.078,.65,.07,"bc8b59",1)
		detail(drum,Vector3(-.22,-.18,.78),Vector3(.24,.36,.16),RED)
		detail(drum,Vector3(.10,-.18,.78),Vector3(.24,.36,.16),RED)
		for cz in [-2.2,2.2]:
			var crate=plate(Vector3(14.8,y+.48,cz),Vector3(1.5,.96,1.15),WOOD,1)
			detail(crate,Vector3(0,0,.60),Vector3(1.42,.08,.04),OCHRE)
			detail(crate,Vector3(0,.50,0),Vector3(1.56,.05,1.20),"9b6a42",1)
		var bow_bench=plate(Vector3(17.2,y+.42,0),Vector3(1.2,.84,2.4),STEEL)
		detail(bow_bench,Vector3(0,.44,0),Vector3(1.26,.06,2.48),WOOD,1)
		detail(bow_bench,Vector3(.35,.55,-.6),Vector3(.38,.18,.22),RED)
	for x in [-11.,11.]:
		var hatch=plate(Vector3(x,2.08,-1.79),Vector3(1.21,.16,1.04),DARK)
		for z in [-.42,.42]: detail(hatch,Vector3(0,.09,z),Vector3(1.2,.045,.07),OCHRE)
		art.round_part(hatch,0,.10,0,.24,.05,STEEL)
	for x in [-12.,-9.,-5.,3.,7.,9.]:
		var tie=plate(Vector3(x,2.08,-3.03),Vector3(.48,.16,.28),DARK)
		for dx in [-.16,.16]: art.round_part(tie,dx,.16,0,.10,.26,STEEL)

func corridor_trim():
	# Overhead pipes, fire extinguishers, handrails and hazard trim strictly inside
	# the straight midship hull (x = -9.8..+9.8), mounted FLUSH to the widened outer wall (z = 4.92).
	var host=ship.hull
	for tier in 2:
		var floor_y=[-1.395,.38][tier]
		var ceil_y=[.24,1.80][tier]
		# Red fire-main and blue freshwater pipes along corridor ceiling.
		art.round_part(host,0.,ceil_y-.09,2.65,.07,19.6,RED,2)
		art.round_part(host,0.,ceil_y-.09,2.80,.055,19.6,BLUE,2)
		art.round_part(host,0.,ceil_y-.08,1.20,.06,19.6,STEEL,2)
		# Corridor handrails mounted flush along outer starboard hull wall (tucked inside bilge curve on lower deck!).
		var rail_z=4.22 if tier==0 else 4.78
		if tier==1:
			art.round_part(host,0.,floor_y+.74,rail_z,.04,19.6,OCHRE,2)
			for hx in [-8.,-4.,0.,4.,8.]:
				detail(host,Vector3(hx,floor_y+.74,rail_z+.07),Vector3(.06,.06,.14),DARK)
		# Red fire extinguishers mounted between bays on the cabin wall.
		for ex in [-5.8,-1.8,2.2,6.2]:
			art.round_part(host,ex,floor_y+.55,.83,.13,.38,RED)
			art.round_part(host,ex,floor_y+.76,.83,.05,.07,DARK)
			detail(host,Vector3(ex,floor_y+.46,.78),Vector3(.17,.06,.04),OCHRE)
		# Yellow hazard skirting flush along the outer hull wall (upper deck vertical wall only).
		if tier==1:
			for sx in [-8.,-4.,0.,4.,8.]:
				detail(host,Vector3(sx,floor_y+.05,4.86),Vector3(3.6,.08,.02),OCHRE)
		for mx in [-10.,-6.,-2.,2.,6.,10.]:
			detail(host,Vector3(mx,floor_y+.008,1.44),Vector3(.76,.014,1.08),DARK)
		# Decorative lifebuoy and electrical junction boxes mounted flush on outer wall (upper deck only).
		if tier==1:
			var buoy=ship.torus(host,Vector3(-4.0,floor_y+.88,4.81),.23,.055,RED)
			buoy.rotation.x=PI*.5
			for jx in [-7.2,-0.8,5.2]:
				detail(host,Vector3(jx,floor_y+1.05,4.84),Vector3(.42,.52,.14),STEEL)
				detail(host,Vector3(jx,floor_y+1.05,4.76),Vector3(.34,.44,.02),DARK)

func lighting():
	for y in [.18,1.74]:
		for x in [-18.,-14.,-11.6,-8.,-4.,0.,4.,8.,11.45,15.,18.]:
			var fixture=plate(Vector3(x,y,1.44 if absf(x)<11. else 0.),Vector3(.40,.10,.19),DARK)
			art.round_part(fixture,0,-.09,0,.35,.11,GLOW,0,5)
			if x in [-18.,-11.6,-4.,0.,8.,11.45,15.]:
				var light=ship.g.light(ship.hull.to_global(Vector3(x,y-.22,1.35 if absf(x)<11. else 0.)),GLOW,6.2,.85)
				light.reparent(fixture)
				lamps.append(light)

func nearby_door(local_position):
	for entry in doors:
		if not is_instance_valid(entry.leaf) or not ship.panels.has(entry.leaf): continue
		if (local_position.y>.24)!=(entry.tier==1): continue
		if absf(local_position.x-entry.x)<1.17 and absf(local_position.y-entry.y)<1.2 and absf(local_position.z-1.47)<1.20:
			return entry
	return null

func toggle_door(entry):
	if not doors.has(entry) or not is_instance_valid(entry.leaf): return
	if entry.get("moving",false): return
	var pos=ship.hull.to_local(ship.g.player.position)
	if entry.open and absf(pos.x-entry.x)<.28 and pos.z>.58: return
	entry.moving=true
	entry.open=not entry.open
	var target=entry.open_z if entry.open else entry.closed_z
	var tween=ship.g.world.create_tween()
	tween.tween_property(entry.leaf,"position:z",target,.43)
	tween.tween_callback(func(): entry.moving=false)

func nearby_ladder(local_position):
	var nearest=null
	var distance=INF
	for entry in ladders:
		var bottom=entry.base
		if absf(local_position.x-bottom.x)>=.95 or absf(local_position.z-bottom.z)>=1.55: continue
		var d=absf(local_position.y-clampf(local_position.y,bottom.y,entry.top.y))
		if d<.24 and d<distance:
			distance=d
			nearest=entry
	return nearest
