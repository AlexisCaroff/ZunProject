extends Resource
class_name PositionData

@export var index: int
@export var scale: Vector2 = Vector2.ONE
@export var buff: Buff
@export var is_enemy: bool = false  # true si c’est une position ennemie
@export var isFront: bool = false


## Échelle des personnages à cette position (cf. CharaSize.FACTOR).
func chara_scale() -> Vector2:
	return scale * CharaSize.FACTOR
