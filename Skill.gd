extends Resource
class_name Skill

@export var name: String = "Attaque"
@export var descriptionName: String = "Attaque"
@export var description: String = "Inflige des dégâts à un ennemi"
@export var icon: Texture2D
@export var attack_sound: AudioStream
@export var barkSkill:= ""
enum position_requirement {
	ANY,
	FRONT,
	BACK
}
@export var required_position: position_requirement = position_requirement.ANY
@export var range: int = 3  # 1 = courte, 2 = moyenne, 3 = longue
enum target_type {
	ENNEMY,
	ALLY,
	SELF,
	ALL_ALLY,
	ALL_ENNEMY,
	FRONT_ENNEMY,
	BACK_ENNEMY,
	FRONT_ALLY,
	BACK_ALLY,
	EVERYONE,
	EVERY_OTHER,
	EVERYONE_ALL,
	ALL_ALLY_AND_ENNEMY_FRONT
}
@export var ImageSkill : Texture2D
@export_enum("enemy", "ally", "self", "all ally", "all ennemy", "front ennemy","back ennemy","front ally","back ally","everyone","every other","everyone all","all ally and ennemy front")
var the_target_type: int = target_type.ENNEMY
## ATTENTION : typé Array[Resource] et NON Array[SkillEffect], volontairement.
## Un Array[T] typé par script rejette silencieusement tout élément dont le
## script ne compile pas au moment du chargement — le .tres se charge, le
## tableau revient VIDE, et le moindre ré-enregistrement détruit les
## sous-ressources. C'est ce qui avait vidé les compétences du Hunter.
@export var effects: Array[Resource] = []
@export var two_target_Type: bool = false

enum second_target_type {
	ENNEMY,
	ALLY,
	SELF,
	ALL_ALLY,
	ALL_ENNEMY,
	FRONT_ENNEMY,
	BACK_ENNEMY,
	FRONT_ALLY,
	BACK_ALLY,
	EVERYONE,
	EVERY_OTHER,
	EVERYONE_ALL,
	ALL_ALLY_AND_ENNEMY_FRONT
}

@export_enum("enemy", "ally", "self", "all ally", "all ennemy", "front ennemy","back ennemy","front ally","back ally","everyone","every other","everyone all","all ally and ennemy front")
var the_second_target_type: int = second_target_type.ENNEMY
@export var second_effects: Array[Resource] = []
@export var usable_when_horny: bool = false
@export var needtarget: bool = true
@export var Actiontype : String = "attack" # attack, heal, boost
@export var cost : int =0
@export var cooldown : int=2
@export var current_cooldown: int = 0
@export var precision: int = 100
@export var allways_hit: bool = false
@export var duration : float =0.3
var owner: Character
var target1 : Array[PositionSlot]
var target2 : Array[PositionSlot]
@export var tags: Array[String] = []
var combatManager : CombatManager
var reducecost : int=0
## Tour du lanceur (Character.turncount) où la capacité a servi.
var used_turn : int = -1
var skill_effect_overridden := false
@export var is_contact: bool = false
@export var distance_contact:float = 0.0
@export var effect : PackedScene
@export var caster_effect_scene: PackedScene
## Scène VFX instanciée en enfant de chaque CIBLE au moment de l'impact
@export var target_effect_scene: PackedScene

enum EffectAnchor { NONE, HEAD, TORSO }
## Point d'ancrage du VFX du lanceur
@export var caster_effect_anchor: EffectAnchor = EffectAnchor.NONE
## Point d'ancrage du VFX de la cible
@export var target_effect_anchor: EffectAnchor = EffectAnchor.TORSO
@export var is_beneficial: bool = false
@export var skip_target_return_anim: bool = false
## L'attaque dépense un stack d'énergie du lanceur (cf. Buff.ENERGY) et en
## ajoute les dégâts aux siens. Un seul stack par lancer, même sur une zone.
@export var uses_energy: bool = false
## Le combat commence avec la recharge complète à attendre.
@export var starts_on_cooldown: bool = false
## Dégâts d'énergie ajoutés aux effets en cours d'application (DamageEffect).
var energy_bonus: int = 0
var _cast_energy: int = 0
var _cast_energy_turn: int = -1

