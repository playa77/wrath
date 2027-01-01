# Version: 0.3.0-dev | 2027-01-01
## Port of src/cradle/platform/clock.py: presentation-only pacing helpers.
## Never receives or accesses engine state.
class_name Pacing
extends RefCounted


## Seconds to sleep for `n_msgs` messages at the configured time lag.
static func delay_seconds(time_lag: int, n_msgs: int) -> float:
	return float(time_lag) * 0.150 * float(n_msgs)


## Same delay in whole milliseconds (rounds to nearest).
static func delay_ms(time_lag: int, n_msgs: int) -> int:
	return int(round(delay_seconds(time_lag, n_msgs) * 1000.0))
