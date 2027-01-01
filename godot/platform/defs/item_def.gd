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
var registry: String:
	get: return _registry
	set(v):
		if _locked: return
		_registry = v
var _registry: String = ""
var family: String:
	get: return _family
	set(v):
		if _locked: return
		_family = v
var _family: String = ""
var value: int:
	get: return _value
	set(v):
		if _locked: return
		_value = v
var _value: int = 0
var cost: int:
	get: return _cost
	set(v):
		if _locked: return
		_cost = v
var _cost: int = 0
var data: Dictionary:
	get: return _data
	set(v):
		if _locked: return
		_data = v
var _data: Dictionary = {}
