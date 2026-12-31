class_name PerfClock
extends RefCounted
## Opt-in, zero-cost-when-off CPU timeline for frame-time work. Each marked function calls PerfClock.mark(&"name")
## at entry; time between consecutive marks is charged to the earlier name, so script and engine time both show
## up with no begin/end pairs to get wrong on early returns. Off unless FCT_PERF=1 or --perf is passed.

static var on := false
static var _last := 0
static var _last_name := &""
static var _total := {} # StringName -> usec
static var _calls := {} # StringName -> count
static var _max := {} # StringName -> usec
static var trace: Array = [] # recent [name, usec] marks for timeline debugging
static var last_name: StringName = &""
static var last_usec := 0


static func boot() -> void:
	if on:
		return
	if OS.get_environment("FCT_PERF") == "1":
		on = true
	for a in OS.get_cmdline_user_args():
		if a == "--perf":
			on = true


static func mark(name: StringName) -> void:
	if not on:
		return
	var now := Time.get_ticks_usec()
	if _last != 0:
		var dt := now - _last
		var prev := _last_name
		_total[prev] = int(_total.get(prev, 0)) + dt
		_calls[prev] = int(_calls.get(prev, 0)) + 1
		if dt > int(_max.get(prev, 0)):
			_max[prev] = dt
		last_name = prev
		last_usec = dt
	_last = now
	_last_name = name
	trace.append([name, now])
	if trace.size() > 400:
		trace = trace.slice(trace.size() - 200)


## Clears the accumulator and restarts the timeline at `first`.
static func reset(first: StringName = &"") -> void:
	_total.clear()
	_calls.clear()
	_max.clear()
	_last = 0
	_last_name = &""
	if first != &"":
		mark(first)


static func report() -> Dictionary:
	var out := {}
	for k: StringName in _total:
		out[String(k)] = {"ms": float(_total[k]) / 1000.0, "calls": int(_calls.get(k, 0)), "max_ms": float(_max.get(k, 0)) / 1000.0}
	return out
