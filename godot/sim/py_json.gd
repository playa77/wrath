# Version: 0.2.0 | 2026-12-31
## Python-canonical JSON serializer + SHA-256 helpers (engine-parity linchpin).
##
## dumps() reproduces CPython json.dumps(v, sort_keys=True,
## separators=(",", ":")) byte-for-byte over the canonical payload domain:
## ASCII strings, ints, bools, null, lists and dicts (plus \uxxxx escaping for
## BMP non-ASCII, which the audit bans from real event payloads anyway).
## Hand-rolled on purpose: Godot's JSON.stringify formats floats and escapes
## differently, so it must never be used where parity output is hashed.
class_name PyJson


## Canonical JSON text for v. Dict keys sort by String < (codepoint order —
## the same order Python's sort_keys uses for str keys) and are escaped after
## sorting; separators are compact (",", ":").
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
			var keys: Array = v.keys()
			keys.sort()
			var members := PackedStringArray()
			for k in keys:
				members.append(_quote(k) + ":" + dumps(v[k]))
			return "{" + ",".join(members) + "}"
		TYPE_FLOAT:
			push_error("PyJson.dumps: floats are banned from canonical payloads (int/bool/null/string/list/dict only); got %s" % [str(v)])
			return "null"
		_:
			push_error("PyJson.dumps: unsupported payload type %d" % [typeof(v)])
			return "null"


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
