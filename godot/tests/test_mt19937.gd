# Version: 0.2.0 | 2026-12-31
extends "res://tests/harness/base_test.gd"

const Mt19937 := preload("res://sim/mt19937.gd")

const FIXTURE := "res://tests/fixtures/rng_vectors.json"

func test_vectors_match_cpython() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	for case in data["cases"]:
		var mt := Mt19937.new(int(case["seed"]))
		for key in ["d100", "randint_1_3", "randint_1_6", "randrange_1",
				"randrange_16", "randrange_17", "randrange_32", "randrange_100",
				"getrandbits_1", "getrandbits_7", "getrandbits_32"]:
			for want in case[key]:
				var got: int
				match key:
					"d100": got = mt.randint(1, 100)
					"randint_1_3": got = mt.randint(1, 3)
					"randint_1_6": got = mt.randint(1, 6)
					"randrange_1": got = mt.randrange(1)
					"randrange_16": got = mt.randrange(16)
					"randrange_17": got = mt.randrange(17)
					"randrange_32": got = mt.randrange(32)
					"randrange_100": got = mt.randrange(100)
					"getrandbits_1": got = mt.getrandbits(1)
					"getrandbits_7": got = mt.getrandbits(7)
					"getrandbits_32": got = mt.getrandbits(32)
				t.eq(got, int(want), "seed %s key %s" % [case["seed"], key])
		# mid-state snapshot + restore continuation
		var state: Array = mt.getstate()
		var want_state: Array = case["state_mid"]["internal"]
		t.eq(state, want_state.map(func(x): return int(x)), "state snapshot seed %s" % case["seed"])
		for want in case["after_setstate"]:
			t.eq(mt.randint(1, 100), int(want), "post-snapshot continuation")
		mt.setstate(want_state.map(func(x): return int(x)))
		for want in case["after_setstate"]:
			t.eq(mt.randint(1, 100), int(want), "post-restore continuation")
