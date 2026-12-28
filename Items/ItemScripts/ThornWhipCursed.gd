extends Equipment
class_name ThornWhipCursed


@export var horny_increase: int = 15
@export var buff: Buff  # icône du buff d’attaque

func on_skill_use(user: Character, skill: Skill, target: Character):
	# Vérifie que c’est la Priestess qui utilise Whip
	if user.characterData.Charaname != "Priestess":
		return

	if skill.name != "Whip":
		return

	# Vérifie que la cible est un allié
	if not target.characterData.is_player_controlled:
		return

	# 🔥 Le fouet MAUDIT inverse le heal horny :
	target.characterData.current_horniness += horny_increase
	target.characterData.current_horniness = clamp(target.characterData.current_horniness, 0, target.characterData.max_horniness)

	# 🔥 Supprimer l’effet normal (le heal horny)
	if "skill_effect_overridden" in skill:
		skill.skill_effect_overridden = true

	# 💥 Appliquer le buff d’attaque via ton système :
	

	target.add_buff(buff)

func special_effects() -> Array:
	var out: Array = [["Priestess' Whip on an ally: +%d Lust instead of its usual effect" % horny_increase, false]]
	if buff != null:
		out.append(["Priestess' Whip on an ally: %s %+d for %d turns" % [
				buff.display_name(), buff.amount, buff.duration], true])
	return out
