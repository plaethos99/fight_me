class_name FighterLook
# Cloth, skin and hair for all the fighters. Pictures only: nothing here is read by the fight.
# Works on the parts by the material names inside the models: CLOTH holds Jian's and Tariq's, OTHERS the rest, by fighter.

const DIR := "res://assets/fighters/"
# fabric, dye, worn colour, tiles in a metre, relief, crumple, wash, roughness, shine, mud height
const CLOTH := {
	"Washed black cotton": ["twill", "3b3d42", "5d6066", 15.0, .55, .15, .55, .93, .16, 0.0],
	"Bias binding": ["twill", "2c2e32", "4a4c51", 15.0, .5, .1, .4, .9, .18, 0.0],
	"Knotted silk": ["twill", "1b1b1e", "34343a", 40.0, .3, 0.0, .3, .5, .45, 0.0],
	"Raw linen": ["linen", "7d715c", "968a72", 13.0, .6, .14, .40, .96, .12, .22],
	"Hemp": ["linen", "6d5639", "8b7250", 11.0, 1.1, .2, .55, .97, .1, 0.0],
	"Fibre ends": ["linen", "6d5639", "8b7250", 11.0, 1.1, .2, .55, .97, .1, 0.0],
	"Umber trousers": ["twill", "3a2f22", "574936", 13.0, .55, .17, .55, .94, .14, .45],
	"Tariq_SlateCargo": ["twill", "33353b", "55575e", 12.0, .55, .18, .60, .93, .15, .42],
	"Tariq_CharcoalTee": ["knit", "2b2c30", "3d3f44", 14.0, .45, .14, .30, .95, .14, 0.0],
	"Tariq_RustVest": ["twill", "3c1e19", "5e3229", 13.0, .6, .20, .60, .92, .16, 0.0],
	"Tariq_HandWraps": ["linen", "8f8674", "a59c89", 14.0, .7, .2, .35, .95, .12, 0.0],
	"Jian_Shoes_Game": ["twill", "161617", "37363a", 15.0, .5, .08, .5, .85, .25, .10],
	"Tariq_BoxingBoots": ["leather", "19181a", "3a3735", 30.0, .35, .10, .45, .50, .42, .12],
}
# front stitching, (|x|, height) to (|x|, height)
const SEAMS := {
	"Tariq_RustVest": [[.150, 1.24, .118, 1.20], [.118, 1.20, .098, 1.09], [.098, 1.09, .098, 1.05], [.075, 1.40, .215, 1.42]],
	"Tariq_SlateCargo": [[.0, 1.05, .0, .93], [.075, 1.03, .150, .95], [.09, .585, .23, .575], [.10, .42, .24, .41]],
	"Washed black cotton": [[.05, 1.365, .21, 1.375]],
	"Umber trousers": [[.07, 1.02, .16, .90]],
}