func can_use() -> bool:
	if owner == null:
		return false
	if current_cooldown > 0:
		return false
	if required_position == position_requirement.FRONT and not owner._current_slot.position_data.isFront:
		return false
	if required_position == position_requirement.BACK and owner._current_slot.position_data.isFront:
		return false

	# Portée : un skill ennemi de portée 1 est inutilisable depuis le back
	var targets_enemy := the_target_type in [
		target_type.ENNEMY, target_type.ALL_ENNEMY,
		target_type.FRONT_ENNEMY, target_type.BACK_ENNEMY
	]
	if targets_enemy and range == 1 and not owner._current_slot.position_data.isFront:
		return false

	return true

func use(target: PositionSlot = null, secondtarget: bool = false) -> PositionSlot:
	owner.current_skill = self

	# Un allié de la cible peut s'être interposé (cf. InterceptEffect) : on
	# le substitue AVANT tout le reste, pour que le jet de précision, les
	# effets et les animations portent bien sur lui.
	target = _redirect_to_protector(target)

	if combatManager:
		combatManager.ui.log(owner.characterData.Charaname + " uses " + descriptionName)

	for eq in owner.characterData.equipped_items:
		eq.on_skill_use(owner, self, target.occupant)

	if target == null:
		return null

	if target.occupant != null:



		target.combat_manager.stop_target_selection()

		if not can_use():
			return target

		# On ne se rate pas soi-même (soin ou buff du lanceur).
		if allways_hit == false and target.occupant != owner:
			# voyeur : +5 fixe. Ajouté à `precision`, il s'accumulait à
			# chaque utilisation.
			var kink_bonus := 5 if "voyeur" in owner.characterData.tags else 0
			var effective_precision := precision + kink_bonus + (owner.characterData.precision - 100)
			var chance := effective_precision - target.occupant.characterData.evasion
			var rand := randi() % 100

			if rand >= chance:
				target.occupant.miss_animation(owner)
					# ✅ Enregistre la cible comme ratée
				if owner and owner.has_method("_missed_targets"):
					pass
				owner._missed_targets.append(target.occupant)
				return target

		_try_toad_spit(target.occupant)

		var aimed := target
		var victim: Character = target.occupant
		if uses_energy:
			# Dépensé au premier coup au but du lancer, puis valable pour
			# toutes les cibles de ce lancer.
			if _cast_energy_turn != owner.turncount:
				_cast_energy_turn = owner.turncount
				_cast_energy = owner.consume_energy()
			energy_bonus = _cast_energy

		if secondtarget:
			target = await _apply_second_effect(target)
		else:
			target = await _apply_effect(target, effects)

		energy_bonus = 0
		# Une compétence peut déplacer sa cible : on garde celle qui a été
		# touchée, sauf si un autre a pris le coup à sa place.
		if target != null and target != aimed:
			victim = target.occupant
		if not secondtarget:
			_energy_counter(victim)

	else:
		target.combat_manager.stop_target_selection()

		if secondtarget:
			target = await _apply_second_effect(target)
		else:
			target = await _apply_effect(target, effects)

	return target


## Redirige une attaque à cible unique vers l'allié qui s'est interposé
## devant la cible. Ne touche à rien d'autre : les soins, les buffs et les
## attaques de zone passent tout droit — sur une zone le protecteur est
## déjà dans la liste des cibles et la prendrait deux fois.
func _redirect_to_protector(target: PositionSlot) -> PositionSlot:
	if target == null or target.occupant == null:
		return target
	if is_beneficial or the_target_type != target_type.ENNEMY:
		return target
	if owner == null or owner.characterData == null:
		return target

	var victim: Character = target.occupant
	if victim.characterData == null:
		return target
	# Seules les attaques venues du camp adverse sont interceptables.
	if owner.characterData.is_player_controlled == victim.characterData.is_player_controlled:
		return target

	var cm: CombatManager = combatManager
	if cm == null:
		cm = owner.combat_manager
	if cm == null:
		return target

	var allies: Array = cm.heroes if victim.characterData.is_player_controlled else cm.enemies
	var guard: Character = InterceptEffect.protector_of(victim, allies)
	if guard == null or guard._current_slot == null:
		return target

	if cm.ui != null:
		cm.ui.log("%s intercepts the blow aimed at %s" % [
			guard.characterData.Charaname, victim.characterData.Charaname])
	print("🧱 ", guard.characterData.Charaname, " intercepte le coup destiné à ",
			victim.characterData.Charaname)
	return guard._current_slot


