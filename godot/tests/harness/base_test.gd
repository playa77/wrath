# Version: 0.2.0 | 2026-12-31
## Base class for all headless tests. The runner instantiates the script,
## sets .t (the assert helper / runner instance), then calls each test_*
## method.
extends RefCounted
class_name BaseTest

var t  ## the runner instance; provides eq/true/null/fail assert methods
