extends SkillEffect
class_name VampireDrainEffect

## Drain vampirique du Mystic : en plus des dégâts et du soin, il recharge le
## bouclier, et nourrit l'énergie déjà présente (cf. Buff.ENERGY). Tout
## s'applique au lanceur, seulement si la cible a été touchée.

## `name` de la compétence à recharger.
@export var recharged_skill: String = "Shield"
@export var cooldown_cut: int = 2
## Stacks d'énergie gagnés, seulement si le lanceur en a déjà.
@export_range(1, 3) var energy_gain: int = 2


func apply(user: Character, _target: PositionSlot) -> void:
	# skill_pool : le bouclier est rechargé même depuis le masque à distance.
	for s in user.skill_pool.values():
		if s.name == recharged_skill:
			s.current_cooldown = maxi(0, s.current_cooldown - cooldown_cut)
	if user.energy_damage() > 0:
		user.add_buff(Buff.make_energy(energy_gain), user)


## Aperçu pendant le ciblage (cf. SkillPreview).
func preview_text(caster: Character, _target: Character) -> String:
	var lines: Array[String] = ["[color=#8fd3ff]Harden cooldown -%d[/color]" % cooldown_cut]
	if caster.energy_damage() > 0:
		lines.append("[color=#8fd3ff]+%d Energy[/color]" % energy_gain)
	return "\n".join(lines)
