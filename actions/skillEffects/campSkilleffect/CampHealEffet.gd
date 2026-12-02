extends CampEffect
class_name HealCampkill
enum Stat {
	STAMINA,
	HORNY,
	STRESS
}
@export_enum("STAMINA", "HORNY", "STRESS")
var heal_target_stat: int = Stat.STAMINA
@export var amount: int = 20
## Soigne aussi le joueur de la carte (une seule fois, avec la première cible).
@export var also_user: bool = false

func apply(user: CharaCamp, target: CharaCamp):
	if also_user and user != null and user != target and not user.has_meta("_camp_heal_done"):
		user.set_meta("_camp_heal_done", true)
		_heal(user, user)
		user.remove_meta.call_deferred("_camp_heal_done")
	_heal(user, target)


func _heal(user: CharaCamp, target: CharaCamp):
	match heal_target_stat:
			Stat.STAMINA:
				target.characterData.current_stamina = min(target.characterData.max_stamina, target.characterData.current_stamina + amount)
				target.animate_heal(amount,user)
			Stat.HORNY:
				target.characterData.current_horniness = max(0, target.characterData.current_horniness - amount)
				target.animate_heal(amount,user)
			Stat.STRESS:
				target.characterData.current_stress = max(0, target.characterData.current_stress - amount)
				target.animate_heal(amount,user)
	target.update_display()
