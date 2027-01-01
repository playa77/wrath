# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"
const EventQueue := preload("res://presentation/event_queue.gd")

func _ev(kind: String, n: int) -> Dictionary:
	return {"kind": kind, "tick": n, "data": {}}

func test_order_and_pacing() -> void:
	var q = EventQueue.new(4)
	q.push([_ev("MSG", 1), _ev("COMBAT", 2), _ev("STATE", 3)])
	t.eq(q.pending_count(), 3, "queued")
	t.eq(q.advance(0.0).size(), 1, "first event ready at 0")
	t.eq(q.advance(599.0).size(), 0, "msg block is 600ms")
	t.eq(q.advance(1.0).size(), 1, "second ready at 600ms")
	t.eq(q.advance(299.0).size(), 0, "combat block is 300ms at lag 4")
	t.eq(q.advance(1.0).size(), 1, "third ready at 900ms")
	t.is_true(q.is_empty(), "drained")

func test_lag_zero_and_clear() -> void:
	var q = EventQueue.new(0)
	q.push([_ev("MSG", 1), _ev("COMBAT", 2), _ev("STATE", 3)])
	t.eq(q.advance(0.0).size(), 3, "all ready immediately at lag 0")
	q.push([_ev("MSG", 1)])
	q.clear()
	t.is_true(q.is_empty(), "clear empties queue")


func test_set_time_lag_changes_future_pacing() -> void:
	var q = EventQueue.new(4)
	q.set_time_lag(9)
	t.eq(q.time_lag, 9, "time lag updated")
	q.push([_ev("MSG", 1), _ev("STATE", 2)])
	t.eq(q.advance(0.0).size(), 1, "first ready")
	t.eq(q.advance(1349.0).size(), 0, "lag 9 msg block is 1350ms")
	t.eq(q.advance(1.0).size(), 1, "second ready after 1350ms")
	q.set_time_lag(99)
	t.eq(q.time_lag, 9, "clamped to 9")
	q.set_time_lag(-5)
	t.eq(q.time_lag, 0, "clamped to 0")


func test_push_copies_events_and_cursor_continues_across_pushes() -> void:
	var q = EventQueue.new(4)
	var source := _ev("MSG", 1)
	q.push([source])
	source["tick"] = 99
	(source["data"] as Dictionary)["mutated"] = true
	var first: Array = q.advance(0.0)
	t.eq(first.size(), 1, "one ready")
	t.eq(first[0]["tick"], 1, "queued event is a copy")
	t.eq(first[0]["data"], {}, "nested data copied")
	q.push([_ev("STATE", 2)])
	t.eq(q.advance(599.0).size(), 0, "cursor continues after popped MSG")
	t.eq(q.advance(1.0).size(), 1, "next event ready after previous block")


func test_shared_ready_time_preserves_order() -> void:
	var q = EventQueue.new(4)
	q.push([_ev("STATE", 1), _ev("STATE", 2), _ev("MSG", 3)])
	var ready: Array = q.advance(0.0)
	t.eq(ready.size(), 3, "zero-block events share ready time 0")
	t.eq(ready[0]["tick"], 1, "first in order")
	t.eq(ready[1]["tick"], 2, "second in order")
	t.eq(ready[2]["tick"], 3, "third in order")
	t.is_true(q.is_empty(), "queue drained")


func test_idle_gap_rebases_cursor_before_stamping() -> void:
	var q = EventQueue.new(4)
	for i in 500:
		q.advance(16.0)
	t.is_true(q.is_empty(), "idle clock advances with no pending events")
	q.push([_ev("MSG", 1), _ev("MSG", 2), _ev("STATE", 3)])
	t.eq(q.advance(0.0).size(), 1, "first event ready at advance(0) after idle gap")
	t.eq(q.advance(599.0).size(), 0, "second waits a full MSG block")
	t.eq(q.advance(1.0).size(), 1, "second ready after time_lag*150")
	t.eq(q.advance(599.0).size(), 0, "third waits the second MSG block")
	t.eq(q.advance(1.0).size(), 1, "third ready after second block")
	t.is_true(q.is_empty(), "all paced events drained")


func test_clear_resets_cursor_and_clock_schedule() -> void:
	var q = EventQueue.new(4)
	q.advance(5000.0)
	q.push([_ev("MSG", 1), _ev("MSG", 2)])
	q.clear()
	t.is_true(q.is_empty(), "clear empties pending events")
	q.push([_ev("MSG", 3), _ev("STATE", 4)])
	t.eq(q.advance(0.0).size(), 1, "first event ready after clear reset")
	t.eq(q.advance(599.0).size(), 0, "state waits first MSG block after clear")
	t.eq(q.advance(1.0).size(), 1, "state ready one MSG block after clear")
