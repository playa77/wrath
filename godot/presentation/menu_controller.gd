# Version: 0.3.0-dev | 2027-01-01
## Port of src/cradle/ui/menukit.py (FR-UIX-002): data menus and
## keyboard-only entry forms. Presentation-only: this controller never
## mutates the game aggregate; forms collect values and emit ordinary
## production commands ({verb, actor, args}) that the caller dispatches.
##
## Godot additions over the Python oracle:
## - descriptors are thawed through CradleEngine._thaw_json so numeric args
##   (slot, page, option_index) are ints, not the JSON parser's floats.
## - open() copies the options array (duplicate(false)) and _command()
##   deep-copies option args (duplicate(true)) so stored descriptors are
##   never mutated (e.g. the chapter "O" append, post.trade "sell" flag).
## Everything else follows MenuSession line for line.
class_name MenuController
extends RefCounted

const CradleEngine := preload("res://sim/engine.gd")

const PAGE_SIZE := 12
## Long numeric menus use local 1..12 paging keys, with 0 for ten and
## '-' and '=' for the final two slots.
const LONG_KEYS := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "="]
const LEAVE_LABELS := ["leave", "refuse", "no", "turn back"]
const MEMBER_FIELDS := ["member", "src_member", "dst_member", "target_member", "target"]
const STRANGE_STRAINS := [
	"hyena_man",
	"albino_tunnel_folk",
	"ratling",
	"sauroid",
	"ape_man",
	"basalt_brute",
	"fen_man",
	"glider_folk",
	"wing_folk",
	"long_man",
]
const TRAINING_SKILLS := [
	"attack",
	"parry",
	"swim",
	"listen",
	"spot_trap",
	"disarm_trap",
	"find_item",
	"pick_lock",
	"marksman",
]

## Presentation-only form fields: verb → [[field_name, label, type_tag], ...]
## with type_tag "int"/"str"/"bool". Python's FORMS has no "skin" entry; that
## field is appended dynamically for shop.buy when the stock family is fire.
const FORMS := {
	"util.backup": [["member", "Member number", "int"], ["slot", "Save slot", "int"]],
	"util.restore": [["filename", "Backup filename", "str"]],
	"chr.accept": [["name", "Name", "str"]],
	"chr.add": [["member", "Member number", "int"]],
	"chr.drop": [["member", "Member number", "int"]],
	"chr.rename": [["member", "Member number", "int"], ["name", "New name", "str"]],
	"chr.purge": [
		["member", "Member number", "int"],
		["confirm", "Permanently purge? Y/N", "bool"],
	],
	"chr.designate_auto": [["automaton", "Mud, Mist or Air", "str"]],
	"adv.train": [["member", "Member number", "int"]],
	"adv.train_skill": [["member", "Member number", "int"], ["skill", "Skill name", "str"]],
	"adv.learn_feat": [["member", "Member number", "int"]],
	"credit.withdraw": [["member", "Member number", "int"], ["amount", "Dollars", "int"]],
	"credit.deposit": [["amount", "Dollars", "int"]],
	"shop.list": [["member", "Shopper number", "int"]],
	"shop.buy": [["member", "Shopper number", "int"], ["item_no", "Stock number", "int"]],
	"shop.sell": [["member", "Shopper number", "int"], ["item", "Kit number", "int"]],
	"post.inspect": [["member", "Member number", "int"]],
	"post.use_feat": [["member", "Column number", "int"]],
	"post.use_item": [["member", "Member number", "int"], ["item", "Kit number", "int"]],
	"post.trade": [
		["src_member", "From member", "int"],
		["dst_member", "To member (7 sells)", "int"],
		["item", "Kit number", "int"],
	],
	"post.distribute": [
		["item", "Pool number", "int"],
		["member", "Recipient number", "int"],
	],
	"trail.perform": [["member", "Column number", "int"]],
	"trail.use_tonic": [
		["member", "Carrying member", "int"],
		["item", "Kit number", "int"],
		["target_member", "Recipient number", "int"],
	],
	"site.pick_lock": [["member", "Member number", "int"]],
	"site.disarm": [["member", "Member number", "int"]],
	"cmb.feat": [],
	"cmb.fire": [["target_rank", "Target rank", "int"]],
	"cmb.lunge": [["target_rank", "Target rank", "int"]],
	"cmb.rank": [["rank", "Front, middle or back", "str"]],
}

