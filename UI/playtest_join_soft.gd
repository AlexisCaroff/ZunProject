extends Label
## Variante douce de « Join the playtest! » : pas de squash & stretch,
## juste un changement de couleur et une légère pulsation de taille,
## calés sur LOOP pour boucler parfaitement (capture GIF).

const BASE_COLOR := Color(0.820907, 0.511184, 0.857549, 1)
const FLASH_COLOR := Color(1.0, 0.85, 0.55, 1)
const LOOP := 3.64

var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	pivot_offset = size / 2.0
	var k := (sin(_t * TAU * 2.0 / LOOP) + 1.0) * 0.5
	modulate = BASE_COLOR.lerp(FLASH_COLOR, k * 0.45)
	scale = Vector2.ONE * (1.0 + 0.04 * k)
