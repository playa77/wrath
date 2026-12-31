# Version: 0.2.0 | 2026-12-31
extends "res://tests/harness/base_test.gd"

const PyCompat := preload("res://sim/py_compat.gd")

func test_floor_div() -> void:
	t.eq(PyCompat.py_floor_div(7, 2), 3, "positive")
	t.eq(PyCompat.py_floor_div(-7, 2), -4, "negative numerator (Python floors)")
	t.eq(PyCompat.py_floor_div(7, -2), -4, "negative denominator")
	t.eq(PyCompat.py_floor_div(-7, -2), 3, "both negative")
	t.eq(PyCompat.py_floor_div(0, 5), 0, "zero")

func test_banker_round() -> void:
	t.eq(PyCompat.banker_round(2.5), 2, "tie to even (down)")
	t.eq(PyCompat.banker_round(3.5), 4, "tie to even (up)")
	t.eq(PyCompat.banker_round(-2.5), -2, "negative tie")
	t.eq(PyCompat.banker_round(2.4), 2, "below tie")
	t.eq(PyCompat.banker_round(2.6), 3, "above tie")
	t.eq(PyCompat.banker_round(-2.6), -3, "negative below tie")

func test_true_division() -> void:
	t.eq(PyCompat.py_div(1, 3), 1.0 / 3.0, "float semantics")
	t.eq(PyCompat.py_div(7, 2), 3.5, "non-truncating")

func test_tuple_compare() -> void:
	t.is_true(PyCompat.cmp_tuples([1, "a"], [1, "b"]), "second element decides")
	t.is_true(PyCompat.cmp_tuples([0, "z"], [1, "a"]), "first element decides")
	t.is_true(not PyCompat.cmp_tuples([1, "a"], [1, "a"]), "equal is not less")
	t.is_true(PyCompat.cmp_tuples([1], [1, 0]), "prefix is less")

func test_bit_length() -> void:
	t.eq(PyCompat.bit_length(0), 0)
	t.eq(PyCompat.bit_length(1), 1)
	t.eq(PyCompat.bit_length(100), 7)
	t.eq(PyCompat.bit_length(4294967295), 32)

func test_parse_dice() -> void:
	t.eq(PyCompat.parse_dice("1d3"), [1, 3])
	t.eq(PyCompat.parse_dice("2d10"), [2, 10])
