extends SceneTree
## Focused headless verification of the elemental hazard & toy VFX: asset and shader contract, textured VFX on all
## 19 props, proxy / encased / cleared shutdown, per-pool oil freeze, surface alignment and state transitions.
## Run with: godot --headless --path . --script res://tests/verify_elemental_vfx.gd

const HAZARDS: Array[String] = ["lava_pool", "arc_pylon", "electrified_grate", "cryo_vent", "steam_leak",
	"oil_seep", "suspended_load", "thorn_vines"]
const SCENE_TOYS: Array[String] = ["blazing_brazier", "campfire_toy", "ship_boiler_toy", "spark_box_toy",
	"heavy_battery_toy", "rubber_bumper_toy", "cryo_tank_toy", "ice_core_toy", "fuel_drum_toy"]
const SCRIPT_TOYS: Array[String] = ["pressure_tank_toy", "wind_fan_toy"]
const TEXTURES: Array[String] = ["flame_tongue", "ember_spark", "electric_zap", "snowflake_crystal", "oil_droplet",
	"briar_spore", "steam_streak", "lava_crust_noise", "oil_ripple_noise"]
const FROST := {&"temperature": -40.0, &"frost": 1.0}
const FIRE := {&"temperature": 700.0, &"fire_strength": 0.95}

var _failures: Array[String] = []
var _checks := 0
var _started := false


func _process(_dt: float) -> bool:
	if not _started:
		_started = true
		_run_all()
	return false


func _run_all() -> void:
	_test_assets()
	_test_live_props()
	_test_proxies_and_shutdown()
	_test_encased()
	_test_oil_isolation()
	_test_alignment()
	_test_transitions()
	await _test_arcs_and_atmosphere()
	if _failures.is_empty():
		print("ALL CHECKS PASSED (%d assertions)" % _checks)
		quit(0)
	else:
		printerr("VERIFICATION FAILED (%d failure(s)):" % _failures.size())
		for msg in _failures:
			printerr("  - " + msg)
		quit(1)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)


func _make(id: String) -> Node3D:
	if HAZARDS.has(id):
		var h: WorldHazard = load("res://game/world/hazards/%s_hazard.gd" % id).new()
		if id == "suspended_load":
			(h as SuspendedLoadHazard).set_fuel_variant(true)
		return h
	if SCRIPT_TOYS.has(id):
		return load("res://game/world/toys/%s.gd" % id).new()
	return (load("res://game/world/toys/%s.tscn" % id) as PackedScene).instantiate()


func _spawn(id: String, proxy := false, encased := false) -> Node3D:
	var n := _make(id)
	if n is WorldHazard:
		(n as WorldHazard).setup(null, StringName(id), Vector3.UP, 0.0, proxy)
	else:
		(n as ToyProp).setup(null, Vector3.FORWARD, proxy)
		(n as ToyProp).encased = encased
	root.add_child(n)
	return n


func _all_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.append_array(HAZARDS)
	ids.append_array(SCENE_TOYS)
	ids.append_array(SCRIPT_TOYS)
	return ids


func _nodes(n: Node) -> Array[Node]:
	var out: Array[Node] = [n]
	for c in n.get_children():
		out.append_array(_nodes(c))
	return out


func _particles(n: Node) -> Array[GPUParticles3D]:
	var out: Array[GPUParticles3D] = []
	for c in _nodes(n):
		if c is GPUParticles3D:
			out.append(c)
	return out


func _emitting(n: Node, prefix := "") -> int:
	var count := 0
	for p in _particles(n):
		if p.emitting and String(p.name).begins_with(prefix):
			count += 1
	return count


func _active_rigs(n: Node) -> int:
	var count := 0
	for c in _nodes(n):
		if c is ElectricArcRig and (c as ElectricArcRig).active:
			count += 1
	return count


