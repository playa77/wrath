# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/commands.py: the spec §6.1 closed command
## vocabulary and phase-only routing contract. VERBS maps every verb to
## {"phases": [...], "handler": "module.function"} — Python's
## (frozenset[Phase], path) pair; membership is contract, the arrays' order
## is a port convention (types.py PHASES order). The two phase-set
## amendments are baked into the table: FR-MAG-001 trail.perform/
## trail.use_tonic -> trail+site, FR-QST-019 shop.* -> post+site.
##
## Python's validate raises DomainError; the port returns that record ({}
## when valid) so callers branch on __err__ (errors.gd convention). The five
## messages are byte-exact with commands.py.
class_name Commands
extends RefCounted

const Errors := preload("res://sim/errors.gd")

## types.py Phase order (Python: frozenset(get_args(Phase))).
const ALL := ["boot", "post", "trail", "site", "encounter", "combat", "tribunal", "demo"]
const POST := ["post"]
const FIELD := ["trail"]
const SITE := ["site"]
const ENCOUNTER := ["encounter"]
const COMBAT := ["combat"]

const VERBS := {
	"session.new": {"phases": ["boot", "demo"], "handler": "core.session_new"},
	"session.continue": {"phases": ["boot", "demo"], "handler": "core.session_continue"},
	"session.demo": {"phases": ["boot", "demo"], "handler": "core.session_demo"},
	"session.save": {"phases": POST, "handler": "core.session_save"},
	"session.quit_to_menu": {"phases": ALL, "handler": "core.quit_to_menu"},
	"util.backup": {"phases": ["boot"], "handler": "core.backup_member"},
	"util.restore": {"phases": ["boot"], "handler": "core.restore_member"},
	"util.new_game_erase": {"phases": ["boot"], "handler": "core.new_game_erase"},
	"chr.begin_recruit": {"phases": POST, "handler": "creation.begin_recruit"},
	"chr.pick_strain": {"phases": POST, "handler": "creation.pick_strain"},
	"chr.pick_profession": {"phases": POST, "handler": "creation.pick_profession"},
	"chr.accept": {"phases": POST, "handler": "creation.accept"},
	"chr.reject": {"phases": POST, "handler": "creation.reject"},
	"chr.list": {"phases": POST, "handler": "roster.list_members"},
	"chr.purge": {"phases": POST, "handler": "roster.purge"},
	"chr.add": {"phases": POST, "handler": "roster.add_to_expedition"},
	"chr.drop": {"phases": POST, "handler": "roster.drop"},
	"chr.rename": {"phases": POST, "handler": "roster.rename"},
	"chr.designate_auto": {"phases": POST, "handler": "roster.designate_automaton"},
	"adv.train": {"phases": POST, "handler": "training.train"},
	"adv.train_skill": {"phases": POST, "handler": "training.train_skill"},
	"adv.learn_feat": {"phases": POST, "handler": "training.learn_feat"},
	"credit.withdraw": {"phases": POST, "handler": "credit.withdraw"},
	"credit.deposit": {"phases": POST, "handler": "credit.deposit"},
	"shop.list": {"phases": ["post", "site"], "handler": "outfitter.list_page"},
	"shop.buy": {"phases": ["post", "site"], "handler": "outfitter.buy"},
	"shop.sell": {"phases": ["post", "site"], "handler": "outfitter.sell"},
	"post.debrief": {"phases": POST, "handler": "quests.debrief"},
	"post.infirmary": {"phases": POST, "handler": "infirmary.stay"},
	"post.use_feat": {"phases": POST, "handler": "feats.perform"},
	"post.use_item": {"phases": POST, "handler": "outfitter.use_item"},
	"post.distribute": {"phases": POST, "handler": "outfitter.distribute"},
	"post.trade": {"phases": POST, "handler": "outfitter.trade"},
	"post.inspect": {"phases": POST, "handler": "roster.inspect"},
	"post.leave": {"phases": POST, "handler": "core.leave_post"},
	"trail.move": {"phases": FIELD, "handler": "trail.step"},
	"trail.perform": {"phases": ["trail", "site"], "handler": "trail.perform"},
	"trail.use_tonic": {"phases": ["trail", "site"], "handler": "trail.use_tonic"},
	"trail.inspect": {"phases": FIELD, "handler": "trail.inspect"},
	"trail.camp_rest": {"phases": FIELD, "handler": "trail.camp_rest"},
	"site.move": {"phases": SITE, "handler": "sites.move"},
	"site.look": {"phases": SITE, "handler": "sites.look"},
	"site.listen_continue": {"phases": SITE, "handler": "sites.listen_continue"},
	"site.pick_lock": {"phases": SITE, "handler": "sites.pick_lock"},
	"site.spot_trap": {"phases": SITE, "handler": "sites.spot_trap"},
	"site.disarm": {"phases": SITE, "handler": "sites.disarm"},
	"site.leave_trap": {"phases": SITE, "handler": "sites.leave_trap"},
	"site.choose": {"phases": SITE, "handler": "scripts.choose"},
	"site.exit": {"phases": SITE, "handler": "sites.exit"},
	"enc.fight": {"phases": ENCOUNTER, "handler": "encounters.fight"},
	"enc.accept_surrender": {"phases": ENCOUNTER, "handler": "encounters.accept_surrender"},
	"enc.parley": {"phases": ENCOUNTER, "handler": "encounters.parley"},
	"enc.beg_mercy": {"phases": ENCOUNTER, "handler": "encounters.beg_mercy"},
	"enc.flee": {"phases": ENCOUNTER, "handler": "encounters.flee"},
	"cmb.thrust": {"phases": COMBAT, "handler": "combat.assign"},
	"cmb.attack": {"phases": COMBAT, "handler": "combat.assign"},
	"cmb.slash": {"phases": COMBAT, "handler": "combat.assign"},
	"cmb.lunge": {"phases": COMBAT, "handler": "combat.assign"},
	"cmb.aim": {"phases": COMBAT, "handler": "combat.assign"},
	"cmb.feat": {"phases": COMBAT, "handler": "combat.assign"},
	"cmb.parry": {"phases": COMBAT, "handler": "combat.assign"},
	"cmb.fire": {"phases": COMBAT, "handler": "combat.assign"},
	"cmb.rank": {"phases": COMBAT, "handler": "combat.assign"},
	"cmb.redo": {"phases": COMBAT, "handler": "combat.redo"},
	"cmb.config": {"phases": COMBAT, "handler": "core.configure"},
	"menu.choose": {"phases": ALL, "handler": "core.menu_choose"},
	"menu.return": {"phases": ALL, "handler": "core.menu_return"},
}