var descriptors: Dictionary = {}
var title: String = ""
var ident: String = ""
var options: Array = []
var ctx: Dictionary = {}
var page: int = 0
var form: Variant = null
var buffer: String = ""
var error: String = ""
var phase: String = "boot"
var member_ids: Array = []
var stock_rows: Dictionary = {}
var post_context: Variant = null
## Incremented on every open() so UI selection state can reset even when the
## same descriptor id is reopened (e.g. chapter after a submenu round-trip).
var open_generation: int = 0


## Mirror MenuSession.__init__: thaw the menu registry rows (ints not floats),
## build the id-keyed descriptor table, then open boot.
func _init(regs: Dictionary) -> void:
	var rows: Variant = CradleEngine._thaw_json(
		regs["presentation/menus.json"]["rows"]
	)
	if typeof(rows) == TYPE_ARRAY:
		for row in rows:
			if typeof(row) == TYPE_DICTIONARY:
				descriptors[(row as Dictionary)["id"]] = row
	title = ""
	options = []
	ctx = {}
	page = 0
	form = null
	buffer = ""
	error = ""
	phase = "boot"
	member_ids = []
	stock_rows = {}
	post_context = null
	open(descriptors["boot"], {}, [])


## Port of MenuSession.open: descriptor is an id or an inline dictionary;
## ctx/data_rows default to empty. The options array is always a fresh copy
## so later appends (chapter "O") and filters never touch stored descriptors.
@warning_ignore("shadowed_variable")
func open(descriptor: Variant, ctx: Dictionary = {}, data_rows: Array = []) -> void:
	open_generation += 1
	var desc: Dictionary
	if typeof(descriptor) == TYPE_STRING:
		var key := str(descriptor)
		if descriptors.has(key):
			desc = descriptors[key]
		else:
			desc = {
				"id": key,
				"title": _py_title(key.replace("_", " ")),
				"options": [],
			}
	elif typeof(descriptor) == TYPE_DICTIONARY:
		desc = descriptor
	else:
		desc = {"id": "", "title": "", "options": []}
	title = str(desc.get("title", ""))
	ident = str(desc.get("id", ""))
	# Python `ctx or {}`: an empty default never shares one mutable dictionary.
	self.ctx = ctx if not ctx.is_empty() else {}
	page = 0
	form = null
	buffer = ""
	error = ""
	var base: Array = []
	if not data_rows.is_empty():
		base = data_rows
	else:
		var desc_options: Variant = desc.get("options", [])
		if typeof(desc_options) == TYPE_ARRAY:
			base = desc_options
	options = base.duplicate(false)
	if ident == "profession" and _in_strings(STRANGE_STRAINS, self.ctx.get("strain")):
		var filtered: Array = []
		for option in options:
			if typeof(option) != TYPE_DICTIONARY:
				continue
			var option_args: Variant = (option as Dictionary).get("args", {})
			if typeof(option_args) != TYPE_DICTIONARY:
				continue
			if _in_strings(["white_hunter", "cat_burglar"], (option_args as Dictionary).get("prof")):
				filtered.append(option)
		options = filtered
	if ident == "chapter":
		options.append({
			"key": "O",
			"label": "Designate automaton",
			"verb": "chr.designate_auto",
			"args": {},
		})