func _test_assets() -> void:
	for t in TEXTURES:
		var tex := load("res://game/look/vfx/textures/%s.png" % t) as Texture2D
		_check(tex != null and tex.get_width() <= 256 and tex.get_height() <= 256, "bad texture %s" % t)
	var dir := "res://game/look/vfx/shaders/"
	var surface := FileAccess.get_file_as_string(dir + "elemental_surface.gdshader")
	_check(surface.contains("ROUGHNESS = 0.40"), "surface shader needs ROUGHNESS = 0.40")
	_check(not surface.contains("ALPHA") and not surface.contains("atmo_apply_fog"), "surface shader must be opaque")
	var common := FileAccess.get_file_as_string(dir + "elemental_sprite_common.gdshaderinc")
	_check(common.contains("atmosphere_fog.gdshaderinc"), "sprite include must pull in fog")
	for kind in ["add", "mix"]:
		var src := FileAccess.get_file_as_string(dir + "elemental_sprite_%s.gdshader" % kind)
		_check(src.contains("blend_%s" % kind) and src.contains("atmo_eval_fog"), "sprite_%s contract" % kind)


func _test_live_props() -> void:
	var ids := _all_ids()
	_check(ids.size() == 19, "expected 19 props, got %d" % ids.size())
	for id in ids:
		var n := _spawn(id)
		_check(n.get_node_or_null(^"Vfx") != null, "%s has no Vfx node" % id)
		var ps := _particles(n)
		_check(not ps.is_empty(), "%s built no particles" % id)
		if id == "rubber_bumper_toy":
			_check(_emitting(n) == 0, "uncharged bumper must be quiet")
		else:
			_check(_emitting(n) > 0, "%s has no active emitter" % id)
		for p in ps:
			if p.name == &"Airflow": # the Vefects wind addon's emitter, with its own shaders
				var flow := p.material_override as ShaderMaterial
				_check(flow != null and flow.shader.resource_path.contains("Vefects"), "fan airflow is not the addon's")
				continue
			var mesh := p.draw_pass_1 as PrimitiveMesh
			var mat := mesh.material as ShaderMaterial if mesh != null else null
			_check(mat != null and mat.shader != null, "%s/%s has no ShaderMaterial" % [id, p.name])
			if mat != null:
				_check(mat.get_shader_parameter(&"sprite_tex") != null or mat.get_shader_parameter(&"noise_tex") != null,
					"%s/%s is untextured" % [id, p.name])
		if id in ["cryo_vent", "steam_leak"]:
			for c in _nodes(n.get_node(^"Vfx")):
				_check(not (c is MeshInstance3D and (c as MeshInstance3D).mesh is CylinderMesh),
					"%s still has a cone under Vfx" % id)
		var before := _nodes(n).size()
		n.call(&"_apply_mode")
		n.call(&"_apply_mode")
		_check(_nodes(n).size() == before, "%s duplicates nodes on repeated _apply_mode" % id)
		n.free()
	var steel := SuspendedLoadHazard.new()
	root.add_child(steel)
	_check(_particles(steel).is_empty(), "steel crate must have no VFX")
	steel.free()


func _test_proxies_and_shutdown() -> void:
	for id in _all_ids():
		var n := _spawn(id, true)
		var vfx := n.get_node_or_null(^"Vfx") as Node3D
		_check(vfx != null and not vfx.visible, "%s proxy Vfx visible" % id)
		_check(_emitting(n) == 0 and _active_rigs(n) == 0, "%s proxy has live VFX" % id)
		_check(_particles(n).is_empty(), "%s proxy built emitters" % id)
		n.free()
		var live := _spawn(id)
		if live is WorldHazard:
			(live as WorldHazard).setup(null, StringName(id), Vector3.UP, 0.0, true)
		else:
			(live as ToyProp).setup(null, Vector3.FORWARD, true)
		_check(_emitting(live) == 0 and _active_rigs(live) == 0, "%s stays live after going proxy" % id)
		live.free()
		var done := _spawn(id)
		done.call(&"mark_cleared" if done is WorldHazard else &"_deplete")
		_check(_emitting(done) == 0 and _active_rigs(done) == 0, "%s keeps VFX after clear/deplete" % id)


