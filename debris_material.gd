extends RefCounted

# Codes 0..8 deliberately match the original structural kind table. Physical
# overrides (e.g. a plastic part on a metal host) never index damage/fire tables.
enum { METAL, WOOD, BRICK, TEXTILE, CONCRETE, LAMP, GLASS, FUEL, TREE, PLASTIC, RUBBER, STONE }
# Effective dry density in kg/m³ of the represented volume. Metal represents a
# folded plate, not an entire solid block of steel. Lamp and fuel include voids.
const DENSITY=[2700.,550.,1740.,240.,2200.,380.,2500.,640.,490.,920.,1120.,2640.]
# Multiplier on the existing water drag law. Displacement is always volume times
# the density of water. Do not apply a second arbitrary upward multiplier.
const DRAG=[.88,1.14,1.06,1.52,1.02,1.20,.86,1.03,1.25,1.06,1.21,.98]

static func profile(kind:int,part=null)->int:
	if part and part.has_meta(&"debris_profile"):
		return clampi(int(part.get_meta(&"debris_profile")),0,DENSITY.size()-1)
	return clampi(kind,0,DENSITY.size()-1)

static func mass_for(size:Vector3,material:int)->float:
	return clampf(size.x*size.y*size.z*DENSITY[material],.08,35000.)

static func vehicle_profile(zone:String)->int:
	match zone.to_lower():
		"glass","window":return GLASS
		"trim","plastic","bumper","seat":return PLASTIC
		"tire","wheel","rubber":return RUBBER
		_:return METAL

# A detached trim panel is hollow. Use the sheet area and material rather than
# filling its entire enclosing box. Preserve the existing vehicle mass range.
static func panel_mass(size:Vector3,material:int)->float:
	var area=maxf(size.x*size.y,maxf(size.y*size.z,size.x*size.z))
	var thickness=.003 if material==PLASTIC else (.004 if material==GLASS else (.012 if material==RUBBER else .002))
	return clampf(area*thickness*DENSITY[material],.15,32.)
