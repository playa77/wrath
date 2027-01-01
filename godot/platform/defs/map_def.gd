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
var width: int:
	get: return _width
	set(v):
		if _locked: return
		_width = v
var _width: int = 0
var height: int:
	get: return _height
	set(v):
		if _locked: return
		_height = v
var _height: int = 0
var grid: Array:
	get: return _grid
	set(v):
		if _locked: return
		_grid = v
var _grid: Array = []
var features: Array:
	get: return _features
	set(v):
		if _locked: return
		_features = v
var _features: Array = []
var data: Dictionary:
	get: return _data
	set(v):
		if _locked: return
		_data = v
var _data: Dictionary = {}
