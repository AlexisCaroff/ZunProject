extends SkillEffect
class_name PainAndAbsolution

## Fouet de la prêtresse. Sur un allié : soigne (lust par défaut) et lui
## inflige `ally_damage` points de stamina, tels quels. Sur un ennemi :
## DMGamount + ATK - DEF.

@export var MagicDMG: bool = false
@export var DMGamount: int = 20
@export var healamount: int = 20
## Dégâts fixes (stamina) infligés à l'allié fouetté, sans ATK ni DEF.
@export var ally_damage: int = 0
enum Stat {
	STAMINA,
	HORNY,
	STRESS
}
@export_enum("STAMINA", "HORNY", "STRESS")
var damage_target_stat: int = Stat.STAMINA
enum healStat {
	STAMINA,
	HORNY,
	STRESS
}
@export_enum("STAMINA", "HORNY", "STRESS")
var heal_target_stat: int = healStat.STAMINA
var Chartarget:Character


func apply(user: Character, target: PositionSlot) -> void:
	Chartarget = target.occupant
	if Chartarget.characterData.is_player_controlled:
		match heal_target_stat:
			healStat.STAMINA:
				Chartarget.animate_heal(healamount,user)
				Chartarget.characterData.current_stamina = min(Chartarget.characterData.max_stamina, Chartarget.characterData.current_stamina + healamount)
			healStat.HORNY:
				Chartarget.animate_heal(healamount,user, Color.PURPLE)
				Chartarget.characterData.current_horniness  = max(0, Chartarget.characterData.current_horniness - healamount)
			healStat.STRESS:
				Chartarget.animate_heal(healamount,user)
				Chartarget.characterData.current_stress = max(0, Chartarget.characterData.current_stress - healamount)
		if ally_damage > 0:
			# Source = la cible elle-même : take_damage applique alors le
			# montant tel quel (pas d'ATK - DEF), comme indiqué sur le skill.
			await Chartarget.take_damage(Chartarget, DamageEffect.Stat.STAMINA, ally_damage, false)
		Chartarget.update_ui()
	else:
		# Variable locale : modifier DMGamount changerait la ressource
		# partagée, et les dégâts doubleraient (ou fondraient) à chaque coup.
		var dmg := DMGamount
		if Chartarget.characterData.IsDemon && MagicDMG:
			dmg = dmg * 2
		if Chartarget.characterData.IsDemon && !MagicDMG:
			dmg = int(dmg * 0.5)
		Chartarget.take_damage(user, damage_target_stat, dmg+user.characterData.base_attack-Chartarget.characterData.base_defense,MagicDMG)