const SHOE := ["leather", "161516", "33302e", 30.0, .3, .06, .35, .60, .35, .10]
const SOLE := ["leather", "1a1a1b", "2c2c2d", 40.0, .3, .05, .3, .8, .2, .08]
const WRAP := ["linen", "857b67", "9c927d", 14.0, .7, .15, .35, .95, .12, 0.0]
const OTHERS := {
	"elena": {
		"Clothing-1_cloth": ["linen", "8f8674", "a49b88", 12.0, .7, .14, .40, .95, .12, 0.0],
		"Gi lapel": ["twill", "857b68", "9a917e", 9.0, .7, .08, .35, .95, .12, 0.0],
		"Pants-1_cloth": ["twill", "2c2c30", "4c4c52", 13.0, .55, .16, .55, .94, .14, .30],
		"Shirt-1_cloth": ["knit", "151a28", "242b3d", 14.0, .45, .1, .3, .95, .14, 0.0],
		"Belt cotton": ["twill", "3d2359", "5d3f7c", 14.0, .7, .08, .45, .92, .16, 0.0],
		"hair": "14100e",
	},
	"freja": {
		"Clothing-1_cloth": ["linen", "69737e", "868f99", 12.0, .75, .14, .45, .95, .12, 0.0],
		"Gi lapel": ["twill", "39465a", "546178", 9.0, .7, .08, .45, .95, .12, 0.0],
		"Pants-1_cloth": ["twill", "141826", "2b3044", 13.0, .55, .16, .50, .94, .14, .30],
		"Shirt-1_cloth": ["knit", "121214", "202024", 14.0, .45, .1, .3, .95, .14, 0.0],
		"Belt cotton": ["twill", "161618", "303034", 14.0, .7, .08, .45, .92, .16, 0.0],
		"hair": "7a5c3a",
	},
	"nadia": {
		"Clothing-1_cloth": ["linen", "601315", "7c2826", 12.0, .7, .14, .45, .94, .13, 0.0],
		"Gi lapel": ["twill", "5c0f12", "7e2524", 9.0, .7, .08, .45, .94, .13, 0.0],
		"Pants-1_cloth": ["twill", "2a2b2e", "4a4b50", 13.0, .55, .16, .55, .94, .14, .30],
		"Shirt-1_cloth": ["knit", "121214", "202024", 14.0, .45, .1, .3, .95, .14, 0.0],
		"Belt cotton": ["twill", "161618", "303034", 14.0, .7, .08, .45, .92, .16, 0.0],
		"LVA_Boots-1_cloth": ["leather", "4c1113", "6d2a27", 30.0, .3, .06, .35, .60, .35, .10],
		"hair": "18110e",
	},
	"amara": {
		"Tights": ["knit", "1f2023", "2d2e32", 18.0, .35, .04, .3, .75, .25, 0.0],
		"Bra_Heart-1_cloth": ["knit", "6b4a14", "80601f", 18.0, .35, .04, .3, .85, .2, 0.0],
		"Trim-1_cloth": ["twill", "1d1d20", "333338", 20.0, .4, .12, .4, .60, .35, 0.0],
		"Loose shorts": ["twill", "232428", "3c3d43", 20.0, .4, .16, .4, .60, .35, 0.0],
		"Shorts trim": ["twill", "57431f", "705a30", 20.0, .5, .05, .4, .7, .3, 0.0],
		"Hand wraps": ["linen", "6b1214", "87292a", 14.0, .7, .15, .35, .95, .12, 0.0],
		"hair": "110e0d",
	},
	"vikram": {
		"LVA_Vest_Upper-1_cloth": ["linen", "1f3038", "3b4d56", 11.0, .8, .18, .55, .96, .12, 0.0],
		"LVA_Pant-1_cloth": ["linen", "85795f", "9c9079", 12.0, .6, .16, .40, .95, .12, .42],
		"LVA_Belt-1_cloth": ["linen", "7c4a12", "966527", 11.0, .8, .14, .45, .95, .12, 0.0],
		"Base_Middle-1_cloth": ["leather", "2a211b", "4b3e33", 26.0, .45, .12, .5, .70, .3, .12],
		"hair": "120f0e",
	},
	"tane": {
		"LVA_Vest_Upper-1_cloth": ["twill", "2b2e26", "4a4d42", 11.0, .75, .18, .65, .94, .14, 0.0],
		"Under tee": ["knit", "1f2023", "2f3034", 14.0, .5, .14, .3, .95, .14, 0.0],
		"LVA_Pant-1_cloth": ["twill", "2f261f", "4c4036", 12.0, .6, .17, .55, .94, .14, .42],
		"LVA_Belt-1_cloth": ["leather", "2a1c13", "48321f", 40.0, .5, .05, .5, .55, .4, 0.0],
		"Base_Middle-1_cloth": ["leather", "231d18", "43392f", 26.0, .45, .12, .5, .70, .3, .12],
		"hair": "110e0d",
	},
	"mateo": {
		"LVA_Vest_Upper-1_cloth": ["linen", "5a392c", "745142", 11.0, .8, .20, .50, .96, .12, 0.0],
		"Under tee": ["linen", "8e846f", "a29985", 16.0, .5, .12, .3, .95, .12, 0.0],
		"LVA_Pant-1_cloth": ["linen", "8a7c63", "a1947c", 12.0, .6, .16, .40, .95, .12, .42],
		"LVA_Belt-1_cloth": ["twill", "1d4246", "356064", 14.0, .8, .08, .45, .92, .16, 0.0],
		"Base_Middle-1_cloth": ["twill", "857a64", "9b907a", 16.0, .5, .08, .5, .85, .2, .16],
		"hair": "100d0c",
	},
	"bintang": {
		"LVA_Vest_Upper-1_cloth": ["twill", "18181a", "323236", 12.0, .7, .16, .55, .94, .15, 0.0],
		"LVA_Shirt_Upper-1_cloth": ["twill", "18181a", "323236", 12.0, .7, .16, .55, .94, .15, 0.0],
		"LVA_Pant-1_cloth": ["twill", "161618", "2f2f33", 12.0, .6, .16, .50, .94, .15, .42],
		"Woven trim": ["linen", "5e1712", "7a3020", 34.0, 1.0, .04, 1.2, .9, .16, 0.0],
		"Belt cotton": ["twill", "5a1216", "7a2b2a", 14.0, .7, .08, .45, .92, .16, 0.0],
		"hair": "0f0d0c",
	},
}
# stitching of the others, as in SEAMS
const OTHER_SEAMS := {
	"elena|Clothing-1_cloth": [[.045, 1.17, .175, 1.18], [.10, 1.46, .165, 1.27]],
	"freja|Clothing-1_cloth": [[.045, 1.17, .175, 1.18], [.10, 1.46, .165, 1.27]],
	"nadia|Clothing-1_cloth": [[.045, 1.17, .175, 1.18], [.10, 1.46, .165, 1.27]],
	"elena|Pants-1_cloth": [[.06, .58, .19, .575], [.06, .36, .19, .355]],
	"freja|Pants-1_cloth": [[.06, .58, .19, .575], [.06, .36, .19, .355]],
	"nadia|Pants-1_cloth": [[.06, .58, .19, .575], [.06, .36, .19, .355]],
	"vikram|LVA_Vest_Upper-1_cloth": [[.115, 1.56, .125, 1.42], [.125, 1.42, .21, 1.415]],
	"tane|LVA_Vest_Upper-1_cloth": [[.085, 1.385, .175, 1.385], [.09, 1.35, .13, 1.335], [.13, 1.335, .17, 1.35], [.09, 1.38, .09, 1.25], [.17, 1.38, .17, 1.25], [.09, 1.25, .17, 1.25], [.075, 1.43, .21, 1.43]],
	"tane|LVA_Pant-1_cloth": [[.06, 1.0, .15, .92], [.07, .56, .2, .55]],
	"mateo|LVA_Pant-1_cloth": [[.06, 1.0, .14, .90]],
}
# how many metres of body one skin picture spans
const SKIN_SPAN := {"legs": 1.0, "arms": .85, "head": .47, "body": .93}