## Nom du buff posé par la potion « Toad spit » : chaque ennemi touché par
## le porteur a `amount` % de chances d'être étourdi.
const TOAD_SPIT := "Toad spit"

func _try_toad_spit(victim: Character) -> void:
	if victim == null or owner == null or victim == owner:
		return
	if victim.characterData.is_player_controlled == owner.characterData.is_player_controlled:
		return
	for b in owner.buffs:
		if b != null and b.name == TOAD_SPIT and randi() % 100 < b.amount:
			victim.characterData.stun = true
			if combatManager != null and combatManager.ui != null:
				combatManager.ui.log("%s is numbed by the toad spit!" % victim.characterData.Charaname)
			return


## `victim` vient d'être attaqué : s'il a de l'énergie, un stack part et
## blesse l'attaquant (dégâts bruts, sans attaque ni défense).
func _energy_counter(victim: Character) -> void:
	if not is_instance_valid(victim) or victim.characterData == null or victim.is_dead():
		return
	if victim.characterData.is_player_controlled == owner.characterData.is_player_controlled:
		return
	var dmg := victim.consume_energy()
	if dmg <= 0:
		return
	if combatManager != null and combatManager.ui != null:
		combatManager.ui.log("%s's energy strikes %s back" % [
				victim.characterData.Charaname, owner.characterData.Charaname])
	owner.take_damage(owner, DamageEffect.Stat.STAMINA, dmg, true)
	owner.update_ui()


func pay_cost():
	owner.characterData.current_stamina-= cost
	start_cooldown()
	owner.update_ui()


## Lance la recharge : « cooldown N » = N tours pleins du lanceur sans la
## capacité. Le tour d'utilisation ne compte pas (cf. used_turn, lu par
## Character.reduce_cooldowns).
func start_cooldown() -> void:
	if cooldown <= 0:
		return
	current_cooldown = max(cooldown - reducecost, 0)
	reducecost = 0
	used_turn = owner.turncount
	# Change Mask vient de remplacer les capacités du lanceur (dont celle-ci) :
	# la recharge passe à sa version dans le nouveau jeu.
	if not owner.skills.has(self):
		for s in owner.skills:
			for e in s.effects + s.second_effects:
				if e is ChangeSkill:
					s.current_cooldown = current_cooldown
					s.used_turn = used_turn
					break


