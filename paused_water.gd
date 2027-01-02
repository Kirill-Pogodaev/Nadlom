extends RefCounted

# Index only the immutable particle prefix after the last worker has joined.
# The pause button stops the solver but the camera and player can still move.
# Cell width exceeds both the eye kernel and the maximum player probe radius.
const CELL=.72
const NX=68
const NZ=20
const HEADER=64
var head:=PackedInt32Array()
var link:=PackedInt32Array()
var last_eye:=Vector3.INF
var last_density:=0.
var last_feet:=Vector3.INF
var last_level:=-INF

func _init(state:PackedFloat32Array):
	# The native pass reads only the 7-float position/velocity/mass rows.
	var result=PackedInt32Array()
	result.resize(NX*NZ+int(state[0]))
	result=ClassDB.class_call_static(&"SeverWater",&"pause_cells",state,result)
	head=result.slice(0,NX*NZ)
	link=result.slice(NX*NZ)

func density(state:PackedFloat32Array,p:Vector3)->float:
	if p==last_eye:return last_density
	last_eye=p
	var kernel=maxf(.40,state[1]*1.12)
	var inv=1./(kernel*kernel)
	var sum=0.
	var x=floori(p.x/CELL)+34
	var z=floori(p.z/CELL)+10
	for row in range(maxi(0,z-1),mini(NZ,z+2)):
		for col in range(maxi(0,x-1),mini(NX,x+2)):
			var i=head[col+row*NX]-1
			while i>=0:
				var at=HEADER+i*7
				var dy=state[at+1]-p.y
				if absf(dy)<kernel:
					var dx=state[at]-p.x
					var dz=state[at+2]-p.z
					var w=1.-(dx*dx+dy*dy+dz*dz)*inv
					if w>0.:
						sum+=w*w
						if sum>=.5:
							last_density=sum
							return sum
				i=link[i]-1
	last_density=sum
	return sum

func level(state:PackedFloat32Array,p:Vector3,hull:Transform3D)->float:
	if p==last_feet:return last_level
	last_feet=p
	var radius2=state[1]*state[1]*2.4
	var x=floori(p.x/CELL)+34
	var z=floori(p.z/CELL)+10
	var highest=-INF
	for row in range(maxi(0,z-1),mini(NZ,z+2)):
		for col in range(maxi(0,x-1),mini(NX,x+2)):
			var i=head[col+row*NX]-1
			while i>=0:
				var at=HEADER+i*7
				var dx=state[at]-p.x
				var dz=state[at+2]-p.z
				if dx*dx+dz*dz<radius2 and absf(state[at+1]-p.y)<1.2:
					var pos=hull*Vector3(state[at],state[at+1],state[at+2])
					highest=maxf(highest,pos.y+state[1]*.83)
				i=link[i]-1
	last_level=highest
	return highest
