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
var feat_rate: int:
	get: return _feat_rate
	set(v):
		if _locked: return
		_feat_rate = v
var _feat_rate: int = 0
var data: Dictionary:
	get: return _data
	set(v):
		if _locked: return
		_data = v
var _data: Dictionary = {}