func _apply_effect(target: PositionSlot, effects_array: Array[Resource] = effects) -> PositionSlot:
	var heallovedOnesTrigger: bool = false

	if !combatManager:
		combatManager = owner.combat_manager

	for theeffect in effects_array:
		if theeffect is DamageEffect:
			var Hunter_value: int = owner.characterData.affinity.get("Hunter", 0)
			var Priestess_value: int = target.occupant.characterData.affinity.get("Priestess", 0)
			var warrior_value: int = target.occupant.characterData.affinity.get("Warrior", 0)

			if Hunter_value > 50:
				var Hunter = combatManager.get_hero_by_name("Hunter")
				if Hunter and randf() < 0.3:
					var buff_ref := load("res://characters/kink/littleattackbuff.tres")
					var owner_ref := owner  # capture locale pour le Callable
					combatManager.queue_startSkills_affinity_reaction(func():
						await Hunter.play_affinity_reaction("there ! target that spot ! " + owner_ref.characterData.Name + " !")
						owner_ref.add_buff(buff_ref)
					)

			if warrior_value > 50:
				var warrior = combatManager.get_hero_by_name("Warrior")
				if warrior and randf() < 0.3:
					var target_name := target.occupant.characterData.Name
					combatManager.queue_startSkills_affinity_reaction(func():
						await warrior.play_affinity_reaction("look out " + target_name + " !")
						  # retarget si nécessaire
					)
				target = warrior.get_current_slot()

			if Priestess_value > 50:
				var Priestess = combatManager.get_hero_by_name("Priestess")
				if Priestess:
					heallovedOnesTrigger = true
	await combatManager.flush_startSkills_affinity_reaction()
	# Application des effets normaux — inchangée
	if not skill_effect_overridden:
		for tag in owner.characterData.tags:
			if tag == "degrader" and target != owner._current_slot:
				target.occupant.characterData.current_stress += 2
		for effecttoapply in effects_array:
			# Garde-fou : si le script d'un effet n'a pas pu être rattaché au
			# chargement (script en erreur, cache d'import périmé), l'élément
			# arrive ici en Resource nue, sans apply(). On le signale au lieu
			# de faire planter tout le combat.
			if effecttoapply == null or not effecttoapply.has_method("apply"):
				push_error("Skill « %s » : un effet est arrivé sans son script (%s). Le .tres est probablement bon — c'est le script de l'effet qui n'a pas compilé, ou le cache .godot qui est périmé." % [
					name, effecttoapply])
				continue
			effecttoapply.apply(owner, target)

	# Priestess en file après les dégâts
	if heallovedOnesTrigger and randf() < 0.5:
		var Priestess = combatManager.get_hero_by_name("Priestess")
		var target_ref := target
		combatManager.queue_endTurn_affinity_reaction(func():
			await Priestess.play_affinity_reaction("May Zun shine on " + target_ref.occupant.characterData.Charaname + " !")
			target_ref.occupant.characterData.current_stamina += 10
			await target_ref.occupant.animate_heal(10, Priestess)
		)
		heallovedOnesTrigger= false

	# Mystic en file en dernier
	var Mystic_value: int = owner.characterData.affinity.get("Mystic", 0)
	if Mystic_value > 50:
		var Mystic = combatManager.get_hero_by_name("Mystic")
		if Mystic and randf() < 0.3:
			var skill_ref := self
			combatManager.queue_endTurn_affinity_reaction(func():
				await Mystic.play_affinity_reaction(" Sprites please aid " + skill_ref.owner.characterData.Name + " !")
				if skill_ref.current_cooldown > 0:
					skill_ref.current_cooldown -= 1
			)

	return target
func _apply_second_effect(thetarget2: PositionSlot)-> PositionSlot:
	#print("apply second effect")
	thetarget2 = await _apply_effect(thetarget2, second_effects)
	return thetarget2

