extends Label
## Animation « juicy » en boucle pour le texte « Join the playtest! » :
## flottement continu + scintillement de couleur + coup de « punch » régulier.

const BASE_COLOR := Color(0.820907, 0.511184, 0.857549, 1)
const FLASH_COLOR := Color(1.0, 0.85, 0.55, 1)

## Durée d'une boucle complète (2 « punch ») : flottement et couleur sont
## calés dessus pour que l'animation boucle parfaitement (capture GIF).
const LOOP := 3.64

var _t := 0.0
var _base_y := 0.0


func _ready() -> void:
	_base_y = position.y
	pivot_offset = size / 2.0
	_punch_loop()


func _process(delta: float) -> void:
	_t += delta
	pivot_offset = size / 2.0
	position.y = _base_y + sin(_t * TAU / LOOP) * 6.0
	var glow := (sin(_t * TAU * 2.0 / LOOP) + 1.0) * 0.5
	modulate = BASE_COLOR.lerp(FLASH_COLOR, glow * 0.35)


func _punch_loop() -> void:
	var tw := create_tween().set_loops()
	# gonfle d'un coup, rebond élastique, petite secousse, puis pause
	tw.tween_property(self, "scale", Vector2(1.18, 0.9), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector2(0.94, 1.12), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

	tw.tween_interval(1.0)
