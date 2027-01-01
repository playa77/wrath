# Version: 0.3.0-dev | 2027-01-01
extends "res://tests/harness/base_test.gd"
const Pacing := preload("res://presentation/pacing.gd")

func test_delay_endpoints_match_python() -> void:
	t.eq(Pacing.delay_seconds(0, 2), 0.0, "lag 0 no delay")
	t.eq(Pacing.delay_seconds(4, 2), 1.2, "lag 4 two messages")
	t.is_true(absf(Pacing.delay_seconds(9, 2) - 2.7) < 0.000001, "lag 9 two messages = 2.7")
	t.eq(Pacing.delay_seconds(4, 0), 0.0, "zero messages")


func test_delay_ms_rounds() -> void:
	t.eq(Pacing.delay_ms(0, 2), 0, "lag 0 zero ms")
	t.eq(Pacing.delay_ms(4, 2), 1200, "lag 4 two messages = 1200ms")
	t.eq(Pacing.delay_ms(9, 2), 2700, "lag 9 two messages = 2700ms")
