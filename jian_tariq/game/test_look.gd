extends SceneTree
# Everybody's clothes, skin and hair: dressed on every body, tinted in mirror matches, never read by the fight.
var bad := 0
func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: bad += 1
func _initialize(): call_deferred("go")
func body(id: String, mirror := false) -> Fighter:
	var f := Fighter.new()
	f.roster_id = id
	f.model_path = StanceData.ROSTER[id]["model"]
	f.mirror_tint = mirror
	root.add_child(f)
	return f
func looks(f: Fighter) -> Dictionary:
	var out := {}
	for n in f._find_all(f._model_root):
		if n is MeshInstance3D and n.mesh != null:
			for s in n.mesh.get_surface_count():
				out[String(n.mesh.surface_get_material(s).resource_name)] = n.get_active_material(s)
	return out
func go() -> void:
	for id in ["jian", "tariq"]:
		var plain := looks(body(id))
		var other := looks(body(id, true))
		var want: Array = ["Human.body", "Human.ears", "Human.lips"]
		want += ["Washed black cotton", "Raw linen", "Hemp", "Umber trousers", "Knotted silk", "Jian_Shoes_Game", "Hair strands", "Jian_GameHair_Mat"] if id == "jian" else ["Tariq_SlateCargo", "Tariq_CharcoalTee", "Tariq_RustVest", "Tariq_HandWraps", "Tariq_BoxingBoots", "Tariq_HairMat"]
		for w in want:
			if w == "Tariq_HairMat":
				continue      # shared with his eyebrows, looked at below
			check(plain.get(w) is ShaderMaterial, "%s wears %s" % [id, w])
			if FighterLook.CLOTH.has(w):
				check(plain[w].get_shader_parameter("tint").a == 0.0 and other[w].get_shader_parameter("tint").a > .3, "%s: a mirror match dyes %s" % [id, w])
	var t := body("tariq")
	for n in t._find_all(t._model_root):
		if n is MeshInstance3D and "short02" in String(n.name):
			check(n.get_active_material(0) is ShaderMaterial and n.mesh.surface_get_array_len(0) > 10000, "tariq has layered hair")
	for id in ["jian", "tariq"]:
		var f := body(id)
		check(f._flex_targets.size() == 6 and f._flex_targets.values().all(func(l): return l.size() >= 1), "%s: elbows, knees and hips still shape the cloth" % id)
	for id in FighterLook.OTHERS:
		var one := looks(body(id))
		var twin := looks(body(id, true))
		check(one.has("Scalp hair") and one["Scalp hair"] is ShaderMaterial, "%s has layered hair" % id)
		for w in FighterLook.OTHERS[id]:
			if w != "hair":
				check(one.get(w) is ShaderMaterial and one[w].get_shader_parameter("tint").a == 0.0 and twin[w].get_shader_parameter("tint").a > .3, "%s wears %s, dyed in a mirror match" % [id, w])
		for w in one:
			if String(w).to_lower().ends_with("_skin") and one[w] is BaseMaterial3D:
				check(one[w].albedo_texture == null, "%s: %s is dressed" % [id, w])
	for id in StanceData.ROSTER:
		check(FighterLook.fits(StanceData.ROSTER[id]["model"]), "%s has a look" % id)
	for id in ["nadia", "bintang"]:
		var spirit := body(id)
		MasterGhost.paint(spirit, Color.WHITE)
		check(looks(spirit).values().all(func(m): return m is ShaderMaterial and m.next_pass != null), "a master's ghost can take %s's body" % id)
		if id == "nadia":
			check(looks(spirit)["Hair cards"].get_shader_parameter("cards") == true, "the ghost's loose hair keeps its strands")
	var g := body("jian")
	var mats := MasterGhost.paint(g, Color.WHITE)
	check(looks(g).values().all(func(m): return m is ShaderMaterial and m.next_pass != null) and mats.size() > 10, "a ghost can still take Jian's body")
	print("LOOK ", "PASS" if bad == 0 else "FAIL %d" % bad)
	for i in 3: await process_frame
	quit(bad)
