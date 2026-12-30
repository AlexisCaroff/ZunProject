extends CampEffect
class_name FightBuffCampEffect

# Bonus de stat pour les `fights` prochains combats (cf.
# CharacterData.fight_buffs, rejoués par Character._ready et décomptés à la
# fin de chaque combat par CombatManager).
# `weakest_only` : entraînement (« sparring ») entre le joueur de la carte et
# sa cible : seul le plus faible des deux dans cette stat en profite.

@export_enum("ATTACK", "DEFENSE", "SPEED", "WILL_POWER", "EVASION") var stat: int = Buff.Stat.ATTACK
@export var amount: int = 2
@export var fights: int = 2
@export var weakest_only: bool = false
@export var icon: Texture2D

const _FIELD := {0: "attack", 1: "defense", 2: "initiative", 3: "willpower", 4: "evasion"}
const _LABEL := {0: "ATK", 1: "DEF", 2: "INIT", 3: "WILL", 4: "EVA"}


func apply(user: CharaCamp, target: CharaCamp):
	if target == null:
		return
	if weakest_only and user != null and user != target:
		var pair := AffinityCampEffect.sparring_pair(user, target)
		target = pair[1] if stat == Buff.Stat.DEFENSE else pair[0]
	var b := Buff.new()
	b.name = "Camp: %s %+d" % [_LABEL.get(stat, "?"), amount]
	b.description = "For the next %d fights." % fights
	b.stat = stat
	b.amount = amount
	b.duration = 999
	b.fights_left = fights
	b.icon = icon
	target.characterData.fight_buffs.append(b)
	target.say("%s %+d (%d fights)" % [_LABEL.get(stat, "?"), amount, fights], 2.0)
	if target.camp != null and target.camp.get("selected_chara") == target:
		target.camp.refresh_buffs(target.characterData)