func select_targets(combat_manager:CombatManager):
	owner.current_skill=self
	combatManager=combat_manager
	combat_manager.ui.log("Select a target for %s" % descriptionName)
	match the_target_type:
		target_type.SELF:
			for enemy in combat_manager.enemies:
				enemy.set_targetable(false)
			for ally in combat_manager.heroes:
				ally.set_targetable(false)
			combat_manager.current_character.set_targetable(true)

		target_type.ALLY:
			for ally in combat_manager.heroes:
				ally.set_targetable(true)
				if ally.target_selected.is_connected(combat_manager._on_target_selected):
					ally.target_selected.disconnect(combat_manager._on_target_selected)
				ally.target_selected.connect(combat_manager._on_target_selected)
			for enemy in combat_manager.enemies:
				enemy.set_targetable(false)

		target_type.ENNEMY:
			var caster_is_front: bool = owner._current_slot.position_data.isFront
			for enemy in combat_manager.enemies:
				var enemy_is_front: bool = combat_manager.reaches_as_front(enemy)
				var reachable: bool = _can_reach_enemy(caster_is_front, enemy_is_front)
				if reachable:
					enemy.set_targetable(true)
					if enemy.target_selected.is_connected(combat_manager._on_target_selected):
						enemy.target_selected.disconnect(combat_manager._on_target_selected)
					enemy.target_selected.connect(combat_manager._on_target_selected)
				else:
					enemy.set_targetable(false)
			for ally in combat_manager.heroes:
				ally.set_targetable(false)

		target_type.ALL_ALLY:
			for ally in combat_manager.heroes:
				ally.set_targetable(true)
			for enemy in combat_manager.enemies:
				enemy.set_targetable(false)

		target_type.ALL_ENNEMY:
			var caster_is_front: bool = owner._current_slot.position_data.isFront
			for enemy in combat_manager.enemies:
				var enemy_is_front: bool = combat_manager.reaches_as_front(enemy)
				enemy.set_targetable(_can_reach_enemy(caster_is_front, enemy_is_front))
			for ally in combat_manager.heroes:
				ally.set_targetable(false)
		target_type.BACK_ALLY:
			for ally in combat_manager.heroes:
				if !ally._current_slot.position_data.isFront:
					ally.set_targetable(true)
				else:
					ally.set_targetable(false)

		target_type.FRONT_ALLY:
			for ally in combat_manager.heroes:
				if ally._current_slot.position_data.isFront:
					ally.set_targetable(true)
				else:
					ally.set_targetable(false)
			for enemy in combat_manager.enemies:
				enemy.set_targetable(false)
		target_type.BACK_ENNEMY:
			for enemy in combat_manager.enemies:
				if !enemy._current_slot.position_data.isFront:
					enemy.set_targetable(true)
				else:
					enemy.set_targetable(false)
			for ally in combat_manager.heroes:
				ally.set_targetable(false)

		target_type.FRONT_ENNEMY:
			for enemy in combat_manager.enemies:
				if combat_manager.reaches_as_front(enemy):
					enemy.set_targetable(true)
				else:
					enemy.set_targetable(false)
			for ally in combat_manager.heroes:
				ally.set_targetable(false)

		target_type.EVERYONE:
			var caster_is_front: bool = owner._current_slot.position_data.isFront
			for enemy in combat_manager.enemies:
				var enemy_is_front: bool = combat_manager.reaches_as_front(enemy)
				var reachable: bool = _can_reach_enemy(caster_is_front, enemy_is_front)
				if reachable:
					enemy.set_targetable(true)
					if enemy.target_selected.is_connected(combat_manager._on_target_selected):
						enemy.target_selected.disconnect(combat_manager._on_target_selected)
					enemy.target_selected.connect(combat_manager._on_target_selected)
				else:
					enemy.set_targetable(false)
			for ally in combat_manager.heroes:
				ally.set_targetable(true)

		# --- NOUVEAU : un parmi tous les autres (≠ self) ---
		target_type.EVERY_OTHER:
			for enemy in combat_manager.enemies:
				enemy.set_targetable(true)
				if enemy.target_selected.is_connected(combat_manager._on_target_selected):
					enemy.target_selected.disconnect(combat_manager._on_target_selected)
				enemy.target_selected.connect(combat_manager._on_target_selected)
			for ally in combat_manager.heroes:
				if ally == owner:
					ally.set_targetable(false)
				else:
					ally.set_targetable(true)
					if ally.target_selected.is_connected(combat_manager._on_target_selected):
						ally.target_selected.disconnect(combat_manager._on_target_selected)
					ally.target_selected.connect(combat_manager._on_target_selected)

		# --- NOUVEAU : tous les alliés + tous les ennemis (effet de groupe) ---
		target_type.EVERYONE_ALL:
			for enemy in combat_manager.enemies:
				enemy.set_targetable(true)
			for ally in combat_manager.heroes:
				ally.set_targetable(true)

		# --- NOUVEAU : 1 cible parmi TOUS les alliés OU les ennemis FRONT ---
		target_type.ALL_ALLY_AND_ENNEMY_FRONT:
			for ally in combat_manager.heroes:
				ally.set_targetable(true)
				if ally.target_selected.is_connected(combat_manager._on_target_selected):
					ally.target_selected.disconnect(combat_manager._on_target_selected)
				ally.target_selected.connect(combat_manager._on_target_selected)
			for enemy in combat_manager.enemies:
				if combat_manager.reaches_as_front(enemy):
					enemy.set_targetable(true)
					if enemy.target_selected.is_connected(combat_manager._on_target_selected):
						enemy.target_selected.disconnect(combat_manager._on_target_selected)
					enemy.target_selected.connect(combat_manager._on_target_selected)
				else:
					enemy.set_targetable(false)

