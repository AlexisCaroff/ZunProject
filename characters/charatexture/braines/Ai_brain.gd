extends Resource
class_name AiBrain

@export var name: String = "Default AI"
@export var description: String = "IA basique qui choisit une compétence aléatoire utilisable et une cible valide."

## Une recharge plus longue que ça est celle d'un coup spécial (avalage,
## crachat de zone…) : attack_anyway() ne la contourne jamais.
const BASIC_ATTACK_COOLDOWN := 2


## Essaie les compétences prêtes dans un ordre aléatoire jusqu'à en trouver
## une qui a une cible. « move » ne vient qu'après tout le reste.
func decide_action(owner: Character, heroes: Array, enemies: Array) -> Dictionary:
	var ready := owner.skills.filter(func(s): return s.can_use())
	ready.shuffle()

	# "spawnEnnemi" et "Mommy Grab" : seulement si rien d'autre ne convient.
	var special := func(s) -> bool: return s.name in ["spawnEnnemi", "Mommy Grab"]
	var usual := ready.filter(func(s): return s.name != "move" and not special.call(s))
	for skill in usual + ready.filter(special):
		var action := choose_target(owner, skill)
		if has_target(action):
			return action

	var attack := attack_anyway(owner)
	if not attack.is_empty():
		return attack

	for skill in ready:
		if skill.name == "move":
			return choose_target(owner, skill)
	print("%s n'a aucune action possible." % owner.characterData.Charaname)
	return {}


static func has_target(action: Dictionary) -> bool:
	return not action.get("target", []).is_empty()


## Un ennemi ne passe pas son tour et ne se déplace pas s'il peut frapper :
## quand toutes ses compétences sont en recharge, il reprend quand même une
## attaque de base (la plus proche d'être prête) qui a une cible depuis sa
## place. {} si aucune. Vaut pour toutes les IA (cf. Character.play_ai_turn).
func attack_anyway(owner: Character) -> Dictionary:
	var attacks := owner.skills.filter(func(s: Skill) -> bool:
		if s.cooldown > BASIC_ATTACK_COOLDOWN or s.name in ["spawnEnnemi", "Mommy Grab"]:
			return false
		if s.the_target_type == Skill.target_type.SELF:
			# Étreinte de celui qui tient un héros (tentacule).
			return is_instance_valid(owner.CharaGrab) \
					and s.effects.any(func(e): return e is DamageEffectGrab)
		return s.the_target_type in [
			Skill.target_type.ENNEMY, Skill.target_type.ALL_ENNEMY,
			Skill.target_type.FRONT_ENNEMY, Skill.target_type.BACK_ENNEMY])
	attacks.shuffle()
	attacks.sort_custom(func(a, b): return a.current_cooldown < b.current_cooldown)
	for s: Skill in attacks:
		var wait := s.current_cooldown
		s.current_cooldown = 0   # can_use() est revérifié par Skill.use()
		if s.can_use():
			var action := choose_target(owner, s)
			if has_target(action):
				return action
		s.current_cooldown = wait
	return {}


