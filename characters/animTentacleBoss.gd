extends Node2D

@export var min_scale: float = 1.05
@export var max_scale: float = 1.1
@export var scalemini: float = 1.0
@export var rotationA: float = 1.0
@export var min_duration: float = 0.6
@export var max_duration: float = 1.0
@export var play : bool = true
## Part de l'étirement / de la rotation réglés réellement jouée (0.5 = moitié).
@export var amplitude_factor: float = 0.5

func _ready():
	if not play:
		return
	randomize()
	rotationA *= amplitude_factor

	var target_scale = scalemini + (randf_range(min_scale, max_scale) - scalemini) * amplitude_factor
	var duration = randf_range(min_duration, max_duration)
	var delay = randf_range(duration, duration*1.5) # pour décaler les persos entre eux

	# Départ à la taille de repos : l'échelle posée dans la scène (souvent 1.2)
	# est plus grande, le personnage apparaissait étiré puis rapetissait
	# pendant le premier cycle.
	scale.x = scalemini

	var tween = create_tween().set_loops()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	#tween.tween_interval(delay)
	tween.tween_property(self, "scale:x", target_scale, delay)
	tween.parallel().tween_property(self, "rotation", rotation + rotationA, delay)
	tween.tween_property(self, "scale:x", scalemini, duration)
	tween.parallel().tween_property(self, "rotation", rotation - rotationA, delay)