func _test_encased() -> void:
	for id: String in ["wind_fan_toy", "pressure_tank_toy", "spark_box_toy", "cryo_tank_toy", "fuel_drum_toy",
			"rubber_bumper_toy"]:
		var toy := _spawn(id, false, true) as ToyProp
		var vfx := toy.get_node(^"Vfx") as Node3D
		_check(not vfx.visible and _particles(toy).is_empty() and _active_rigs(toy) == 0, "%s leaks while encased" % id)
		toy.encased = false
		_check(vfx.visible and not _particles(toy).is_empty(), "%s did not wake on unencase" % id)
		if id == "rubber_bumper_toy":
			toy.call(&"charge")
		_check(_emitting(toy) > 0, "%s not emitting after unencase" % id)
		toy.encased = true
		_check(_emitting(toy) == 0 and not vfx.visible and _active_rigs(toy) == 0, "%s leaks when re-encased" % id)
		toy.free()


func _test_oil_isolation() -> void:
	var a := _spawn("oil_seep") as OilSeepHazard
	var b := _spawn("oil_seep") as OilSeepHazard
	a.receive_shot(Mat.ICE, FROST, Vector3.ZERO, Vector3.UP, Vector3.ZERO, false)
	_check(float(a._slick_mat.get_shader_parameter(&"freeze_mix")) == 1.0, "frozen seep freeze_mix")
	_check(float(b._slick_mat.get_shader_parameter(&"freeze_mix")) == 0.0, "other seep freeze_mix changed")
	_check(_emitting(a, "Fumes") + _emitting(a, "Bubbles") == 0 and _emitting(a, "Rime") == 1, "frozen seep emitters")
	_check(_emitting(b, "Fumes") + _emitting(b, "Bubbles") == 2 and _emitting(b, "Rime") == 0, "live seep emitters")
	a.free()
	b.free()


func _test_alignment() -> void:
	var paths := {"cryo_vent": ^"Vfx/FrostPlume", "steam_leak": ^"Vfx/SteamJet", "thorn_vines": ^"Vfx/Aligned"}
	for id: String in paths:
		var h := _make(id) as WorldHazard
		root.add_child(h)
		h.setup(null, &"t", Vector3.RIGHT, 0.0)
		var node := h.get_node_or_null(paths[id]) as Node3D
		_check(node != null and node.global_basis.y.normalized().dot(Vector3.RIGHT) > 0.99, "%s not aligned" % id)
		h.free()