## Port of MenuSession.consume: sync phase/member ids/post context from the
## projection, harvest stock rows from STATE events, open MENU events (stock
## display rows are not options) and override with a pending training menu.
func consume(pending: Array, projection: Dictionary) -> void:
	var next_post_context: Variant = projection["post_context"]
	if not _safe_eq(post_context, next_post_context):
		stock_rows = {}
	post_context = next_post_context
	phase = str(projection["phase"])
	var members_v: Variant = projection["expedition"]["members"]
	member_ids = members_v if typeof(members_v) == TYPE_ARRAY else []
	for ev in pending:
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		var event_dict: Dictionary = ev
		var kind := str(event_dict.get("kind", ""))
		var data_v: Variant = event_dict.get("data", {})
		if typeof(data_v) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = data_v
		if kind == "STATE" and data.has("stock"):
			var rows_v: Variant = data["stock"]
			if typeof(rows_v) == TYPE_ARRAY:
				for row in rows_v:
					if typeof(row) == TYPE_DICTIONARY and (row as Dictionary).has("no"):
						stock_rows[(row as Dictionary)["no"]] = row
		if kind == "MENU":
			var slots_v: Variant = data.get("slots", [])
			var slots: Array = slots_v if typeof(slots_v) == TYPE_ARRAY else []
			# Outfitter stock rows are display data, not menu options.
			if (
				not slots.is_empty()
				and typeof(slots[0]) == TYPE_DICTIONARY
				and not (slots[0] as Dictionary).has("verb")
			):
				slots = []
			var menu_ctx_v: Variant = data.get("ctx", {})
			var menu_ctx: Dictionary = menu_ctx_v if typeof(menu_ctx_v) == TYPE_DICTIONARY else {}
			open(str(data.get("menu_id", "")), menu_ctx, slots)
	var training_v: Variant = projection.get("pending_training")
	if typeof(training_v) == TYPE_DICTIONARY and not (training_v as Dictionary).is_empty():
		var training: Dictionary = training_v
		var training_options: Array = []
		for i in TRAINING_SKILLS.size():
			var skill_name := str(TRAINING_SKILLS[i])
			training_options.append({
				"key": str(i + 1),
				"label": _py_title(skill_name.replace("_", " ")),
				"verb": "adv.train_skill",
				"args": {"member": training["member"], "skill": skill_name},
			})
		open({
			"id": "training",
			"title": "Skill lessons: %s left" % str(training["left"]),
			"options": training_options,
		})


## Port of MenuSession._command: build the form for an option, or return the
## command dict immediately when every field is already supplied.
func _command(option: Dictionary) -> Variant:
	var args: Dictionary = {}
	var raw_args: Variant = option.get("args", {})
	if typeof(raw_args) == TYPE_DICTIONARY:
		args = (raw_args as Dictionary).duplicate(true)
	var verb := str(option.get("verb", ""))
	var fields: Array = []
	var form_def_v: Variant = FORMS.get(verb, [])
	if typeof(form_def_v) == TYPE_ARRAY:
		for f in form_def_v:
			if typeof(f) == TYPE_ARRAY and not args.has((f as Array)[0]):
				fields.append(f)
	var actor: Variant = null
	if verb == "post.distribute" and not args.has("item"):
		fields = []
	if verb.begins_with("cmb.") and verb != "cmb.redo" and verb != "cmb.config":
		var default_mid: Variant = member_ids[0] if not member_ids.is_empty() else null
		var mid: Variant = ctx.get("member", default_mid)
		var mid_index := _index_of_safe(member_ids, mid)
		if mid_index != -1:
			actor = mid_index + 1
	if verb == "post.use_feat" or verb == "trail.perform" or verb == "cmb.feat":
		var feat: Variant = args.get("feat", args.get("feat_id"))
		if _number_in(feat, [1, 2, 3, 4, 44]):
			fields.append(["target_member", "Target column", "int"])
		elif _is_rank_target_feat(feat):
			fields.append(["target_rank", "Target rank", "int"])
	form = {"verb": verb, "args": args, "actor": actor, "fields": fields}
	buffer = ""
	if not fields.is_empty():
		return null
	var result := {
		"verb": (form as Dictionary)["verb"],
		"args": (form as Dictionary)["args"],
		"actor": (form as Dictionary)["actor"],
	}
	form = null
	return result


