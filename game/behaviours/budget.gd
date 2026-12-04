class_name Budget
## How many chain effects may start each second, of each kind. A request past the cap waits for the next second; none
## is dropped. Keeps a chain reaction from costing a frame everything at once.

const CAPS := {&"blast": 20, &"body": 30, &"weld": 20, &"steam": 20}

static var _since := -1.0 ## when this second's count began
static var _used := {}
static var _waiting: Array = [] ## [kind, Callable]


## Runs `do` now, or as soon as `kind` has room again.
static func ask(kind: StringName, do: Callable) -> void:
	_roll()
	if _waiting.is_empty() and _used.get(kind, 0) < CAPS.get(kind, 1000000):
		_used[kind] = _used.get(kind, 0) + 1
		do.call()
		return
	_waiting.append([kind, do])
	if _waiting.size() == 1:
		_wake()


static func waiting() -> int:
	return _waiting.size()


static func _roll() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _since >= 1.0: # a second from the first use, not the clock's: no two full counts inside one second
		_since = now
		_used.clear()


static func _wake() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var left := _since + 1.0 - Time.get_ticks_msec() / 1000.0 + 0.01
	tree.create_timer(left).timeout.connect(_flush)


static func _flush() -> void:
	_roll()
	var still: Array = []
	for w: Array in _waiting:
		if not (w[1] as Callable).is_valid():
			continue
		if _used.get(w[0], 0) < CAPS.get(w[0], 1000000):
			_used[w[0]] = _used.get(w[0], 0) + 1
			(w[1] as Callable).call()
		else:
			still.append(w)
	_waiting = still
	if not _waiting.is_empty():
		_wake()
