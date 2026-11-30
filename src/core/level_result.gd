class_name LevelResult
extends RefCounted
## Outcome of a completed level. Created by GameState.complete_level(), passed through
## Events.level_completed, and kept in GameState.last_result for the results screen.

var level_id: StringName = &""
var next_level_id: StringName = &""
## Seconds spent in the level (this attempt).
var time_taken: float = 0.0
## Seconds left on the level timer when the flag was reached.
var time_left: float = 0.0
## Coins collected during this attempt.
var coins: int = 0
## Score awarded for remaining time (already added to GameState.score).
var time_bonus: int = 0
## Total score after the bonus was added.
var total_score: int = 0
## True if time_taken beat the saved best time.
var is_new_best: bool = false
## Best time after this run (seconds).
var best_time: float = 0.0
