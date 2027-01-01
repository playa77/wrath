# Version: 0.2.0 | 2026-12-31
## Spec §5.0 / WP-1.5 (Godot port): fail-fast registry loading with
## oracle-locked load order and the C8 string lint. Mirrors
## src/cradle/platform/contentload.py — on any disagreement with the
## Python oracle the port is wrong, never the content. Documents are
## returned exactly as parsed (fresh structures; content files are never
## mutated). The Python-side freeze/thaw of the same data happens
## engine-side and is ported later with state.gd.
class_name ContentLoad
extends RefCounted

const PyCompat := preload("res://sim/py_compat.gd")

## Python ORDER: the load group sequence. Iteration order is contract —
## shop stock and ending-item lists are built from it downstream.
const ORDER := ["registries", "world", "scripts", "text", "presentation"]

## Python C8_BLOCKLIST: forbidden lexemes, verbatim.
const C8_BLOCKLIST := [
	"magic",
	"spell",
	"god",
	"divine",
	"undead",
	"zombie",
	"uncivilized peoples",
	"inferior race",
	"subhuman race",
]

## The most recent ContentError, rendered exactly like the Python class's
## __str__: "<file>: row <row>: <why>". GDScript has no exceptions, so every
## Python raise site records its message here and returns an empty/false
## result the caller can observe; "" means the last call succeeded.
static var last_error: String = ""


## Port of load_all: loads every *.json under content_dir in the oracle's
## exact order — group order ORDER, then relative-path order within each
## group — and validates envelopes and duplicate row ids along the way.
## Returns {} (with last_error set) instead of raising.
static func load_all(content_dir: String) -> Dictionary:
	last_error = ""
	if DirAccess.open(content_dir) == null:
		_fail(content_dir, "header", "content directory does not exist")
		return {}
	var rels: Array = []
	_collect_json(content_dir, "", rels)
	if rels.is_empty():
		_fail(content_dir, "header", "no content registries found")
		return {}
	# Python sorts rglob("*.json") by the key (ORDER.index(group), rel posix
	# path). world/scripts/** files belong to the "scripts" group, so they
	# load after every other world/** file — the order fixture locks this.
	var keyed: Array = []
	for rel in rels:
		var group_idx := _group_index(rel)
		if group_idx == -1:
			return {}
		keyed.append([group_idx, rel])
	keyed.sort_custom(func(a, b): return PyCompat.cmp_tuples(a, b))
	var loaded: Dictionary = {}
	for entry in keyed:
		var rel: String = entry[1]
		var doc: Variant = _read_registry(content_dir + "/" + rel, rel)
		if last_error != "":
			return {}
		loaded[rel] = doc
	return loaded


## Port of lint_strings: returns true when clean, false with last_error set
## instead of raising. Only text/ and presentation/ rows are visited, in
## load order.
static func lint_strings(regs: Dictionary, blocklist: Array = C8_BLOCKLIST) -> bool:
	last_error = ""
	for file in regs:
		var group := str(file).get_slice("/", 0)
		if group != "text" and group != "presentation":
			continue
		if not _visit(regs[file]["rows"], str(file), "rows", blocklist):
			return false
	return true


## Port of check_main (its argparse CLI wrapper stays Python-side): true
## when the pack loads and lints clean, false with last_error set. The
## error goes to stderr and the summary to stdout, as in Python. Python's
## summary also counts ANCHOR_CHECKS — a Python-side Phase-2 hook that is
## empty today, so the shipped pack's count is the rules.json audit suite
## alone; the contentaudit itself is not ported.
##
## RULING (Plan 2 T2): check() keeps Python's summary count (ANCHOR_CHECKS
## is empty in Python today); the content audit is enforced by the Content
## autoload in dev/test (ContentAudit.audit) rather than changing check()'s
## parity output.
static func check(content_dir: String) -> bool:
	var regs := load_all(content_dir)
	if regs.is_empty():
		printerr(last_error)
		return false
	if not lint_strings(regs):
		printerr(last_error)
		return false
	var anchors := 1 if regs.has("registries/rules.json") else 0
	print("Validated %d registry files; %d anchor suites." % [regs.size(), anchors])
	return true


# --- internals -----------------------------------------------------------


## Recursive *.json listing, mirroring Path.rglob("*.json"): hidden
## directories are descended too (pathlib does), only "." and ".." are
## skipped. Collection order is irrelevant — load_all sorts. A directory
## literally named "*.json" is pathological and ignored here (CPython
## would fail reading it as text).
static func _collect_json(root: String, dir_rel: String, out: Array) -> void:
	var dir := DirAccess.open(root if dir_rel == "" else root + "/" + dir_rel)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var rel := entry if dir_rel == "" else dir_rel + "/" + entry
		if dir.current_is_dir():
			if entry != "." and entry != "..":
				_collect_json(root, rel, out)
		elif entry.ends_with(".json"):
			out.append(rel)
		entry = dir.get_next()
	dir.list_dir_end()


## Python _sort_key's group rule: world/scripts/** belongs to the
## "scripts" group; every other file's group is its first path segment.
## Returns ORDER's index, or -1 (with last_error set) for unknown groups —
## which rejects the pack before any file is read, as the raise inside
## Python's sort key does.
static func _group_index(rel: String) -> int:
	var group := rel.get_slice("/", 0)
	if rel.begins_with("world/scripts/"):
		group = "scripts"
	var idx := ORDER.find(group)
	if idx == -1:
		_fail(rel, "header", "unknown content group")
	return idx


