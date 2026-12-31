# Version: 0.2.0 | 2026-12-31
## Python-canonical JSON serializer + SHA-256 helpers (engine-parity linchpin).
##
## dumps() reproduces CPython json.dumps(v, sort_keys=True,
## separators=(",", ":")) byte-for-byte over the canonical payload domain:
## ASCII strings, ints, bools, null, lists and dicts (plus \uxxxx escaping for
## BMP non-ASCII, which the audit bans from real event payloads anyway).
## Dict keys may be homogeneous str, int or bool: str keys sort
## lexicographically (codepoint order), int keys sort numerically and emit
## quoted decimal strings, bool keys sort False < True and emit "false" /
## "true" exactly like CPython's key encoder. Mixed/unsupported key kinds are
## outside the payload domain (CPython raises TypeError for mixed str/int);
## they report loudly and fall back to a deterministic safe rendering.
## Hand-rolled on purpose: Godot's JSON.stringify formats floats and escapes
## differently, so it must never be used where parity output is hashed.
class_name PyJson


## Canonical JSON text for v. Dict keys follow CPython sort_keys rules per
## homogeneous key kind and are escaped after sorting; separators are compact
## (",", ":").
static func dumps(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if v else "false"
		TYPE_INT:
			return str(v)
		TYPE_STRING:
			return _quote(v)
		TYPE_ARRAY:
			var items := PackedStringArray()
			for item in v:
				items.append(dumps(item))
			return "[" + ",".join(items) + "]"
		TYPE_DICTIONARY:
			return _dumps_dict(v)
		TYPE_FLOAT:
			push_error("PyJson.dumps: floats are banned from canonical payloads (int/bool/null/string/list/dict only); got %s" % [str(v)])
			return "null"
		_:
			push_error("PyJson.dumps: unsupported payload type %d" % [typeof(v)])
			return "null"


## Classify dict key types: "string", "int" or "bool" when homogeneous;
## "other" for mixed or unsupported key types (empty maps to "string" — no
## keys to emit).
static func _key_kind(keys: Array) -> String:
	if keys.is_empty():
		return "string"
	var kind := ""
	for k in keys:
		var kt := ""
		match typeof(k):
			TYPE_STRING:
				kt = "string"
			TYPE_INT:
				kt = "int"
			TYPE_BOOL:
				kt = "bool"
			_:
				return "other"
		if kind == "":
			kind = kt
		elif kind != kt:
			return "other"
	return kind


## CPython's dict key string: str keys verbatim, ints decimal, bools
## lowercase true/false (CPython encodes bool keys as "true"/"false").
## Remaining types are fallback-only (outside the payload domain).
static func _key_text(k: Variant) -> String:
	match typeof(k):
		TYPE_STRING:
			return k
		TYPE_BOOL:
			return "true" if k else "false"
		TYPE_INT:
			return str(k)
		TYPE_NIL:
			return "null"
		_:
			return str(k)


static func _dumps_dict(d: Dictionary) -> String:
	var keys: Array = d.keys()
	var kind := _key_kind(keys)
	if kind == "other":
		push_error("PyJson.dumps: dict keys must be homogeneous str, int or bool in the canonical payload domain; got mixed/unsupported key types, emitting deterministic fallback")
		return _dumps_fallback_dict(d, keys)
	var ordered: Array = keys.duplicate()
	match kind:
		"int":
			ordered.sort()
		"bool":
			ordered.sort_custom(
				func(a, b): return (0 if not a else 1) < (0 if not b else 1)
			)
		_:
			ordered.sort()
	var members := PackedStringArray()
	for k in ordered:
		members.append(_quote(_key_text(k)) + ":" + dumps(d[k]))
	return "{" + ",".join(members) + "}"


## Deterministic best-effort rendering for out-of-domain key types (mixed
## str/int, floats, containers): sort by (Variant type, key text, value
## text) so dictionary insertion order never affects output and no typed
## conversion can raise.
static func _dumps_fallback_dict(d: Dictionary, keys: Array) -> String:
	var rows: Array = []
	for k in keys:
		var key_text: String = _key_text(k)
		var value_text: String = dumps(d[k])
		var token: String = "%d|%s|%s" % [typeof(k), key_text, value_text]
		rows.append([token, _quote(key_text) + ":" + value_text])
	rows.sort_custom(func(a, b): return str(a[0]) < str(b[0]))
	var members := PackedStringArray()
	for row in rows:
		members.append(str(row[1]))
	return "{" + ",".join(members) + "}"


## CPython's string escaping: two-char escapes for " \ \n \t \r \b \f; \u00xx
## (lowercase hex) for other control chars; raw pass-through only for
## printable ASCII 0x20..0x7e — CPython escapes 0x7f as \u007f and BMP
## non-ASCII as \uxxxx. Astral code points are banned by the audit; we report
## loudly and pass them through raw rather than silently mangling them
## (CPython would emit a surrogate pair).
static func _quote(s: String) -> String:
	var out := "\""
	for i in s.length():
		var code := s.unicode_at(i)
		match code:
			0x22:
				out += '\\"'
			0x5C:
				out += "\\\\"
			0x0A:
				out += "\\n"
			0x09:
				out += "\\t"
			0x0D:
				out += "\\r"
			0x08:
				out += "\\b"
			0x0C:
				out += "\\f"
			_:
				if code >= 0x20 and code <= 0x7E:
					out += s[i]
				elif code <= 0xFFFF:
					out += "\\u%04x" % code
				else:
					push_error("PyJson.dumps: astral code point U+%X at index %d is outside the audited ASCII payload domain; emitting it raw (CPython would emit a surrogate pair)" % [code, i])
					out += s[i]
	out += "\""
	return out


## SHA-256 of s's UTF-8 bytes as lowercase hex — the equivalent of
## hashlib.sha256(s.encode()).hexdigest().
static func sha256_hex(s: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(s.to_utf8_buffer())
	return ctx.finish().hex_encode()


## Phase-1 event-stream hash, the parity gate shared with simcli.py: SHA-256
## over the canonical dumps of the whole stream.
static func event_stream_hash(stream: Array) -> String:
	return sha256_hex(dumps(stream))
