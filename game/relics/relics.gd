class_name Relics
## Every relic that exists: an explicit list (a directory scan does not survive an export).

const ALL: Array[Script] = []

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