func select_second_target(combat_manager:CombatManager):

	match the_second_target_type:
		second_target_type.SELF:
			var selfposition: Array[PositionSlot]
			selfposition.append(combat_manager.current_character._current_slot)
			print("affect self")
			combat_manager._on_target_selected(selfposition)

		second_target_type.ALLY:
			combat_manager.ui.log("Now select an ally")
			for ally in combat_manager.heroes:
				ally.set_targetable(true)
				if ally.target_selected.is_connected(combat_manager._on_target_selected):
					ally.target_selected.disconnect(combat_manager._on_target_selected)
				ally.target_selected.connect(combat_manager._on_target_selected)
			for enemy in combat_manager.enemies:
				enemy.set_targetable(false)

		second_target_type.ENNEMY:
			combat_manager.ui.log("Now select an ennemy to target")
			for enemy in combat_manager.enemies:
				enemy.set_targetable(true)
				if enemy.target_selected.is_connected(combat_manager._on_target_selected):
					enemy.target_selected.disconnect(combat_manager._on_target_selected)
				enemy.target_selected.connect(combat_manager._on_target_selected)
			for ally in combat_manager.heroes:
				ally.set_targetable(false)

		second_target_type.ALL_ALLY:
			for ally in combat_manager.heroes:
				ally.set_targetable(true)

		second_target_type.ALL_ENNEMY:
			for enemy in combat_manager.enemies:
				enemy.set_targetable(true)

		second_target_type.BACK_ALLY:
			combat_manager.ui.log("Now select an ally")
			for ally in combat_manager.heroes:
				if !ally._current_slot.position_data.isFront:
					ally.set_targetable(true)

		second_target_type.FRONT_ALLY:
			combat_manager.ui.log("Now select an ally")
			for ally in combat_manager.heroes:
				if ally._current_slot.position_data.isFront:
					ally.set_targetable(true)
		second_target_type.BACK_ENNEMY:
			combat_manager.ui.log("Now select an ennemy to target")
			for enemy in combat_manager.enemies:
				if !enemy._current_slot.position_data.isFront:
					enemy.set_targetable(true)

		second_target_type.FRONT_ENNEMY:
			combat_manager.ui.log("Now select an ennemy to target")
			for enemy in combat_manager.enemies:
				if combat_manager.reaches_as_front(enemy):
					enemy.set_targetable(true)

		# --- NOUVEAUX (second target) ---
		second_target_type.EVERY_OTHER:
			for enemy in combat_manager.enemies:
				enemy.set_targetable(true)
				if enemy.target_selected.is_connected(combat_manager._on_target_selected):
					enemy.target_selected.disconnect(combat_manager._on_target_selected)
				enemy.target_selected.connect(combat_manager._on_target_selected)
			for ally in combat_manager.heroes:
				if ally == owner:
					ally.set_targetable(false)
				else:
					ally.set_targetable(true)
					if ally.target_selected.is_connected(combat_manager._on_target_selected):
						ally.target_selected.disconnect(combat_manager._on_target_selected)
					ally.target_selected.connect(combat_manager._on_target_selected)

		second_target_type.EVERYONE_ALL:
			for enemy in combat_manager.enemies:
				enemy.set_targetable(true)
			for ally in combat_manager.heroes:
				ally.set_targetable(true)

		second_target_type.ALL_ALLY_AND_ENNEMY_FRONT:
			for ally in combat_manager.heroes:
				ally.set_targetable(true)
				if ally.target_selected.is_connected(combat_manager._on_target_selected):
					ally.target_selected.disconnect(combat_manager._on_target_selected)
				ally.target_selected.connect(combat_manager._on_target_selected)
			for enemy in combat_manager.enemies:
				if combat_manager.reaches_as_front(enemy):
					enemy.set_targetable(true)
					if enemy.target_selected.is_connected(combat_manager._on_target_selected):
						enemy.target_selected.disconnect(combat_manager._on_target_selected)
					enemy.target_selected.connect(combat_manager._on_target_selected)
				else:
					enemy.set_targetable(false)

