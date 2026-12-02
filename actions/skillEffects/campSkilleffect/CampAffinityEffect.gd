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
#   Sparring partners : le plus faible en ATK et le plus faible en DEF
#                       (rien s'il s'agit du même personnage).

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
					t.affinity[o.Charaname] = clampi(int(t.affinity.get(o.Charaname, 0)) + gain, 0, 100)
			target.animate_heal(gain, user, Color.HOT_PINK)
		Between.SPARRING:
			# Appliqué une seule fois : quand la cible est le plus faible en ATK.
			if target.camp == null or _weakest(target.camp, "attack") != target:
				return
			var partner := _weakest(target.camp, "defense")
			if partner == null or partner == target:
				return
			_mutual(target, partner)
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
	u.affinity[t.Charaname] = clampi(int(u.affinity.get(t.Charaname, 0)) + gain, 0, 100)
	t.affinity[u.Charaname] = clampi(int(t.affinity.get(u.Charaname, 0)) + gain, 0, 100)
	b.animate_heal(gain, a, Color.HOT_PINK)


## Premier membre de l'équipe ayant la plus petite valeur de `field`.
static func _weakest(camp, field: String) -> CharaCamp:
	var best: CharaCamp = null
	for c in camp.characters:
		if c is CharaCamp and (best == null or int(c.characterData.get(field)) < int(best.characterData.get(field))):
			best = c
	return best
