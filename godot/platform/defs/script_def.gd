# Version: 0.3.0-dev | 2027-01-01
extends "res://platform/defs/locked_def.gd"

var id: String:
	get: return _id
	set(v):
		if _locked: return
		_id = v
var _id: String = ""
var at: Array:
	get: return _at
	set(v):
		if _locked: return
		_at = v
var _at: Array = []
var on: String:
	get: return _on
	set(v):
		if _locked: return
		_on = v
var _on: String = ""
var data: Dictionary:
	get: return _data
	set(v):
		if _locked: return
		_data = v
var _data: Dictionary = {}
