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
var mp: int:
	get: return _mp
	set(v):
		if _locked: return
		_mp = v
var _mp: int = 0
var domain: String:
	get: return _domain
	set(v):
		if _locked: return
		_domain = v
var _domain: String = ""
var feat_class: String:
	get: return _feat_class
	set(v):
		if _locked: return
		_feat_class = v
var _feat_class: String = ""
var vacant: bool:
	get: return _vacant
	set(v):
		if _locked: return
		_vacant = v
var _vacant: bool = false
var data: Dictionary:
	get: return _data
	set(v):
		if _locked: return
		_data = v
var _data: Dictionary = {}
