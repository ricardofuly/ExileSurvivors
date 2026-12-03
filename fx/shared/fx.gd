extends Node3D
## Shared player for every effect: restarts each particle layer and plays the
## sound (an AudioStreamRandomizer picks one of the variants and a pitch).
## Instance the scene and it plays once, then frees itself.
##
## Looping effects (auras, beams, projectiles, status effects) have particle layers with
## one_shot off. They keep going until you call stop(); then the last particles fade
## and the node frees itself. Sound nodes: "Loop" runs until stop() and fades out,
## "Stop" plays on stop(), any other sound plays on play().

@export var play_on_ready := true
@export var auto_free := true

var _stopped := false


func _ready() -> void:
	if play_on_ready:
		play()


func play() -> void:
	var longest := 0.0
	var loops := false
	for child in get_children():
		if child is GPUParticles3D or child is CPUParticles3D:
			child.restart()
			longest = maxf(longest, child.lifetime)
			loops = loops or not child.one_shot
		elif child is AudioStreamPlayer3D and child.name != &"Stop":
			child.play()
	if auto_free and not loops:
		get_tree().create_timer(longest + 1.5).timeout.connect(queue_free)


## Ends the effect: no new particles, the loop sound fades out, the "Stop" sound plays,
## and the node frees itself once the last particles are gone.
func stop() -> void:
	if _stopped:
		return
	_stopped = true
	var longest := 0.0
	for child in get_children():
		if child is GPUParticles3D or child is CPUParticles3D:
			child.emitting = false
			longest = maxf(longest, child.lifetime)
		elif child is AudioStreamPlayer3D and child.name == &"Stop":
			child.play()
		elif child is AudioStreamPlayer3D and child.name == &"Loop":
			var fade := create_tween()
			fade.tween_property(child, "volume_db", child.volume_db - 40.0, 0.25)
			fade.tween_callback(child.stop)
	if auto_free:
		get_tree().create_timer(longest + 1.5).timeout.connect(queue_free)