## Port of MenuSession.handle_key: interpret a token via the open form or the
## current menu page; returns a command dict or null.
func handle_token(tok: Variant) -> Variant:
	if tok == null:
		return null
	if typeof(tok) != TYPE_DICTIONARY:
		return null
	var token: Dictionary = tok
	var kind := str(token.get("kind", ""))
	var value: Variant = token.get("value")
	if _form_active(form):
		var form_dict: Dictionary = form
		var fields: Array = form_dict["fields"]
		if kind == "escape":
			form = null
			buffer = ""
			return null
		if kind == "backspace":
			if not buffer.is_empty():
				buffer = buffer.substr(0, buffer.length() - 1)
		elif kind == "key" or kind == "text":
			buffer += str(value)
		elif kind == "enter":
			if fields.is_empty():
				return null
			var field: Array = fields[0]
			var name := str(field[0])
			var typ := str(field[2])
			var raw := buffer.strip_edges()
			var parsed: Array = _parse_field(raw, typ)
			if not bool(parsed[0]):
				error = "Enter a valid value."
				return null
			var val: Variant = parsed[1]
			if typ == "str" and name != "name" and name != "filename":
				val = str(val).to_lower()
			if name == "skin":
				var skin_map := {"b": "bow", "r": "rifle"}
				if typeof(val) == TYPE_STRING and skin_map.has(str(val)):
					val = skin_map[str(val)]
			var verb := str(form_dict["verb"])
			var args: Dictionary = form_dict["args"]
			if verb == "post.trade" and name == "dst_member" and _safe_eq(val, 7):
				args["sell"] = true
			elif (
				MEMBER_FIELDS.has(name)
				and not (
					verb.begins_with("chr.")
					or verb.begins_with("adv.")
					or verb.begins_with("util.")
				)
				and typeof(val) == TYPE_INT
				and 1 <= int(val)
				and int(val) <= member_ids.size()
			):
				val = member_ids[int(val) - 1]
			args[name] = val
			fields.pop_front()
			if name == "item_no" and verb == "shop.buy":
				var stock_row_v: Variant = stock_rows.get(val, {})
				if (
					typeof(stock_row_v) == TYPE_DICTIONARY
					and _safe_eq((stock_row_v as Dictionary).get("family"), "fire")
				):
					fields.append(["skin", "Bow or rifle? B/R", "str"])
			buffer = ""
			error = ""
			if fields.is_empty():
				var cmd := {
					"verb": form_dict["verb"],
					"args": form_dict["args"],
					"actor": form_dict["actor"],
				}
				form = null
				return cmd
		return null
	if kind == "page":
		var step: int = int(value) if typeof(value) == TYPE_INT else 0
		var pages := maxi(1, ceili(float(options.size()) / float(PAGE_SIZE)))
		page = posmod(page + step, pages)
		return null
	if (
		kind == "direction"
		and (phase == "trail" or phase == "site")
		and (ident == "trail" or ident == "site")
	):
		return {
			"verb": phase + ".move",
			"actor": null,
			"args": {"dir": value},
		}
	if (
		kind == "key"
		and typeof(value) == TYPE_STRING
		and (str(value) == "3" or str(value) == "E" or str(value) == "S" or str(value) == "W")
		and (phase == "trail" or phase == "site")
		and (ident == "trail" or ident == "site")
	):
		var dir_map := {"3": "N", "E": "E", "S": "S", "W": "W"}
		return {
			"verb": phase + ".move",
			"actor": null,
			"args": {"dir": dir_map[str(value)]},
		}
	if kind == "escape":
		for option in options:
			if typeof(option) != TYPE_DICTIONARY:
				continue
			var label := str((option as Dictionary).get("label", "")).to_lower()
			if LEAVE_LABELS.has(label):
				return _command(option)
		return null
	if kind == "enter":
		var enter_option: Variant = null
		for option in options:
			if (
				typeof(option) == TYPE_DICTIONARY
				and _safe_eq((option as Dictionary).get("key"), "ENTER")
			):
				enter_option = option
				break
		if enter_option == null:
			for option in options:
				if (
					typeof(option) == TYPE_DICTIONARY
					and _safe_eq((option as Dictionary).get("verb"), "site.choose")
				):
					return null
		if enter_option != null:
			return _command(enter_option)
		return {"verb": "menu.return", "actor": null, "args": {}}
	if kind == "key" or kind == "text":
		var visible: Array = visible_options()
		var chosen: Variant = null
		if options.size() > PAGE_SIZE:
			var key_index := -1
			if typeof(value) == TYPE_STRING:
				key_index = _index_of_safe(LONG_KEYS, value)
			if key_index != -1 and key_index < visible.size():
				chosen = visible[key_index]
		else:
			var wanted := str(value).to_upper()
			for option in visible:
				if (
					typeof(option) == TYPE_DICTIONARY
					and str((option as Dictionary).get("key", "")).to_upper() == wanted
				):
					chosen = option
					break
		if chosen != null:
			return _command(chosen)
	return null


