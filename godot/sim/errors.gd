# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/errors.py (spec §11): the four observable fault
## kinds, as records instead of exceptions. Python raises these; GDScript has
## no exceptions, so handlers RETURN a record and the engine core converts it
## into a single ERROR event and rolls the transaction back. A record is any
## Dictionary carrying "__err__"; handlers branch on that key.
##
## Field names follow the Python exceptions' attributes: DomainError carries
## verb/reason (Events.error reads them), ContentError carries file/row/why.
## SaveError and InvariantBreach carry only a message in Python (plain
## Exception args), so the port stores it under "msg".
class_name Errors
extends RefCounted


## Spec §11: a domain verb was rejected; reason is a runtime_* code or text id.
static func domain(verb: String, reason: String) -> Dictionary:
	return {"__err__": "DomainError", "verb": verb, "reason": reason}


## A content row violated the data contract. `row` may be a row id or label;
## `file` is coerced with str() exactly like Python's str(file).
static func content(file, row, why: String) -> Dictionary:
	return {"__err__": "ContentError", "file": str(file), "row": row, "why": why}


## Invalid or inaccessible save/backup; never partially apply a load.
static func save(msg: String) -> Dictionary:
	return {"__err__": "SaveError", "msg": msg}


## Development-only violation of aggregate invariants (an AssertionError
## subclass in Python; state.py raises it as "Game aggregate invariant failed").
static func invariant(msg: String) -> Dictionary:
	return {"__err__": "InvariantBreach", "msg": msg}
