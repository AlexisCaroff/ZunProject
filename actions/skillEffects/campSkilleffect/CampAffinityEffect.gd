extends CampEffect
class_name AffinityCampEffect

# Affinité, dans les deux sens. Les multiplicateurs de foi modulent le gain
# selon la cible : un sermon touche les zélotes, laisse les barbares de marbre.
#
# `between` — entre qui l'affinité monte :
#   Card user         : le joueur de la carte et chaque cible.
#   Whole party       : chaque cible et tous les autres membres (avec une
#                       carte qui vise toute l'équipe, chaque paire gagne
#                       une fois).
#   Sparring partners : le joueur de la carte et sa cible (cf. sparring_pair).

enum Between { USER, PARTY, SPARRING }

@export var amount: int = 10
@export var zealot_mult: float = 1.0
@export var neutral_mult: float = 1.0
@export var barbarian_mult: float = 1.0
@export_enum("Card user", "Whole party", "Sparring partners") var between: int = Between.USER


func gain_for(target: CharacterData) -> int:
	var m := neutral_mult
	match target.faith:
		CharacterData.Faith.ZEALOT:
			m = zealot_mult
		CharacterData.Faith.BARBARIAN:
			m = barbarian_mult
	return int(round(amount * m))


func apply(user: CharaCamp, target: CharaCamp):
	if target == null:
		return
	match between:
		Between.PARTY:
			var gain := gain_for(target.characterData)
			if gain == 0 or target.camp == null:
				return
			var t := target.characterData
			for c in target.camp.characters:
				if c is CharaCamp and c != target:
					var o: CharacterData = c.characterData
					t.change_affinity(o.Charaname, gain)
			target.animate_heal(gain, user, Color.HOT_PINK)
		Between.SPARRING:
			if user == null or user == target:
				return
			_mutual(user, target)
		_:
			if user == null or user == target:
				return
			_mutual(user, target)


func _mutual(a: CharaCamp, b: CharaCamp) -> void:
	var u := a.characterData
	var t := b.characterData
	var gain := gain_for(t)
	if gain == 0:
		b.say("...")
		return
	u.change_mutual_affinity(t, gain)
	b.animate_heal(gain, a, Color.HOT_PINK)


## Sparring entre `user` et `target` : [le plus faible des deux en ATK,
## le plus faible des deux en DEF]. À égalité en ATK c'est la cible ; à
## égalité en DEF, l'autre que celui qui a l'ATK, pour que chacun progresse.
static func sparring_pair(user: CharaCamp, target: CharaCamp) -> Array:
	var ua := int(user.characterData.attack)
	var ta := int(target.characterData.attack)
	var atk := user if ua < ta else target
	var ud := int(user.characterData.defense)
	var td := int(target.characterData.defense)
	var def: CharaCamp
	if ud == td:
		def = target if atk == user else user
	else:
		def = user if ud < td else target
	return [atk, def]


## Premier membre de l'équipe ayant la plus petite valeur de `field`.
static func _weakest(camp, field: String) -> CharaCamp:
	var best: CharaCamp = null
	for c in camp.characters:
		if c is CharaCamp and (best == null or int(c.characterData.get(field)) < int(best.characterData.get(field))):
			best = c
	return best
