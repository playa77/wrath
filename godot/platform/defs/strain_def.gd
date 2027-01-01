# Version: 0.3.0-dev | 2027-01-01
extends "res://platform/defs/locked_def.gd"

var id: String:
	get: return _id
	set(v):
		if _locked: return
		_id = v
var _id: String = ""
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
var lifespan_years: int:
	get: return _lifespan_years
	set(v):
		if _locked: return
		_lifespan_years = v
var _lifespan_years: int = 0
var data: Dictionary:
	get: return _data
	set(v):
		if _locked: return
		_data = v
var _data: Dictionary = {}