# close-up paintings of the faces: corner and size inside the picture of the body, and metres that picture spans
const FACES := {
	"amara": [0.36252, 0.35281, 0.27576, 0.27576, 0.846],
	"bintang": [0.36355, 0.36205, 0.27420, 0.27420, 0.839],
	"elena": [0.36271, 0.35426, 0.27348, 0.27348, 0.840],
	"freja": [0.35992, 0.35919, 0.27816, 0.27816, 0.830],
	"jian": [0.70000, 0.36500, 0.30000, 0.30000, 1.070],
	"mateo": [0.35619, 0.35311, 0.28692, 0.28692, 0.842],
	"nadia": [0.35616, 0.35569, 0.28608, 0.28608, 0.823],
	"tane": [0.35336, 0.34726, 0.29208, 0.29208, 0.834],
	"tariq": [0.70000, 0.36500, 0.30000, 0.30000, 1.022],
	"vikram": [0.36209, 0.35867, 0.27700, 0.27700, 0.864],
}

static var _made := {}
static var _files := {}

static func fits(model_path: String) -> bool:
	var who := _who(model_path)
	return who in ["jian_gpt", "tariq"] or OTHERS.has(who)

static func _who(model_path: String) -> String:
	return model_path.get_file().get_basename()

# Called once a body has been loaded. "wash_in" is the colour a mirror match or an alternative costume mixes into the clothes.
static func dress(parts: Array, model_path: String, wash_in := Color(0, 0, 0, 0)) -> void:
	if not fits(model_path):
		return
	for n in parts:
		if not (n is MeshInstance3D) or n.mesh == null:
			continue
		for s in n.mesh.get_surface_count():
			var old: Material = n.mesh.surface_get_material(s)
			if old == null:
				continue
			if "brow" in String(n.name).to_lower() and model_path.ends_with("tariq.glb"):
				continue        # his eyebrows are already single hairs
			if "eyebrow" in String(n.name).to_lower() and FACES.has("jian") and model_path.ends_with("jian_gpt.glb"):
				n.visible = false        # the painting has real eyebrows; the loose strips smeared over them
				continue
			var fresh := _material(old, wash_in, _who(model_path))
			if fresh != null:
				n.set_surface_override_material(s, fresh)

static func _file(name: String) -> Resource:
	if not _files.has(name):
		_files[name] = load(DIR + name)
	return _files[name]