## Read and validate one registry file, mirroring load_all's per-file
## checks in their exact order (which error fires first is contract).
## Returns the parsed document, or null with last_error set.
static func _read_registry(path: String, rel: String) -> Variant:
	# The instance parser over the static JSON.parse_string: same engine
	# parser, but parse() reports failures through its return code instead
	# of printing an engine ERROR line (parse_string does), and it keeps a
	# literal `null` document distinguishable from unparseable text, so it
	# lands on "expected registry object" exactly like CPython.
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		# Unparseable or empty text. CPython appends its json module's own
		# message after the prefix; there is no Godot equivalent, so the
		# stable prefix is the port's contract.
		_fail(rel, "header", "invalid UTF-8 JSON")
		return null
	var doc: Variant = parser.get_data()
	if not (doc is Dictionary):
		_fail(rel, "header", "expected registry object")
		return null
	var reg: Variant = doc.get("registry")
	if not (reg is String) or str(reg) == "":
		_fail(rel, "header", "registry name required")
		return null
	var schema: Variant = doc.get("schema_version")
	# CPython requires type(schema_version) is int and == 1. Godot's JSON
	# parser types every number as float, so the literal 1 arrives as 1.0 —
	# the parity domain is int-only (floats are banned from content), which
	# makes the float check equivalent for every parseable document; bools
	# and strings are still rejected, as there.
	if typeof(schema) != TYPE_FLOAT or float(schema) != 1.0:
		_fail(rel, "header", "unsupported schema_version (expected 1)")
		return null
	var rows: Variant = doc.get("rows")
	if not (rows is Array):
		_fail(rel, "header", "rows must be a list")
		return null
	var seen: Dictionary = {}
	for i in rows.size():
		var row: Variant = rows[i]
		if not (row is Dictionary):
			_fail(rel, i, "row must be an object")
			return null
		if row.has("id"):
			var ident: Variant = row.get("id")
			# CPython accepts str and int ids and rejects bool/null/
			# containers via its type() check. Parsed numbers are floats
			# here, so floats stand in for ints — the same int/float blur
			# as schema_version above.
			if not (ident is String) and not (ident is float):
				_fail(rel, i, "id must be an integer or string")
				return null
			if seen.has(ident):
				_fail(rel, i, "duplicate id " + _py_repr_id(ident))
				return null
			seen[ident] = true
	return doc


## Python repr() for row ids as used in "duplicate id {!r}": strings in
## single quotes, integral numbers without a fractional tail (parsed JSON
## ints are floats; CPython's int repr has none).
static func _py_repr_id(ident: Variant) -> String:
	if ident is String:
		return "'" + str(ident) + "'"
	var num := float(ident)
	if num == floorf(num) and absf(num) < 9007199254740992.0:
		return str(int(num))
	return str(ident)


## ContentError's exact rendering: "<file>: row <row>: <why>".
static func _fail(file: String, row: Variant, why: String) -> void:
	last_error = "%s: row %s: %s" % [file, str(row), why]


## Port of lint_strings' visit(): recurses mappings and arrays in insertion
## order (parse order — the same order CPython's dicts keep), skips any
## mapping whose "preserved" is exactly true, and blocklist-searches every
## string, extending the row path with ".key" / "[i]" exactly like the
## oracle. Returns false (with last_error set) at the first violation.
static func _visit(value: Variant, file: String, row: String, blocklist: Array) -> bool:
	match typeof(value):
		TYPE_DICTIONARY:
			var mapping: Dictionary = value
			var preserved: Variant = mapping.get("preserved")
			if typeof(preserved) == TYPE_BOOL and bool(preserved):
				return true
			for key in mapping:
				if not _visit(mapping[key], file, row + "." + str(key), blocklist):
					return false
		TYPE_ARRAY:
			for i in value.size():
				if not _visit(value[i], file, row + ("[%d]" % i), blocklist):
					return false
		TYPE_STRING:
			var hit := _find_blocklisted(str(value), blocklist)
			if hit != "":
				_fail(file, row, "forbidden lexeme '" + hit + "'")
				return false
	return true


## Python: re.compile(r"\b(?:" + "|".join(map(re.escape, blocklist)) +
## r")\b", re.I).search(value) — the first match's text, or "" when clean.
## The blocklist is plain ASCII phrases, so this is replicated with a
## manual scan: earliest position wins; within a position, blocklist order
## decides (no entry is a prefix of another, so at most one can match at
## any position); boundaries are \b's [A-Za-z0-9_] edges, case-folded via
## to_lower. One known divergence from CPython: \w there is Unicode-aware,
## so a lexeme directly adjacent to a non-ASCII letter (é, Ω) would not
## match there but does here — the shipped pack's non-ASCII is
## typographic symbols and it contains no blocklisted lexeme at all, so
## both semantics lint it clean.
static func _find_blocklisted(value: String, blocklist: Array) -> String:
	var lower := value.to_lower()
	var n := lower.length()
	for p in n:
		if p > 0 and _is_word_char(lower[p - 1]):
			continue
		for word in blocklist:
			var w := str(word).to_lower()
			var end := p + w.length()
			if end > n or not lower.substr(p, w.length()) == w:
				continue
			if end < n and _is_word_char(lower[end]):
				continue
			return value.substr(p, w.length())
	return ""


## \w on this port's ASCII domain: [A-Za-z0-9_].
static func _is_word_char(c: String) -> bool:
	return (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "_"
