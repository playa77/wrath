# Version: 0.2.0 | 2026-12-31
## Bit-exact port of CPython 3.12 random.Random (MT19937): seeding, draws,
## and state format. Validated against tools/gen_rng_fixtures.py vectors.
class_name Mt19937
extends RefCounted

const N := 624
const MATRIX_A := 0x9908b0df
const UPPER_MASK := 0x80000000
const LOWER_MASK := 0x7fffffff

var mt := []          # N words, each 0..2^32-1
var mti := N          # index; N means "regenerate block on next draw"

func _init(seed: int) -> void:
	for i in N:
		mt.append(0)
	var words := _seed_words(seed)
	_init_by_array(words)

static func _seed_words(seed: int) -> Array:
	var a := seed if seed >= 0 else -seed   # CPython uses abs(int)
	var words: Array = []
	while a > 0:
		words.append(a & 0xffffffff)
		a >>= 32
	if words.is_empty():
		words.append(0)
	return words

func _init_genrand(s: int) -> void:
	## CPython init_genrand: fills the whole state via the Knuth
	## multiplicative recurrence (uint32 wraparound). init_by_array always
	## calls this with 19650218 first — the mixing loops below do NOT start
	## from a zeroed array.
	var prev: int = s
	mt[0] = prev
	for kk in range(1, N):
		prev = (1812433253 * (prev ^ (prev >> 30)) + kk) & 0xffffffff
		mt[kk] = prev

func _init_by_array(key: Array) -> void:
	var i := 1
	var j := 0
	var k := maxi(N, key.size())
	_init_genrand(19650218)
	while k > 0:
		mt[i] = ((mt[i] ^ ((mt[i - 1] ^ (mt[i - 1] >> 30)) * 1664525)) + key[j] + j) & 0xffffffff
		i += 1
		j += 1
		if i >= N:
			mt[0] = mt[N - 1]
			i = 1
		if j >= key.size():
			j = 0
		k -= 1
	k = N - 1
	while k > 0:
		mt[i] = ((mt[i] ^ ((mt[i - 1] ^ (mt[i - 1] >> 30)) * 1566083941)) - i) & 0xffffffff
		i += 1
		if i >= N:
			mt[0] = mt[N - 1]
			i = 1
		k -= 1
	mt[0] = 0x80000000
	mti = N

func _regenerate() -> void:
	for i in N:
		var y: int = (mt[i] & UPPER_MASK) | (mt[(i + 1) % N] & LOWER_MASK)
		var nxt := y >> 1
		if (y & 1) != 0:
			nxt ^= MATRIX_A
		mt[i] = mt[(i + 397) % N] ^ nxt
	mti = 0

func genrand_int32() -> int:
	if mti >= N:
		_regenerate()
	var y: int = mt[mti]
	mti += 1
	y ^= y >> 11
	y ^= (y << 7) & 0x9d2c5680
	y &= 0xffffffff
	y ^= (y << 15) & 0xefc60000
	y &= 0xffffffff
	y ^= y >> 18
	return y

func getrandbits(k: int) -> int:
	assert(k >= 1 and k <= 32, "getrandbits supports 1..32 in this port")
	return genrand_int32() >> (32 - k)

## Python int.bit_length(): bits needed to represent n (0 → 0). Inlined as a
## private helper rather than PyCompat.bit_length so this file compiles in
## isolation (headless -s runs cannot resolve class_name globals, and this
## task runs in a parallel-wave worktree that does not contain py_compat.gd).
## _randbelow only calls it with n >= 1.
static func _bit_length(n: int) -> int:
	var k := 0
	while n > 0:
		n >>= 1
		k += 1
	return k

func _randbelow(n: int) -> int:
	assert(n >= 1)
	var k := _bit_length(n)
	var r := getrandbits(k)
	while r >= n:
		r = getrandbits(k)
	return r

func randint(a: int, b: int) -> int:
	return a + _randbelow(b - a + 1)

func randrange(n: int) -> int:
	return _randbelow(n)

func getstate() -> Array:
	var out := mt.duplicate()
	out.append(mti)
	return out

func setstate(state: Array) -> void:
	assert(state.size() == N + 1)
	for i in N:
		mt[i] = int(state[i])
	mti = int(state[N])
