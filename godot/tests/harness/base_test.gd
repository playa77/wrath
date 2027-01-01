# Version: 0.2.0 | 2026-12-31
## Base class for all headless tests. The runner instantiates the script,
## sets .t (the assert helper / runner instance), then calls each test_*
## method.
extends RefCounted
class_name BaseTest

var t  ## the runner instance; provides eq/true/null/fail assert methods


## Shared fixture-setup helper: create parent directories and write UTF-8
## text to path (mechanical setup only; never used by the sim).
func write_text(path: String, text: String) -> void:
	var parent := path.get_base_dir()
	if parent != "" and not DirAccess.dir_exists_absolute(parent):
		DirAccess.make_dir_recursive_absolute(parent)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
