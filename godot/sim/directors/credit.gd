# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/credit.py: constrained letters of credit,
## checked before mutation (BR-7/OQ-9). Handler convention: each verb takes
## (engine, args Dictionary) and returns an Array of events or a single
## error record (Dictionary carrying __err__).
##
## apportion is pure and static for tests/reuse. Python raises through
## require; the port returns either the Array of integer lots (floor
## division via PyCompat.py_floor_div, never raw int /) or the DomainError
## record. deposit propagates an error record unchanged. Amount gates mirror
## Python's `type(amount) == int` (bool/float/string/null rejected); member
## lookups guard the type before Support.member's row["id"] == mid scan to
## avoid GDScript cross-type == script errors.
class_name CreditDirector
extends RefCounted

const DIRECTOR_NAME := "credit"

const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const PyCompat := preload("res://sim/py_compat.gd")
const Support := preload("res://sim/support.gd")


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


static func _bad_args(e, detail: String) -> Dictionary:
	return Errors.domain("", e.text("bad_args") + " " + detail)


## CPython's TypeError text for missing keyword-bound positional parameters.
static func _missing_args(e, handler: String, names: Array) -> Dictionary:
	var parts: Array = []
	for name in names:
		parts.append("'%s'" % name)
	var message: String
	if parts.size() == 1:
		message = "%s() missing 1 required positional argument: %s" % [
			handler, parts[0]
		]
	else:
		var joined: String = str(parts[0])
		for i in range(1, parts.size()):
			joined += " and " if i == parts.size() - 1 else ", "
			joined += str(parts[i])
		message = "%s() missing %d required positional arguments: %s" % [
			handler, parts.size(), joined
		]
	return _bad_args(e, message)


## Python member lookup: reject non-scalar ids before Support.member's
## row["id"] == mid scan so GDScript never raises a cross-type == error.
## int/float numeric equality is preserved; null defaults to the first
## expedition member (Support.member's own default).
static func _member(e, mid: Variant) -> Variant:
	var t := typeof(mid)
	if t != TYPE_NIL and t != TYPE_INT and t != TYPE_FLOAT:
		return Errors.domain("", "runtime_unknown_member")
	return Support.member(e, mid)


## Pure BR-7 ceiling gates (inclusive) exposed for scalar unit coverage
## without GameState-injected fixtures.
static func treasury_within_cap(treasury: int, amount: int, cap: int) -> bool:
	return treasury + amount <= cap


static func credit_within_cap(credit: int, lot: int, cap: int) -> bool:
	return credit + lot <= cap


## Port of credit.withdraw: check member credit and treasury cap before
## mutating; emit the new treasury.
func withdraw(e, args: Dictionary = {}) -> Variant:
	var missing: Array = []
	if not args.has("member"):
		missing.append("member")
	if not args.has("amount"):
		missing.append("amount")
	if not missing.is_empty():
		return _missing_args(e, "withdraw", missing)
	var member: Variant = args.get("member", null)
	var amount: Variant = args.get("amount", null)
	var m_v: Variant = _member(e, member)
	if _is_error(m_v):
		return m_v
	var m: Dictionary = m_v
	var exp: Dictionary = e.s["expedition"]
	var valid_amount: bool = typeof(amount) == TYPE_INT
	var amount_int := 0
	if valid_amount:
		amount_int = int(amount)
		valid_amount = amount_int >= 0
	var err: Dictionary = Support.require(valid_amount, "runtime_invalid_amount")
	if not err.is_empty():
		return err
	err = Support.require(
		amount_int <= int(m["credit"]), "runtime_insufficient_credit"
	)
	if not err.is_empty():
		return err
	err = Support.require(
		treasury_within_cap(
			int(exp["treasury"]), amount_int, int(e.rules["treasury_cap"])
		),
		e.text("overflow"),
	)
	if not err.is_empty():
		return err
	m["credit"] = int(m["credit"]) - amount_int
	exp["treasury"] = int(exp["treasury"]) + amount_int
	return [Events.state({"treasury": exp["treasury"]})]


## Port of credit.apportion: subtract a per-head fee from the amount, then
## floor each share of the net. Returns the Array of int lots, or the
## DomainError record when a require fails. Python's check order is kept:
## fee coverage precedes the positive-share-sum gate.
static func apportion(amount: int, shares: Array, fee: int) -> Variant:
	var net: int = amount - shares.size() * fee
	if net < 0:
		return Errors.domain("", "runtime_deposit_does_not_cover_fees")
	var total := 0
	for v in shares:
		total += int(v)
	if total <= 0:
		return Errors.domain("", "runtime_no_deposit_shares")
	var lots: Array = []
	for v in shares:
		lots.append(PyCompat.py_floor_div(net * int(v), total))
	return lots


## Port of credit.deposit: validate party and amount, apportion lots by
## share_by_standing, reject a ceiling breach before mutating, then credit
## members and debit the treasury. party(e) has no living filter (all
## expedition members share).
func deposit(e, args: Dictionary = {}) -> Variant:
	if not args.has("amount"):
		return _missing_args(e, "deposit", ["amount"])
	var amount: Variant = args.get("amount", null)
	var exp: Dictionary = e.s["expedition"]
	var members: Array = Support.party(e)
	var err: Dictionary = Support.require(
		not members.is_empty(), e.text("no_party")
	)
	if not err.is_empty():
		return err
	var valid_amount: bool = typeof(amount) == TYPE_INT
	var amount_int := 0
	if valid_amount:
		amount_int = int(amount)
		valid_amount = (
			amount_int >= 0 and amount_int <= int(exp["treasury"])
		)
	err = Support.require(valid_amount, "runtime_invalid_amount")
	if not err.is_empty():
		return err
	if amount_int == 0:
		return []
	var fee: int = int(e.rules["deposit_fee"])
	var net: int = amount_int - members.size() * fee
	err = Support.require(net >= 0, "runtime_deposit_does_not_cover_fees")
	if not err.is_empty():
		return err
	var shares: Dictionary = e.data["starting_tables"][0]["share_by_standing"]
	var share_list: Array = []
	for row in members:
		var member_row: Dictionary = row
		share_list.append(int(shares[member_row["standing"]]))
	var lots_v: Variant = apportion(amount_int, share_list, fee)
	if _is_error(lots_v):
		return lots_v
	var lots: Array = lots_v
	var cap: int = int(e.rules["credit_cap"])
	var within_ceiling := true
	for i in members.size():
		var check_row: Dictionary = members[i]
		if not credit_within_cap(int(check_row["credit"]), int(lots[i]), cap):
			within_ceiling = false
			break
	err = Support.require(within_ceiling, "runtime_credit_ceiling_exceeded")
	if not err.is_empty():
		return err
	for i in members.size():
		var target: Dictionary = members[i]
		target["credit"] = int(target["credit"]) + int(lots[i])
	exp["treasury"] = int(exp["treasury"]) - amount_int
	return [Events.state({"deposited": amount_int, "lots": lots})]
