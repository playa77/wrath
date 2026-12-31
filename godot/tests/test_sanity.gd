# Version: 0.2.0 | 2026-12-31
extends "res://tests/harness/base_test.gd"

func test_runner_works() -> void:
	t.eq(1 + 1, 2, "arithmetic")
	t.is_true(true, "truth")