## Cible(s) de `skill` pour `owner`, selon son the_target_type (et sa
## portée, le taunt…). Utilisée aussi par les IA spécialisées une fois leur
## compétence choisie : une compétence de soutien vise toujours l'équipe de
## l'IA, jamais les héros. {} si aucune cible valide.
func choose_target(owner: Character, skill: Skill) -> Dictionary:
	var combat_manager = owner.combat_manager
	var ennemisPositions: Array = combat_manager.enemy_positions
	var herosPositions: Array   = combat_manager.hero_positions

	# ── Helpers : slots vivants uniquement ───────────────────────────
	# IMPORTANT : on exclut systématiquement les héros grab (.grab == true).
	# Un héros grab n'occupe plus son hero_slot — son _current_slot pointe
	# vers enemy_positions[4] (le "slot tentacule") qui n'a jamais d'occupant
	# assigné. Le cibler renvoie un slot avec occupant == null et fait
	# planter play_ai_turn / les effets de skill.
	var alive_hero_slots: Array = herosPositions.filter(
		func(p: PositionSlot) -> bool:
			return p.is_occupied() \
				and not p.occupant.is_dead() \
				and not p.occupant.characterData.grab \
				and p.occupant.characterData.current_horniness < 100
	)
	var alive_enemy_slots: Array = ennemisPositions.filter(
		func(p: PositionSlot) -> bool:
			return p.is_occupied() and not p.occupant.is_dead()
	)

	match skill.the_target_type:
		skill.target_type.SELF:
			var selfpositions: Array[PositionSlot] = []
			selfpositions.append(owner._current_slot)
			return {"skill": skill, "target": selfpositions}

		# ✅ ALL_ALLY : tous les alliés de l'IA = alive_enemy_slots
		skill.target_type.ALL_ALLY:
			print("ALL_ALLY → ", alive_enemy_slots.map(func(s): return s.occupant.characterData.Charaname if s.occupant else "vide"))
			return {"skill": skill, "target": alive_enemy_slots}

		# ✅ ALL_ENNEMY : tous les ennemis de l'IA = alive_hero_slots
		skill.target_type.ALL_ENNEMY:
			print("ALL_ENNEMY → ", alive_hero_slots.map(func(s): return s.occupant.characterData.Charaname if s.occupant else "vide"))
			return {"skill": skill, "target": alive_hero_slots}

		# ✅ FRONT_ALLY : UN allié IA en première ligne (cible unique)
		skill.target_type.FRONT_ALLY:
			var front_allies := alive_enemy_slots.filter(
				func(p: PositionSlot) -> bool: return p.position_data.isFront
			)
			if front_allies.is_empty():
				front_allies = alive_enemy_slots  # fallback
			if front_allies.is_empty():
				return {}
			var chosen: Array[PositionSlot] = [front_allies[randi() % front_allies.size()]]
			return {"skill": skill, "target": chosen}

		# ✅ BACK_ALLY : UN allié IA en deuxième ligne (cible unique)
		skill.target_type.BACK_ALLY:
			var back_allies := alive_enemy_slots.filter(
				func(p: PositionSlot) -> bool: return not p.position_data.isFront
			)
			if back_allies.is_empty():
				back_allies = alive_enemy_slots  # fallback
			if back_allies.is_empty():
				return {}
			var chosen: Array[PositionSlot] = [back_allies[randi() % back_allies.size()]]
			return {"skill": skill, "target": chosen}

		# ✅ FRONT_ENNEMY : UN héros joueur en première ligne (cible unique)
		skill.target_type.FRONT_ENNEMY:
			var front_enemies := alive_hero_slots.filter(
				func(p: PositionSlot) -> bool: return p.position_data.isFront
			)
			if front_enemies.is_empty():
				front_enemies = alive_hero_slots  # fallback
			if front_enemies.is_empty():
				return {}
			var chosen: Array[PositionSlot] = [front_enemies[randi() % front_enemies.size()]]
			return {"skill": skill, "target": chosen}

		# ✅ BACK_ENNEMY : UN héros joueur en deuxième ligne (cible unique)
		skill.target_type.BACK_ENNEMY:
			var back_enemies := alive_hero_slots.filter(
				func(p: PositionSlot) -> bool: return not p.position_data.isFront
			)
			if back_enemies.is_empty():
				back_enemies = alive_hero_slots  # fallback
			if back_enemies.is_empty():
				return {}
			var chosen: Array[PositionSlot] = [back_enemies[randi() % back_enemies.size()]]
			return {"skill": skill, "target": chosen}

	# ── Move : cible un slot ennemi selon la position requise par sa skill principale ──
	if skill.name == "move":
		# Le 5e slot ennemi est le slot « capturé » du boss (grab) : jamais une
		# destination de déplacement.
		var move_pool: Array = ennemisPositions.slice(0, 4)
		# Tout est en recharge mais il est déjà dans la bonne rangée : il passe
		# plutôt que de partir là où il ne pourrait plus attaquer ensuite.
		if not _useful_in_other_row(owner):
			return {}
		var move_target_slots: Array = []
		# Cherche la première skill d'attaque pour connaître la position requise
		var attack_skill: Skill = null
		for s in owner.skills:
			if s.name != "move":
				attack_skill = s
				break

		if attack_skill != null:
			match attack_skill.required_position:
				attack_skill.position_requirement.FRONT:
					move_target_slots = move_pool.filter(
						func(p: PositionSlot) -> bool: return p.position_data.isFront and not p.is_occupied()
					)
				attack_skill.position_requirement.BACK:
					move_target_slots = move_pool.filter(
						func(p: PositionSlot) -> bool: return not p.position_data.isFront and not p.is_occupied()
					)
				_:  # ANY
					move_target_slots = move_pool.filter(
						func(p: PositionSlot) -> bool: return not p.is_occupied()
					)

		# Rangée voulue pleine (typiquement : repoussé à l'arrière, celui qui a
		# pris sa place occupe l'avant) → échange avec un allié de cette
		# rangée. Move.gd gère l'échange quand le slot visé est occupé.
		if move_target_slots.is_empty() and attack_skill != null \
				and attack_skill.required_position != attack_skill.position_requirement.ANY:
			var want_front: bool = attack_skill.required_position == attack_skill.position_requirement.FRONT
			if owner._current_slot.position_data.isFront != want_front:
				move_target_slots = move_pool.filter(func(p: PositionSlot) -> bool:
					return p.position_data.isFront == want_front \
						and p.is_occupied() \
						and p.occupant != owner \
						and not p.occupant.is_dead() \
						and p.occupant.characterData.can_be_moved \
						and not p.occupant.characterData.immobilized \
						and not combat_manager._is_anchored(p.occupant)
				)

		# Fallback : n'importe quel slot libre
		if move_target_slots.is_empty():
			move_target_slots = move_pool.filter(func(p: PositionSlot) -> bool: return not p.is_occupied())

		if move_target_slots.is_empty():
			print("%s veut se déplacer mais aucun slot libre." % owner.characterData.Charaname)
			return {}

		var targetPos: Array[PositionSlot] = []
		targetPos.append(move_target_slots[randi() % move_target_slots.size()])
		return {"skill": skill, "target": targetPos}

	# ── Cible unique ─────────────────────────────────────────────────
	# ── Cible unique ─────────────────────────────────────────────────
	var candidate_slots: Array = []
	match skill.the_target_type:
		skill.target_type.ALLY:
			candidate_slots = alive_enemy_slots
		skill.target_type.ENNEMY:
			candidate_slots = alive_hero_slots

	# Applique le filtre de portée
	candidate_slots = _filter_by_range(skill, candidate_slots, owner)

	# Taunt (uniquement si la cible taunted_by est dans les slots filtrés)
	if owner.taunted_by != null \
			and is_instance_valid(owner.taunted_by) \
			and not owner.taunted_by.is_dead() \
			and not owner.taunted_by.characterData.grab \
			and skill.the_target_type == skill.target_type.ENNEMY:
		var taunt_slot := owner.taunted_by._current_slot
		if taunt_slot in candidate_slots:
			var result: Array[PositionSlot] = [taunt_slot]
			return {"skill": skill, "target": result}

	if candidate_slots.is_empty():
		print("%s n'a aucune cible à portée pour %s." % [owner.characterData.Charaname, skill.name])
		return {}

	var targetPos: Array[PositionSlot] = [candidate_slots[randi() % candidate_slots.size()]]
	return {"skill": skill, "target": targetPos}
	
