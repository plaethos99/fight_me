extends Node3D
## Seated audience. Eight shared meshes, one instance per occupied seat.
## Local +Z faces the cage. Joint tags in UV let the GPU animate each fan.

var material := ShaderMaterial.new()
var clock := 0.0
var energy := 0.0
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var tags := PackedVector2Array()
var indices := PackedInt32Array()

# Tapered elliptical rings. Profile entries are height, half-width, half-depth.
func _form(origin: Vector3, profile: Array, surface: int, joint := 0, sides := 7, basis := Basis.IDENTITY) -> void:
	var first := vertices.size()
	for row in profile.size():
		var ring: Vector3 = profile[row]
		var slope: Vector3 = profile[mini(row+1,profile.size()-1)] - profile[maxi(0,row-1)]
		for i in sides:
			var a := TAU*i/sides
			var x := sin(a)
			var z := cos(a)
			vertices.append(origin + basis * Vector3(x*ring.y,ring.x,z*ring.z))
			var n := Vector3(x*ring.z,-(slope.y*ring.z*x*x+slope.z*ring.y*z*z)/slope.x,z*ring.y)
			normals.append(basis*n.normalized())
			tags.append(Vector2(surface,joint))
			if row > 0:
				var left := first+(row-1)*sides+i
				var right := first+(row-1)*sides+(i+1)%sides
				indices.append_array(PackedInt32Array([left,left+sides,right,right,left+sides,right+sides]))
	for i in range(1,sides-1):
		var top := first+(profile.size()-1)*sides
		indices.append_array(PackedInt32Array([first,first+i,first+i+1,top,top+i+1,top+i]))

func _limb(a: Vector3,b: Vector3,r1: float,r2: float,surface: int,joint := 0) -> void:
	var axis := b-a
	_form(a,[Vector3(0,r1,r1),Vector3(axis.length(),r2,r2)],surface,joint,6,Basis(Quaternion(Vector3.UP,axis.normalized())))

