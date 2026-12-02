extends CampEffect
class_name CampFaithStatEffect

# Fait MONTER une jauge (lust ou guilt) des cibles d'une foi donnée.
# Ex. le Sermon : les zélotes gagnent de la culpabilité.

enum Stat { HORNY = 1, STRESS = 2 }
@export_enum("HORNY:1", "STRESS:2") var stat: int = Stat.STRESS
@export var amount: int = 5
## Foi visée (CharacterData.Faith) : NEUTRAL 0, ZEALOT 1, BARBARIAN 2.
@export_enum("NEUTRAL", "ZEALOT", "BARBARIAN") var faith: int = CharacterData.Faith.ZEALOT
## Le joueur de la carte n'est pas concerné.
@export var skip_user: bool = true


func apply(user: CharaCamp, target: CharaCamp):
	if target == null or (skip_user and target == user):
		return
	var cd := target.characterData
	if cd.faith != faith:
		return
	if stat == Stat.HORNY:
		cd.current_horniness = mini(cd.max_horniness, cd.current_horniness + amount)
	else:
		cd.current_stress = mini(cd.max_stress, cd.current_stress + amount)
	target.say("+%d %s" % [amount, "Lust" if stat == Stat.HORNY else "Guilt"], 2.0)
	target.update_display()