func _filter_by_range(skill: Skill, slots: Array, owner: Character) -> Array:
	if skill.range == 3:
		return slots  # portée max, pas de filtre
	var caster_is_front: bool = owner._current_slot.position_data.isFront
	# Plus personne à viser en première ligne : l'arrière est à découvert.
	if caster_is_front and not slots.any(func(p): return p.position_data.isFront):
		return slots
	return slots.filter(func(p: PositionSlot) -> bool:
		var target_is_front: bool = p.position_data.isFront
		match skill.range:
			1: return caster_is_front and target_is_front
			2: return caster_is_front or target_is_front
		return true
	)


## Une capacité de `owner` exige-t-elle l'autre rangée, ou s'utilise-t-elle
## de partout ? (portée 1 contre les héros = première ligne, cf. Skill.can_use)
func _useful_in_other_row(owner: Character) -> bool:
	var in_front: bool = owner._current_slot.position_data.isFront
	for s in owner.skills:
		if s.name == "move":
			continue
		var melee: bool = s.range == 1 and s.the_target_type in [
			Skill.target_type.ENNEMY, Skill.target_type.ALL_ENNEMY,
			Skill.target_type.FRONT_ENNEMY, Skill.target_type.BACK_ENNEMY]
		var front_only: bool = melee or s.required_position == Skill.position_requirement.FRONT
		var back_only: bool = s.required_position == Skill.position_requirement.BACK
		if front_only and not in_front or back_only and in_front or not (front_only or back_only):
			return true
	return false


## Slot de première ligne où aller : un libre de préférence, sinon celui
## d'un allié déplaçable (Move.gd fait alors l'échange). Seuls les quatre
## vrais slots comptent — le 5e est le slot « capturé », dont l'occupant
## n'est pas déclaré alors qu'un héros avalé y est affiché.
func _front_destination(cm: CombatManager, owner: Character) -> PositionSlot:
	return _row_destination(cm, owner, true)


## Même recherche, pour la première (`front`) ou la deuxième ligne.
func _row_destination(cm: CombatManager, owner: Character, front: bool) -> PositionSlot:
	var pool: Array = cm.enemy_positions.slice(0, 4)
	var free := pool.filter(func(p: PositionSlot) -> bool:
		return p.position_data.isFront == front and not p.is_occupied())
	if not free.is_empty():
		return free[randi() % free.size()]
	var swaps := pool.filter(func(p: PositionSlot) -> bool:
		return p.position_data.isFront == front and p.is_occupied() \
			and p.occupant != owner and not p.occupant.is_dead() \
			and p.occupant.characterData.can_be_moved \
			and not p.occupant.characterData.immobilized \
			and not cm._is_anchored(p.occupant))
	if not swaps.is_empty():
		return swaps[randi() % swaps.size()]
	return null