## Port of MenuSession.render_rows: the form prompt/input/hint/error rows,
## or the current page of option rows plus page and movement hints.
func render_rows() -> Array:
	if _form_active(form):
		var form_dict: Dictionary = form
		var fields: Array = form_dict["fields"]
		var prompt := ""
		if not fields.is_empty() and typeof(fields[0]) == TYPE_ARRAY:
			prompt = str((fields[0] as Array)[1])
		return [
			prompt,
			"> " + buffer,
			"ENTER accepts; ESC cancels",
			error,
		]
	var rows: Array = []
	var visible: Array = visible_options()
	for i in visible.size():
		var option: Dictionary = visible[i]
		var key_text := str(option.get("key", ""))
		if options.size() > PAGE_SIZE:
			key_text = str(LONG_KEYS[i])
		rows.append("[%s] %s" % [key_text, str(option.get("label", ""))])
	if options.size() > PAGE_SIZE:
		var pages := maxi(1, ceili(float(options.size()) / float(PAGE_SIZE)))
		rows.append("TAB: page %d/%d" % [page + 1, pages])
	if (phase == "trail" or phase == "site") and (ident == "trail" or ident == "site"):
		rows.append("Arrows / 3 E S W: move")
	return rows


## The 12-option slice for the current page (Python self.options[page*12:(page+1)*12]).
func visible_options() -> Array:
	var total := options.size()
	var start := page * PAGE_SIZE
	if start < 0 or start >= total:
		return []
	var stop := mini(start + PAGE_SIZE, total)
	return options.slice(start, stop)


# --- internals -----------------------------------------------------------


static func _form_active(value: Variant) -> bool:
	return typeof(value) == TYPE_DICTIONARY and not (value as Dictionary).is_empty()


## CPython str.title(): uppercase letters that follow uncased characters,
## lowercase the rest.
static func _py_title(text: String) -> String:
	var out := ""
	var prev_cased := false
	for i in text.length():
		var ch := text[i]
		var is_alpha := (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z")
		if is_alpha:
			out += ch.to_lower() if prev_cased else ch.to_upper()
			prev_cased = true
		else:
			out += ch
			prev_cased = false
	return out


## Engine equality convention: same types compare normally; int/float pairs
## compare numerically; everything else is false (no cross-type == errors).
static func _safe_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) == typeof(b):
		return a == b
	if (
		(typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT)
		and (typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT)
	):
		return float(a) == float(b)
	return false


## Python `value in strings`: false unless value is a String in the list.
static func _in_strings(list: Array, value: Variant) -> bool:
	if typeof(value) != TYPE_STRING:
		return false
	for item in list:
		if typeof(item) == TYPE_STRING and str(item) == str(value):
			return true
	return false


static func _index_of_safe(list: Array, value: Variant) -> int:
	for i in list.size():
		if _safe_eq(list[i], value):
			return i
	return -1


static func _number_in(value: Variant, choices: Array) -> bool:
	for choice in choices:
		if _safe_eq(value, choice):
			return true
	return false


## Python membership in range(5, 13) + range(27, 42) + [42, 45, 46, 47, 50].
static func _is_rank_target_feat(feat: Variant) -> bool:
	if typeof(feat) != TYPE_INT and typeof(feat) != TYPE_FLOAT:
		return false
	var n := float(feat)
	if n != floor(n):
		return false
	if n >= 5.0 and n <= 12.0:
		return true
	if n >= 27.0 and n <= 42.0:
		return true
	return n == 45.0 or n == 46.0 or n == 47.0 or n == 50.0


## Field parsing returns [ok, value]; GDScript has no exceptions, so an
## invalid raw string maps to the caller's "Enter a valid value." error.
static func _parse_field(raw: String, typ: String) -> Array:
	match typ:
		"bool":
			var upper := raw.to_upper()
			if upper != "Y" and upper != "N" and upper != "YES" and upper != "NO":
				return [false, null]
			return [true, upper == "Y" or upper == "YES"]
		"int":
			var parsed: Variant = _parse_int(raw)
			if parsed == null:
				return [false, null]
			return [true, parsed]
		"str":
			return [true, raw]
		_:
			return [false, null]


## Python int(raw) on stripped ASCII input: optional sign then digits.
static func _parse_int(raw: String) -> Variant:
	if raw.is_empty():
		return null
	var start := 0
	if raw[0] == "+" or raw[0] == "-":
		start = 1
	if start >= raw.length():
		return null
	for i in range(start, raw.length()):
		var c := raw[i]
		if c < "0" or c > "9":
			return null
	return raw.to_int()