func _fan(style: int) -> ArrayMesh:
	vertices.clear()
	normals.clear()
	tags.clear()
	indices.clear()
	var broad := .016 if style%2 == 0 else -.012
	# Seat, trousers, shoes and shirt.
	_form(Vector3(0,.39,-.04),[Vector3(0,.26,.21),Vector3(.07,.26,.21)],4)
	_form(Vector3(0,.45,-.19),[Vector3(0,.23,.035),Vector3(.4,.22,.035)],4)
	_form(Vector3.ZERO,[Vector3(.46,.16,.12),Vector3(.6,.155+broad,.115),Vector3(.88,.206+broad,.144),Vector3(.985,.19+broad,.107),Vector3(1.02,.079,.08)],1,1,9)
	_limb(Vector3(0,.99,0),Vector3(0,1.115,.025),.072,.062,0,1)
	if style in [1,3,6]:
		_form(Vector3.ZERO,[Vector3(.8,.202+broad,.142),Vector3(.85,.21+broad,.146)],5,1,9)
	for side in [-1,1]:
		var knee := Vector3(side*.152,.47,.32)
		_limb(Vector3(side*.084,.51,-.04),knee,.098,.078,3)
		_limb(knee,Vector3(side*.145,.09,.29),.076,.05,3)
		_limb(Vector3(side*.145,.066,.25),Vector3(side*.145,.055,.43),.064,.058,4)
		var shoulder := Vector3(side*.193,.925,0)
		var elbow := Vector3(side*.235,.66,.118)
		var wrist := Vector3(side*.208,.62,.36)
		var cuff := shoulder.lerp(elbow,.54)
		_form(shoulder,[Vector3(-.05,.066,.067),Vector3(.0,.083,.083),Vector3(.055,.059,.067),Vector3(.076,.022,.024)],1,2*side,6)
		_limb(shoulder, cuff,.082,.073,1,2*side)
		_limb(cuff, elbow,.061,.048,1 if style in [2,6] else 0,2*side)
		_limb(elbow,wrist,.051,.036,1 if style in [2,6] else 0,3*side)
		_form(wrist,[Vector3(-.042,.026,.044),Vector3(0,.042,.064),Vector3(.048,.027,.038)],0,3*side,6)
	# Jaw, cheekbones, brow, nose, hair and occasional baseball cap.
	_form(Vector3(0,1.04,.038),[Vector3(0,.05,.065),Vector3(.06,.089,.098),Vector3(.151,.102,.107),Vector3(.216,.088,.092),Vector3(.242,.046,.052)],0,4,9)
	_limb(Vector3(0,1.176,.136),Vector3(0,1.14,.158),.015,.019,0,4)
	for side in [-1,1]:
		_limb(Vector3(side*.039,1.171,.132),Vector3(side*.064,1.171,.12),.009,.007,2,4)
		_limb(Vector3(side*.092,1.124,.026),Vector3(side*.094,1.167,.026),.021,.018,0,4)
	_limb(Vector3(-.027,1.101,.131),Vector3(.027,1.101,.131),.008,.008,2,4)
	if style in [0,4,5]:
		_form(Vector3(0,.898,.132),[Vector3(0,.064,.011),Vector3(.029,.064,.011)],5,1,6)
	if style != 0:
		var cap := style in [2,5]
		var volume := .025 if style in [1,7] else 0.0
		_form(Vector3(0,1.192,.023),[Vector3(0,.105,.12),Vector3(.063+volume,.11+volume,.12+volume),Vector3(.106+volume,.055,.064)],1 if cap else 2,4,9)
		if cap:
			_form(Vector3(0,1.201,.137),[Vector3(0,.102,.094),Vector3(.015,.102,.094)],1,4,8)
		if style in [3,4,7]:
			_form(Vector3(0,1.0,-.036),[Vector3(0,.125,.063),Vector3(.18,.121,.099),Vector3(.25,.088,.073)],2,4)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = tags
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func _ready() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
uniform float clock = 0.0;
uniform float energy = 0.0;
varying vec3 tint;
mat3 pitch(float a) {
	float c=cos(a),s=sin(a);
	return mat3(vec3(1.,0.,0.),vec3(0.,c,s),vec3(0.,-s,c));
}
mat3 yaw(float a) {
	float c=cos(a),s=sin(a);
	return mat3(vec3(c,0.,-s),vec3(0.,1.,0.),vec3(s,0.,c));
}
void vertex() {
	float seed = INSTANCE_CUSTOM.x;
	float phase = seed*6.28318;
	float t = clock*(0.83+0.35*fract(seed*61.))+phase;
	float beat = sin(t*2.1);
	float enthusiasm = fract(seed*17.);
	float reaction = smoothstep(.08,.91,energy*(.44+enthusiasm)+.21*sin(t*1.5));
	reaction = max(reaction,step(.82,enthusiasm)*smoothstep(.73,1.,sin(t*.82))*.84);
	float side = sign(UV.y);
	float joint = abs(UV.y);
	vec3 pos = VERTEX;
	vec3 norm = NORMAL;
	if(joint==2. || joint==3.) {
		float clap = step(.5,fract(seed*23.));
		float active = mix(.08,.97,reaction);
		float single = step(.70,fract(seed*41.))*(1.-clap);
		float preferred = step(.5,seed)*2.-1.;
		float cheer = active * mix(1.,.27,clap);
		if(side!=preferred) cheer *= 1.-.9*single;
		float raise = cheer*(2.22+.19*sin(t*6.+side*.8));
		vec3 shoulder = vec3(side*.193,.925,0.);
		if(joint==3.) {
			vec3 elbow = vec3(side*.235,.66,.118);
			float inward = clap*active*(.60+.37*sin(t*13.));
			mat3 bend = yaw(-side*inward)*pitch(-.23-.24*active+.13*beat+.26*cheer);
			pos = elbow+bend*(pos-elbow);
			norm = bend*norm;
		}
		mat3 arm = pitch(-raise);
		pos = shoulder+arm*(pos-shoulder);
		norm = arm*norm;
	}
	if(joint==4.) {
		vec3 neck = vec3(0.,1.04,.02);
		mat3 nod = yaw(.17*sin(t*.78))*pitch(.09+.07*beat+.07*reaction*sin(t*7.));
		pos = neck+nod*(pos-neck);
		norm = nod*norm;
	}
	if(joint>0.) {
		vec3 hip = vec3(0.,.49,0.);
		mat3 lean = pitch(.105+.06*sin(t*1.25)-reaction*.12);
		pos = hip+lean*(pos-hip);
		norm = lean*norm;
	}
	VERTEX = pos;
	NORMAL = norm;
	vec3 skin = mix(vec3(.145,.058,.032),vec3(.85,.52,.32),INSTANCE_CUSTOM.y);
	vec3 hair = mix(vec3(.009,.007,.007),vec3(.21,.126,.064),pow(fract(seed*31.),4.));
	tint = COLOR.rgb;
	if(UV.x==0.) tint=skin;
	if(UV.x==2.) tint=hair;
	if(UV.x==3.) tint=vec3(.026,.039,.064);
	if(UV.x==4.) tint=vec3(.012,.017,.027);
	if(UV.x==5.) tint=mix(tint,vec3(.6),.42);
	tint *= INSTANCE_CUSTOM.z * (.91+.09*sin(phase));
}
void fragment() {
	ALBEDO = tint;
	ROUGHNESS = .92;
	SPECULAR = .16;
	EMISSION = tint*.047;
}
"""
	material.shader = shader
	var rng := RandomNumberGenerator.new()
	rng.seed = 27184
	var shirts := ["243553","a34235","484f55","e2d9c7","425065","267c79","24222c","a77938","34436c","742d45","54654d","6688a7"]
	# Group by arena sector as well as appearance, so the camera can
	# cull spectators behind it without rebuilding the instance buffers.
	var batches := {}
	var meshes := []
	for style in 8:
		meshes.append(_fan(style))
	for row in 8:
		var radius := 9.6+row*1.15
		var count := floori(TAU*radius/.68)
		for i in count:
			var angle := TAU*(i+.5*(row%2))/count
			if absf(wrapf(angle,-PI/8,PI/8))*radius < .45 or rng.randf()<.067:
				continue
			var r := radius+rng.randf_range(-.033,.033)
			var origin := Vector3(sin(angle)*r,-.92+row*.62,cos(angle)*r)
			var facing := Basis(Vector3.UP,angle+PI+rng.randf_range(-.14,.14))
			var body := Vector3(rng.randf_range(.89,1.07),rng.randf_range(.9,1.09),1)
			var shirt := Color.html(shirts[rng.randi_range(0,shirts.size()-1)]).srgb_to_linear()
			var data := Color(rng.randf(),rng.randf(),.67-row*.053,1)
			var batch := floori(angle*8/TAU)*8+rng.randi_range(0,7)
			if not batches.has(batch):
				batches[batch] = []
			batches[batch].append([Transform3D(facing*Basis.from_scale(body),origin),shirt,data])
	for batch in batches:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = meshes[batch%8]
		mm.instance_count = batches[batch].size()
		for i in mm.instance_count:
			var fan: Array = batches[batch][i]
			mm.set_instance_transform(i,fan[0])
			mm.set_instance_color(i,fan[1])
			mm.set_instance_custom_data(i,fan[2])
		var block := MultiMeshInstance3D.new()
		block.multimesh = mm
		block.material_override = material
		block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		block.extra_cull_margin = .7
		add_child(block)

func advance(dt: float, excitement: float) -> void:
	clock += dt
	energy = lerpf(energy,clampf(excitement*.76,0,1),1-exp(-dt*5))
	material.set_shader_parameter("clock",clock)
	material.set_shader_parameter("energy",energy)