## Only validates the envelope; handlers check arguments and rule gates
## before mutation (commands.py's own words). Returns the DomainError
## record Python raises, {} when valid.
static func validate(cmd: Variant, phase: String) -> Dictionary:
	if typeof(cmd) != TYPE_DICTIONARY:
		return Errors.domain("", "runtime_command_must_be_an_object")
	var verb: Variant = cmd.get("verb", null)
	if typeof(verb) != TYPE_STRING or not VERBS.has(verb):
		return Errors.domain(_py_str(verb), "runtime_unknown_verb")
	if not (VERBS[verb]["phases"] as Array).has(phase):
		return Errors.domain(verb, "not legal during %s" % phase)
	var actor: Variant = cmd.get("actor", null)
	# Python: type(actor) is not int — bool is not int in either language.
	if actor != null and (typeof(actor) != TYPE_INT or not (1 <= actor and actor <= 6)):
		return Errors.domain(verb, "runtime_actor_must_be_a_column_index_in_1_6")
	if typeof(cmd.get("args", null)) != TYPE_DICTIONARY:
		return Errors.domain(verb, "runtime_args_must_be_an_object")
	return {}


## CPython str() for envelope values: str(None) == "None", str(True) ==
## "True" (GDScript's str() says "<null>" / "true"). The difference is
## observable only in the unknown-verb record's transient verb field —
## dispatch overwrites it — but byte-exactness starts here.
static func _py_str(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "None"
		TYPE_BOOL:
			return "True" if v else "False"
		_:
			return str(v)
