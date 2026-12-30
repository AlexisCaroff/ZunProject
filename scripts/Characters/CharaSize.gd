class_name CharaSize
extends RefCounted
# ════════════════════════════════════════════════════════════════════
#  TAILLE DES PERSONNAGES ET ENNEMIS (combat, exploration, portes, peek,
#  camp). Les dialogues ne sont pas concernés.
#  Un seul réglage : FACTOR (1.0 = taille posée dans les scènes). Chacun
#  rétrécit autour de ses pieds : il reste posé au même endroit du sol.
# ════════════════════════════════════════════════════════════════════
const FACTOR := 0.8
## Hauteur des pieds dans les dessins (part de l'image, depuis le haut).
const FOOT := 0.915


## Hauteur des pieds dans le repère du personnage.
static func foot_y(pivot: Node2D, sprite: Control) -> float:
	return pivot.position.y + pivot.scale.y * _foot_in_pivot(sprite)


static func _foot_in_pivot(sprite: Control) -> float:
	return sprite.position.y + sprite.size.y * sprite.scale.y * FOOT


## Exploration et camp : réduit les images sous `pivot`, sans toucher à
## l'échelle du personnage ni du pivot (animées).
static func shrink_images(pivot: Node2D, sprite: Control) -> void:
	var foot := _foot_in_pivot(sprite)
	for c in pivot.get_children():
		if c is Control:
			c.position = Vector2(
					(FACTOR * (pivot.position.x + pivot.scale.x * c.position.x)
							- pivot.position.x) / pivot.scale.x,
					foot + (c.position.y - foot) * FACTOR)
			c.scale *= FACTOR


## Un point réglé pour la taille d'origine (tête, flèche…), ramené à la
## taille actuelle. `foot` : foot_y() du personnage.
static func shrink_point(p: Vector2, foot: float) -> Vector2:
	return Vector2(p.x * FACTOR, foot + (p.y - foot) * FACTOR)


## Déplace la flèche de ciblage. Son flottement ramène sans cesse `position`
## à la valeur posée dans la scène : on passe alors par l'offset du sprite.
static func move_arrow(arrow: Sprite2D, delta: Vector2) -> void:
	if "decalage" in arrow:
		arrow.offset += delta / arrow.scale
	else:
		arrow.position += delta
