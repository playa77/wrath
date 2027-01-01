# Version: 0.3.0-dev | 2027-01-01
## Paced presentation event queue. Events are stamped with cumulative ready
## times when pushed: every MSG blocks time_lag*150 ms after becoming ready,
## every COMBAT blocks time_lag*75 ms, all other kinds block 0 ms. The
## time_lag captured at push time decides the block, so set_time_lag only
## affects subsequently pushed events.
class_name EventQueue
extends RefCounted

const MSG_BLOCK_MS := 150.0
const COMBAT_BLOCK_MS := 75.0
const MIN_LAG := 0
const MAX_LAG := 9

var time_lag: int

var _now_ms: float = 0.0
var _cursor_ms: float = 0.0
## Entries are {"ready_at": float, "event": Variant} in push order.
var _queue: Array = []


func _init(p_time_lag: int = 4) -> void:
	time_lag = clampi(p_time_lag, MIN_LAG, MAX_LAG)


## Clamp 0..9; affects events pushed afterwards, never ones already queued.
func set_time_lag(value: int) -> void:
	time_lag = clampi(value, MIN_LAG, MAX_LAG)


## Enqueue copies of the events in order, stamped against the running
## cumulative schedule (each event is stamped before adding its own block to
## the cursor). Invariant: a batch pushed after the queue has drained starts
## no earlier than the current clock, so idle frames (time_lag reading time,
## thinking pauses) never make a fresh batch all ready at once.
func push(events: Array) -> void:
	if _queue.is_empty():
		_cursor_ms = maxf(_cursor_ms, _now_ms)
	for event in events:
		var ready_at: float = _cursor_ms
		_queue.append({"ready_at": ready_at, "event": _copy_event(event)})
		_cursor_ms = ready_at + _block_ms(event)


## Advance the clock by dt_ms and pop every event whose ready time has
## arrived, preserving order.
func advance(dt_ms: float) -> Array:
	_now_ms += maxf(dt_ms, 0.0)
	var out: Array = []
	while not _queue.is_empty() and float(_queue[0]["ready_at"]) <= _now_ms + 0.000000001:
		var entry: Dictionary = _queue.pop_front()
		out.append(entry["event"])
	return out


func pending_count() -> int:
	return _queue.size()


func is_empty() -> bool:
	return _queue.is_empty()


## Drop all pending events and reset the schedule/clock to a consistent zero
## origin so a later push paces from the fresh clock (ledger T6).
func clear() -> void:
	_queue.clear()
	_cursor_ms = 0.0
	_now_ms = 0.0


func _copy_event(event: Variant) -> Variant:
	var kind: int = typeof(event)
	if kind == TYPE_DICTIONARY or kind == TYPE_ARRAY:
		return event.duplicate(true)
	return event


func _block_ms(event: Variant) -> float:
	if typeof(event) != TYPE_DICTIONARY:
		return 0.0
	var kind: Variant = (event as Dictionary).get("kind", "")
	if kind == "MSG":
		return float(time_lag) * MSG_BLOCK_MS
	if kind == "COMBAT":
		return float(time_lag) * COMBAT_BLOCK_MS
	return 0.0