func end_turn(combat_manager):
	pay_cost()
	combat_manager.current_character.end_turn()
	#combat_manager.pending_skill = null
	combat_manager.turn_queue.append(combat_manager.current_character)
	combat_manager.next_turn()

func has_tag(tag: String) -> bool:
	return tag in tags

## Infobulle (BBCode) : nom, ligne d'effet, puis cible et conditions en
## plus discret. `description` est écrite sur ce modèle (une ligne par bloc).
## Une ligne chiffre les dégâts / soins de base du lanceur (cf. power_lines),
## juste avant « Target: ». `cd` : fiche à utiliser hors combat (sans owner).
func tooltip_bbcode(name_size := 24, cd: CharacterData = null) -> String:
	var lines := description.split("\n")
	var at := lines.size()
	for i in range(1, lines.size()):
		if lines[i].begins_with("Target:"):
			at = i
			break
	var power := power_lines(cd)
	var out := "[font_size=%d][color=#f2d38a]%s[/color][/font_size]" % [name_size, descriptionName]
	if lines.size() > 0 and lines[0] != "":
		out += "\n" + lines[0]
	if at > 1:
		out += "\n[color=#b5a993]%s[/color]" % "\n".join(lines.slice(1, at))
	if not power.is_empty():
		out += "\n" + "\n".join(power)
	if lines.size() > at:
		out += "\n[color=#b5a993]%s[/color]" % "\n".join(lines.slice(at))
	return "[center]%s[/center]" % out


## Calcul des dégâts et soins avant la défense / volonté de la cible, avec
## l'attaque actuelle du lanceur (mêmes règles que Character.take_damage).
func power_lines(cd: CharacterData = null) -> Array[String]:
	var out: Array[String] = []
	var caster: Character = owner if is_instance_valid(owner) else null
	if cd == null and caster != null:
		cd = caster.characterData
	if cd == null:
		return out
	var energy := caster.energy_damage() if uses_energy and caster != null else 0
	for e in effects:
		_power_of(e, cd, energy, the_target_type == target_type.SELF, out)
	if two_target_Type:
		for e in second_effects:
			_power_of(e, cd, energy, the_second_target_type == second_target_type.SELF, out)
	return out


func _power_of(e, cd: CharacterData, energy: int, on_self: bool, out: Array[String]) -> void:
	var line := ""
	if e is DamageEffect or e is DamageEffectGrab:
		line = _dmg_power(e.damage_target_stat, e.amount,
				[] if on_self else [[cd.attack, "ATK"], [energy, "Energy"]], on_self)
	elif e is PainAndAbsolution:
		line = _dmg_power(e.damage_target_stat, e.DMGamount,
				[[cd.base_attack, "base ATK"], [cd.attack, "ATK"]], false)
		_add_power(_heal_power(e.heal_target_stat, e.healamount), out)
	elif e is HealEffect:
		line = _heal_power(e.heal_target_stat, e.amount)
	elif e is ConditionalEffect:
		_power_of(e.effect_if_true, cd, energy, on_self, out)
		_power_of(e.effect_if_false, cd, energy, on_self, out)
	_add_power(line, out)


func _add_power(line: String, out: Array[String]) -> void:
	if line != "" and not out.has(line):
		out.append(line)


