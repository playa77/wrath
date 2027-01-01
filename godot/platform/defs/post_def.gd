# Version: 0.3.0-dev | 2027-01-01
extends "res://platform/defs/locked_def.gd"

var id: int:
	get: return _id
	set(v):
		if _locked: return
		_id = v
var _id: int = 0
var name: String:
	get: return _name
	set(v):
		if _locked: return
		_name = v
var _name: String = ""
var kind: String:
	get: return _kind
	set(v):
		if _locked: return
		_kind = v
var _kind: String = ""
var map_id: String:
	get: return _map_id
	set(v):
		if _locked: return
		_map_id = v
var _map_id: String = ""
var pos: Array:
	get: return _pos
	set(v):
		if _locked: return
		_pos = v
var _pos: Array = []
var data: Dictionary:
	get: return _data
	set(v):
		if _locked: return
		_data = v
var _data: Dictionary = {}
