class_name Relics
## Every relic that exists: an explicit list (a directory scan does not survive an export).

const TIER_COLOR := {
	&"common": Color.WHITE,
	&"uncommon": Color(0.2, 0.85, 0.4),
	&"rare": Color(1.0, 0.8, 0.2),
	&"chaotic": Color(0.7, 0.2, 0.8),
}

const ALL: Array[Script] = [
	preload("res://game/relics/deep_tank_relic.gd"),
	preload("res://game/relics/wide_bore_relic.gd"),
	preload("res://game/relics/quick_pull_relic.gd"),
	preload("res://game/relics/heavy_shot_relic.gd"),
	preload("res://game/relics/fast_trigger_relic.gd"),
	preload("res://game/relics/backdraft_relic.gd"),
	preload("res://game/relics/intake_relic.gd"),
	preload("res://game/relics/long_reach_relic.gd"),
	preload("res://game/relics/featherweight_relic.gd"),
	preload("res://game/relics/salvo_pump_relic.gd"),
	preload("res://game/relics/footing_spray_relic.gd"),
	preload("res://game/relics/soft_touch_relic.gd"),
	preload("res://game/relics/wide_coat_relic.gd"),
	preload("res://game/relics/mortar_relic.gd"),
	preload("res://game/relics/jet_relic.gd"),
	preload("res://game/relics/mix_catalyst_relic.gd"),
	preload("res://game/relics/altitude_amp_relic.gd"),
	preload("res://game/relics/magnetic_bore_relic.gd"),
	preload("res://game/relics/ember_cadence_relic.gd"),
	preload("res://game/relics/rime_cadence_relic.gd"),
	preload("res://game/relics/arc_cadence_relic.gd"),
	preload("res://game/relics/flash_set_relic.gd"),
	preload("res://game/relics/siphon_momentum_relic.gd"),
	preload("res://game/relics/thermal_siphon_relic.gd"),
	preload("res://game/relics/draft_stabilizer_relic.gd"),
	preload("res://game/relics/airbrake_siphon_relic.gd"),
	preload("res://game/relics/rebound_charge_relic.gd"),
	preload("res://game/relics/spanning_ribbon_relic.gd"),
	preload("res://game/relics/scatter_cluster_relic.gd"),
	preload("res://game/relics/ricochet_glob_relic.gd"),
	preload("res://game/relics/echo_nozzle_relic.gd"),
	preload("res://game/relics/alchemist_press_relic.gd"),
	preload("res://game/relics/overpressure_relic.gd"),
	preload("res://game/relics/volatile_sparks_relic.gd"),
	preload("res://game/relics/slick_surge_relic.gd"),
	preload("res://game/relics/skyhook_recoil_relic.gd"),
	preload("res://game/relics/compactor_core_relic.gd"),
	preload("res://game/relics/blast_core_relic.gd"),
]

static var _by_id := {}


## A new relic of that id, null when there is none.
static func make(id: StringName) -> Relic:
	if _by_id.is_empty():
		for s in ALL:
			_by_id[(s.new() as Relic).id()] = s
	return (_by_id[id] as Script).new() if _by_id.has(id) else null


static func ids() -> Array[StringName]:
	make(&"")
	var out: Array[StringName] = []
	out.assign(_by_id.keys())
	return out