func _dmg_power(stat: int, amount: int, bonus: Array, on_self: bool) -> String:
	# L'attaque ne s'ajoute qu'aux dégâts de stamina.
	if stat != DamageEffect.Stat.STAMINA:
		var lust := stat == DamageEffect.Stat.HORNY
		return "[color=%s]%s: +%d%s[/color]" % [
				SkillPreview.C_LUST if lust else SkillPreview.C_GUILT,
				"Lust" if lust else "Guilt", amount, "" if on_self else " (before WILL)"]
	var total := amount
	var terms := str(amount)
	for b in bonus:
		if b[0] != 0:
			total += b[0]
			terms += " %s %d %s" % ["+" if b[0] > 0 else "-", absi(b[0]), b[1]]
	if terms != str(amount):
		terms += " = %d" % maxi(total, 0)
	return "[color=%s]Damage: %s%s[/color]" % [SkillPreview.C_DMG, terms, "" if on_self else " (before DEF)"]


func _heal_power(stat: int, amount: int) -> String:
	match stat:
		HealEffect.Stat.HORNY:
			return "[color=%s]Heal: -%d Lust[/color]" % [SkillPreview.C_HEAL, amount]
		HealEffect.Stat.STRESS:
			return "[color=%s]Heal: -%d Guilt[/color]" % [SkillPreview.C_HEAL, amount]
	return "[color=%s]Heal: +%d stam[/color]" % [SkillPreview.C_HEAL, amount]


## Personnages que la capacité peut viser depuis la place actuelle du lanceur
## (mêmes règles que select_targets, sans rien modifier).
func possible_targets(cm: CombatManager) -> Array[Character]:
	var out: Array[Character] = []
	if owner == null or owner._current_slot == null:
		return out
	var front: bool = owner._current_slot.position_data.isFront
	if (required_position == position_requirement.FRONT and not front) \
			or (required_position == position_requirement.BACK and front):
		return out
	# Portée 1 : inutilisable depuis l'arrière (cf. can_use).
	if range == 1 and not front and the_target_type in [target_type.ENNEMY,
			target_type.ALL_ENNEMY, target_type.FRONT_ENNEMY, target_type.BACK_ENNEMY]:
		return out
	var moving := PositionSlot.skill_moves(self)
	for h in cm.heroes:
		if not is_instance_valid(h) or h._current_slot == null:
			continue
		var h_front: bool = h._current_slot.position_data.isFront
		var ok := false
		match the_target_type:
			target_type.SELF: ok = h == owner
			target_type.ALLY, target_type.ALL_ALLY, target_type.EVERYONE, \
			target_type.EVERYONE_ALL, target_type.ALL_ALLY_AND_ENNEMY_FRONT: ok = true
			target_type.EVERY_OTHER: ok = h != owner
			target_type.FRONT_ALLY: ok = h_front
			target_type.BACK_ALLY: ok = not h_front
		# Se déplacer sur soi-même, ou en étant immobilisé, ne fait rien.
		if moving and (h == owner or owner.characterData.immobilized \
				or h.characterData.immobilized or not h.characterData.can_be_moved):
			ok = false
		if ok:
			out.append(h)
	for e in cm.enemies:
		if not is_instance_valid(e) or e._current_slot == null:
			continue
		var e_front: bool = cm.reaches_as_front(e)
		var ok := false
		match the_target_type:
			target_type.ENNEMY, target_type.ALL_ENNEMY, target_type.EVERYONE:
				ok = _can_reach_enemy(front, e_front)
			target_type.FRONT_ENNEMY, target_type.ALL_ALLY_AND_ENNEMY_FRONT: ok = e_front
			target_type.BACK_ENNEMY: ok = not e._current_slot.position_data.isFront
			target_type.EVERY_OTHER, target_type.EVERYONE_ALL: ok = true
		if ok:
			out.append(e)
	return out


func _can_reach_enemy(caster_is_front: bool, target_is_front: bool) -> bool:
	match range:
		1:
			# Portée 1 : seulement depuis front, seulement front ennemis
			return caster_is_front and target_is_front
		2:
			if caster_is_front:
				return true           # Front atteint tout
			else:
				return target_is_front  # Back atteint seulement les fronts ennemis
		3:
			return true               # Portée maximale, toujours accessible
		_:
			return true
