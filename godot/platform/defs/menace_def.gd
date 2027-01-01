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
var tier: String:
	get: return _tier
	set(v):
		if _locked: return
		_tier = v
var _tier: String = ""
var disp: String:
	get: return _disp
	set(v):
		if _locked: return
		_disp = v
var _disp: String = ""
var hp: int:
	get: return _hp
	set(v):
		if _locked: return
		_hp = v
var _hp: int = 0
var xp: int:
	get: return _xp
	set(v):
		if _locked: return
		_xp = v
var _xp: int = 0
var band_min: int:
	get: return _band_min
	set(v):
		if _locked: return
		_band_min = v
var _band_min: int = 0
var pack_max: int:
	get: return _pack_max
	set(v):
		if _locked: return
		_pack_max = v
var _pack_max: int = 0
var data: Dictionary:
	get: return _data
	set(v):
		if _locked: return
		_data = v
var _data: Dictionary = {}