static func _material(old: Material, wash_in: Color, who: String) -> Material:
	var tariq := who == "tariq"
	var wardrobe: Dictionary = OTHERS.get(who, CLOTH)
	var called := String(old.resource_name)
	var key := "%s|%s|%s" % [called, wash_in, who]
	if _made.has(key):
		return _made[key]
	var m := ShaderMaterial.new()
	m.resource_name = called
	var c: Array = []
	if wardrobe.has(called):
		c = wardrobe[called]
	elif OTHERS.has(who):
		c = {"LVA_Boots-1_cloth": SHOE, "Base_Middle-1_cloth": SHOE, "LVA_Shoes_Sole-1_cloth": SOLE, "Hand wraps": WRAP, "Trim_Arms-1_cloth": wardrobe.get("Shirt-1_cloth", []), "LVA_Belt_Buckle-1_cloth": [], "Hair tie": SOLE}.get(called, [])
	var stitches: Array = SEAMS.get(called, []) if CLOTH.has(called) else OTHER_SEAMS.get(who + "|" + called, [])
	if not c.is_empty():
		m.shader = _file("cloth.gdshader")
		m.set_shader_parameter("weave", _file(c[0] + ".png"))
		m.set_shader_parameter("wear", _file("wear.png"))
		m.set_shader_parameter("dye", Color(c[1]))
		m.set_shader_parameter("worn", Color(c[2]))
		var names := ["threads", "relief", "crumple", "wash", "rough", "shine", "mud_top"]
		for i in names.size():
			m.set_shader_parameter(names[i], c[3 + i])
		m.set_shader_parameter("tint", wash_in)
		if called in ["Tariq_HandWraps", "Hand wraps"]:
			m.set_shader_parameter("wraps", 42.0)
		if not stitches.is_empty():
			var lines := PackedVector4Array()
			for l in stitches:
				lines.append(Vector4(l[0], l[1], l[2], l[3]))
			m.set_shader_parameter("seam_count", lines.size())
			lines.resize(8)
			m.set_shader_parameter("seams", lines)
	elif old is BaseMaterial3D and old.albedo_texture != null and called in ["Human.body", "Human.ears", "Human.lips"]:
		m.shader = _file("skin.gdshader")
		m.set_shader_parameter("paint", old.albedo_texture)
		m.set_shader_parameter("pores", _file("skin.png"))
		m.set_shader_parameter("tone", old.albedo_color)
		m.set_shader_parameter("wet", .9 if called == "Human.lips" else .55)
		m.set_shader_parameter("roots", Color("131112"))
		_paint_face(m, who)
	elif OTHERS.has(who) and old is BaseMaterial3D and old.albedo_texture != null and called.to_lower().ends_with("_skin"):
		m.shader = _file("skin.gdshader")
		m.set_shader_parameter("paint", old.albedo_texture)
		m.set_shader_parameter("pores", _file("skin.png"))
		m.set_shader_parameter("tone", old.albedo_color)
		m.set_shader_parameter("roots", Color(wardrobe["hair"]))
		m.set_shader_parameter("pore_tiles", float(SKIN_SPAN.get(called.get_slice("_", 0).to_lower(), .53)) / .055)
		if called.ends_with("_Face_Skin"):
			_paint_face(m, who)
		if old.normal_enabled and old.normal_texture != null:
			m.set_shader_parameter("bumps", old.normal_texture)
			m.set_shader_parameter("bumpy", .8)
	elif called == "Human.teeth_base" and old is BaseMaterial3D:
		var t: BaseMaterial3D = old.duplicate()
		t.albedo_color = Color(.62, .56, .50)        # inside a mouth it is never studio white
		t.roughness = .45
		_made[key] = t
		return t
	elif OTHERS.has(who) and called in ["Scalp hair", "Hair tied", "Hair cards"]:
		m.shader = _file("hair.gdshader")
		var wavy: bool = who == "vikram" and called == "Scalp hair"
		m.set_shader_parameter("strands", _file("curls.png" if wavy else "strands.png"))
		m.set_shader_parameter("kind", 1 if called == "Hair cards" else 0)
		m.set_shader_parameter("dye", Color(wardrobe["hair"]))
		m.set_shader_parameter("spread", .30)
		m.set_shader_parameter("curly", 1.0 if wavy else 0.0)
		m.set_shader_parameter("tiles", Vector2(8, 8) if wavy else (Vector2(12, 3) if who == "bintang" else Vector2(7, 1.1)))
		if who == "amara" and called == "Scalp hair":
			m.set_shader_parameter("rows", 55.0)
	elif called in ["Hair strands", "Tariq_HairMat", "Jian_GameHair_Mat"]:
		m.shader = _file("hair.gdshader")
		var cards := called == "Jian_GameHair_Mat"
		m.set_shader_parameter("strands", _file("curls.png" if tariq else "strands.png"))
		m.set_shader_parameter("dye", Color("191615") if tariq else Color("131112"))
		m.set_shader_parameter("kind", 1 if cards else 0)
		m.set_shader_parameter("curly", 1.0 if tariq else 0.0)
		m.set_shader_parameter("tiles", Vector2(17, 17) if tariq else Vector2(7, 1.1))
	else:
		m = null
	_made[key] = m
	return m

static func _paint_face(m: ShaderMaterial, who: String) -> void:
	who = who.trim_suffix("_gpt")
	if not FACES.has(who):
		return
	var f: Array = FACES[who]
	m.set_shader_parameter("face", _file("faces/%s.jpg" % who))
	m.set_shader_parameter("face_lines", _file("faces/%s_d.png" % who))
	m.set_shader_parameter("face_at", Vector4(f[0], f[1], f[2], f[3]))
	m.set_shader_parameter("face_metres", f[4])
