# Version: 0.3.0-dev | 2027-01-01
## Base Resource for frozen content definitions: subclass property setters
## check _locked and ignore writes after freeze() (read-only discipline).
extends Resource

var _locked := false


func freeze() -> void:
	_locked = true


func is_frozen() -> bool:
	return _locked
