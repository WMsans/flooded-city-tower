# A play that dies mid-run: the run must say so (tests/play_harness.sh).
extends PlayLib


func _play() -> void:
	note("before the error")
	await wait(0.2)
	var n: Node = null
	n.queue_free() # a runtime error in the play
	note("never reached")