func _test_transitions() -> void:
	var brazier := _spawn("blazing_brazier") as BlazingBrazier
	brazier._squall_grace = 1.0
	brazier._apply_lit_visuals()
	_check((brazier.get_node(^"Vfx/Flames") as GPUParticles3D).amount_ratio < 1.0, "squall does not sputter")
	brazier._squall_grace = 0.0
	brazier.lit = false
	_check(_emitting(brazier) == 0, "unlit brazier still emits")
	brazier.lit = true
	brazier.receive_shot(Mat.FUEL, {&"oil": 1.0}, Vector3.ZERO, Vector3.UP, Vector3.ZERO, false)
	brazier._tick_live(0.05)
	_check((brazier.get_node(^"Vfx/Flames") as GPUParticles3D).speed_scale > 1.5, "oil fuse does not flare")
	brazier.free()

	var grate := _spawn("electrified_grate") as ElectrifiedGrateHazard
	grate._siphon_payload()
	_check(_emitting(grate) == 0 and _active_rigs(grate) == 0, "discharged grate still arcs")
	grate.discharge_timer = 0.5
	grate._update_charge_visuals()
	_check(_emitting(grate) > 0 and _active_rigs(grate) == 1, "grate gives no re-energize warning")
	grate.discharge_timer = 0.0
	grate._update_charge_visuals()
	_check(_active_rigs(grate) == 1, "grate does not re-energize")
	grate.free()

	for id: String in ["cryo_vent", "steam_leak"]:
		var h := _spawn(id)
		h.set(&"plugged", true)
		h.call(&"_apply_mode")
		_check(_emitting(h) == 0, "plugged %s still emits" % id)
		h.set(&"plugged", false)
		h.call(&"_apply_mode")
		_check(_emitting(h) == 2, "unplugged %s does not resume" % id)
		h.free()

	var tank := _spawn("pressure_tank_toy") as PressureTankToy
	_check(_emitting(tank, "Valve") == 2 and _emitting(tank, "Frost") == 0, "unstable tank emitters")
	tank.receive_shot(Mat.ICE, FROST, Vector3.ZERO, Vector3.UP, Vector3.ZERO, false)
	_check(_emitting(tank, "Valve") == 0 and _emitting(tank, "Frost") == 2, "frosted tank emitters")
	tank.free()

	var brittle := _spawn("thorn_vines") as ThornVinesHazard
	brittle._make_brittle()
	_check(_emitting(brittle, "Rime") == 1 and _emitting(brittle, "Glints") == 1 and _emitting(brittle, "Spores") == 0,
		"brittle vines emitters")
	brittle.free()
	var burning := _spawn("thorn_vines") as ThornVinesHazard
	burning._ignite()
	_check(_emitting(burning, "Burn") == 3 and _emitting(burning, "Spores") == 0, "burning vines emitters")
	burning.free()

	var pad := _spawn("rubber_bumper_toy") as RubberBumperToy
	pad.charge()
	_check(_emitting(pad) == 1 and _active_rigs(pad) == 1, "charged bumper is quiet")
	pad._tick_live(RubberBumperToy.CHARGE_LIFE + 1.0)
	_check(_emitting(pad) == 0 and _active_rigs(pad) == 0, "spent bumper still sparks")
	pad.free()

	var shots := {
		"CarryFlames": [Mat.CHAR, FIRE], "CarryFlakes": [Mat.ICE, FROST], "CarryZaps": [Mat.RUBBLE, {&"charge": 1.0}],
		"CarryOil": [Mat.FUEL, {}], "CarrySpray": [Mat.WATER, {}],
	}
	var fan := _spawn("wind_fan_toy") as WindFanToy
	_check(_emitting(fan) == 1 and _emitting(fan, "Airflow") == 1, "idle fan should only show airflow")
	for prefix: String in shots:
		fan.receive_shot(shots[prefix][0], shots[prefix][1], Vector3.ZERO, Vector3.UP, Vector3.ZERO, false)
		var expected := 1 if prefix == "CarryZaps" else 2
		_check(_emitting(fan, prefix) >= 1 and _emitting(fan, "Carry") == expected, "fan carry %s" % prefix)
	fan._tick_live(WindFanToy.CARRY_DURATION + 0.1)
	_check(_emitting(fan, "Carry") == 0, "carry stream outlives its timer")
	var holder := Player.new()
	fan._holder = holder
	fan._tick_live(0.1)
	_check(_emitting(fan) == 0, "held fan still emits")
	fan._holder = null
	holder.free()
	fan.free()


func _test_arcs_and_atmosphere() -> void:
	var pylon := _spawn("arc_pylon")
	var mist_holder := _spawn("cryo_vent")
	for _i in 30:
		await process_frame
	var drawn := 0
	for c in _nodes(pylon):
		if c is MeshInstance3D and c.get_parent() is ElectricArcRig and (c.mesh as ArrayMesh).get_surface_count() > 0:
			drawn += 1
	_check(drawn > 0, "arc rig never built a ribbon")

	var state := AtmosphereState.new()
	state.flood_level = 3.0
	state.sun_energy = 0.0
	ElementalVfx.update_atmosphere(state)
	var mist := (mist_holder.get_node(^"Vfx/FrostPlume/Mist") as GPUParticles3D).draw_pass_1 as PrimitiveMesh
	var flake := (mist_holder.get_node(^"Vfx/FrostPlume/Crystals") as GPUParticles3D).draw_pass_1 as PrimitiveMesh
	_check(is_equal_approx(float((mist.material as ShaderMaterial).get_shader_parameter(&"flood_y")), 2.9), "mist flood_y")
	_check(is_equal_approx(float((flake.material as ShaderMaterial).get_shader_parameter(&"daylight_scale")),
		ElementalVfx.NIGHT_FLOOR), "night readability floor")
	ElementalVfx.reset_atmosphere_defaults()
	pylon.free()
	mist_holder.free()
