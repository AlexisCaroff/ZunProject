extends Node
class_name CombatManager
@onready var ResultScreen_label =$"../ResultScreen"
# characters combat
var heroes: Array[Character] = []
var enemies: Array[Character] = []
var turn_queue: Array[Character] = []
var current_character: Character = null
var ui: Control = null
@export var HERO_START_POS = Vector2(100, 600)
@export var ENEMY_START_POS = Vector2(1200, 600)
@export var SPACING_Y = 250
@export var _pending_skill: Skill = null
@export var turnNumber : int = 0
var round_number : int = 1
## Effets appliqués à tous les héros au début de chaque round (buff passif, allié invisible…)
@export var round_effects : Array[SkillEffect] = []
@export_file("*.tscn") var target_scene : String
@onready var ShadowBackground: Sprite2D = $"../Gradiant"
#save
var saved_data : Array = []

var pending_skill: Skill:
	get:
		#print("GET pending_skill →", _pending_skill)
		return _pending_skill
	set(value):
		#print("SET pending_skill →", value)
		_pending_skill = value

@onready var hero_positions: Array[PositionSlot]=[]
@onready var enemy_positions: Array[PositionSlot] =[]
var combatChara = 	load("res://characters/CombatChara.tscn")

@export var cristal_texture = preload("res://UI/cristalIcon.png")
@export var encounter: CombatEncounter

# ── Butin aléatoire ──────────────────────────────────────────────────
## Nombre de tirages dans la table globale du GameManager à la victoire.
## -1 = la valeur réglée sur la table elle-même.
@export var loot_bonus_rolls: int = -1
## Chance qu'un tirage donne quelque chose. -1 = valeur de la table.
@export_range(-1.0, 1.0, 0.05) var loot_drop_chance: float = -1.0

# ── Argent ───────────────────────────────────────────────────────────
## Probabilité que la rencontre rapporte de l'argent.
@export_range(0.0, 1.0, 0.05) var money_chance: float = 0.6
## Fourchette du montant tiré (bornes incluses).
@export var money_min: int = 5
@export var money_max: int = 25
## Icône de la bourse sur l'écran de victoire.
@export var money_texture: Texture2D = preload("res://UI/UI boxes/UI_crystal.png")

# ── Prisonniers ──────────────────────────────────────────────────────
## Ennemis NON démons mis hors combat : ils sont ramenés à la victoire.
## Les démons, eux, donnent des cristaux (cf. nb_crystaleloot).
var nb_prisoners: int = 0

#stat combat manager
@onready var audio = $AudioStreamPlayer2D
@onready var canvas =$"../CanvasLayer"

enum CombatState {
	IDLE,
	SELECTING_FIRST_TARGET,
	SELECTING_SECOND_TARGET,
	TURN_START,
	TURN_PRE_EFFECTS,
	TURN_ACTION_SELECTION,
	TURN_ACTION_EXECUTION,
	TURN_POST_EFFECTS,
	TURN_END
}
var combat_state: CombatState = CombatState.IDLE
var startcombat = true
var nb_crystaleloot :int = 0
var ennemy_are_ambushed : bool = false
var heroes_are_ambushed : bool = false
const SELECTOR_TEX = preload("res://UI/UI boxes/UI_combat_selector.png")
var selectorChara : Sprite2D
var gm: GameManager
var combatEnd: bool = false
## L'écran de victoire n'est ouvert qu'une fois par combat.
var _victory_shown := false
@onready var ScreenLooseChara= $"../CanvasLayer/BadEnd"
var cam : Camera
var pause: bool = false
@onready var passButton=$"../CanvasLayer/ActionPass"
var endTurn_affinity_reaction_queue: Array[Callable] = []
var startSkills_affinity_reaction_queue: Array[Callable]=[]
@onready var hero_skillP:  Node2D = $HeroSkillP
@onready var hero_skillP2: Node2D = $HeroSkillP2
@onready var hero_skillP3: Node2D = $HeroSkillP3
@onready var enemy_skillP: Node2D = $EnemySkillP
@onready var enemy_skillP2: Node2D = $EnemySkillP2
@onready var enemy_skillP3: Node2D = $EnemySkillP3

# --- Outline du bouton de skill sélectionné ---------------------------
## Largeur de l'outline au repos (valeur du shader des boutons) — typiquement 0
const OUTLINE_WIDTH_NORMAL := 0.0
## Largeur de l'outline quand un skill est en cours de sélection de cible
const OUTLINE_WIDTH_SELECTED := 4.0
var _outlined_skill_button: Button = null


func _ready():
	# Point d'entrée pour les UI hors hiérarchie du combat : l'inventaire du
	# menu perso doit savoir qui joue pour lui faire boire une potion.
	add_to_group("combat_manager")
	gm= get_tree().root.get_node("GameManager") as GameManager
	cam = get_viewport().get_camera_2d()
	for child in $"../HeroPosition".get_children():
		if child is PositionSlot:
			hero_positions.append(child)

	for child in $"../ennemiePosition".get_children():
		if child is PositionSlot:
			enemy_positions.append(child)

	if heroes_are_ambushed:
		show_ambush_message("heroes surprised!", Color(1, 0.2, 0.2))
	elif ennemy_are_ambushed:
		show_ambush_message("ennemies are surprised ", Color(0.2, 1, 0.2))
	if startcombat ==true:
		_start()
	passButton.connect("button_down",PassButtonDown)

func show_ambush_message(text: String, _color: Color):
	var label = $"../CanvasLayer/AmbushLabel"
	label.text = text
	label.z_index=21
	label.scale = Vector2(0.1, 0.1)
	label.modulate.a = 0.0
	label.visible=true



	label.pivot_offset = label.size / 2

	var tween = create_tween()
	tween.tween_property(label, "scale", Vector2(1.2, 1.2), 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 1.0, 0.3)
	tween.tween_interval(1.0)
	tween.parallel().tween_property(label, "scale", Vector2(1.5, 1.5), 0.6)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.6)
	tween.finished.connect(func():
		if is_instance_valid(label):
			label.queue_free()
	)


func _start():
	if GameState.current_phase == GameStat.GamePhase.COMBAT:
		ui = get_parent()
		enemy_positions = [
			$"../ennemiePosition/position1",
			$"../ennemiePosition/position2",
			$"../ennemiePosition/position3",
			$"../ennemiePosition/position4",
			$"../ennemiePosition/position5",
		]

		# ── Séquence d'intro boss AVANT le spawn ─────────────────────────
		var boss_intro := get_parent().get_parent().get_node_or_null("BossIntroSequence") as BossIntroSequence
		if boss_intro:
			await get_tree().process_frame
			var result: Dictionary = await boss_intro.run_sequence(cam)

			var chosen_scene: PackedScene = result.get("scene", null)
			if chosen_scene != null:
				# Le joueur a cédé → on quitte cette scène et on en charge une autre.
				# On met à jour l'encounter dans le RoomResource avant de partir
				# pour que la nouvelle scène le récupère si besoin.
				var chosen_encounter: CombatEncounter = result.get("encounter", null)
				if chosen_encounter != null:
					gm.current_room_Ressource.encounter = chosen_encounter
				gm._enter_scene_in_current_room(chosen_scene)
				return   # ← stoppe _start(), rien ne se spawne ici

			# Branche normale (résistance) : on change juste l'encounter
			var chosen_encounter: CombatEncounter = result.get("encounter", null)
			if chosen_encounter != null:
				encounter = chosen_encounter
		# ─────────────────────────────────────────────────────────────────

		# Spawn héros
		print("Aucune sauvegarde -> Spawn des héros par défaut")
		# Les héros reprennent la formation choisie en exploration. Chara_position
		# était auparavant réécrit avec l'ordre de spawn, ce qui annulait tout
		# réarrangement fait par le joueur avant d'entrer en combat.
		var taken_slots: Array[int] = []
		for i in gm.characters.size():
			var charaData = gm.characters[i]
			var chara: Character = combatChara.instantiate()
			chara.characterData = charaData
			add_child(chara)
			chara.combat_manager = self
			heroes.append(chara)
			print("spawn " + chara.characterData.Charaname)
			if gm.teamCorrupted:
				chara.sprite.flip_h=true

				chara.pivot.position.x += -150
			var slot_index := _resolve_hero_slot(chara, taken_slots)
			taken_slots.append(slot_index)
			chara.characterData.Chara_position = slot_index
			var slot = hero_positions[slot_index]
			move_character_to(chara, slot, 0)

			chara.update_stats()
			# La stamina n'est pas rendue entre les combats : le héros garde celle
			# qu'il avait (1 au minimum, jamais K.O. d'entrée).
			chara.characterData.current_stamina = clampi(chara.characterData.current_stamina, 1, chara.characterData.max_stamina)
			chara.characterData.current_stress = clamp(chara.characterData.current_stress, 0, chara.characterData.max_stress)
			chara.characterData.current_horniness = clamp(chara.characterData.current_horniness, 0, chara.characterData.max_horniness)
			chara.ShadowBackground = ShadowBackground

			if heroes_are_ambushed:
				chara.surprised()
			chara.update_ui()

		# Spawn ennemis (encounter est maintenant le bon)
		for i in encounter.enemy_scenes.size():
			var chara: Character = encounter.enemy_scenes[i].instantiate()
			chara.characterData = chara.characterData.duplicate()
			# Difficulté propre à la rencontre (la fiche est déjà une copie).
			chara.characterData.base_max_stamina = roundi(
					chara.characterData.base_max_stamina * encounter.enemy_stamina_scale)
			chara.characterData.base_attack += encounter.enemy_attack_bonus
			add_child(chara)
			chara.combat_manager = self
			enemies.append(chara)
			chara.ShadowBackground = ShadowBackground
			var slot_index = i
			if i < encounter.enemy_slots.size():
				slot_index = clampi(encounter.enemy_slots[i], 0, enemy_positions.size() - 1)
			var slot = enemy_positions[slot_index]
			move_character_to(chara, slot, 0)
			if chara.characterData.Charaname == "Mommy":
				enemy_positions[slot_index + 1].occupant = chara
			if chara.characterData:
				chara.update_stats()
				chara.characterData.current_stamina = chara.characterData.max_stamina
				chara.characterData.current_stress = clamp(chara.characterData.current_stress, 0, chara.characterData.max_stress)
				chara.characterData.current_horniness = clamp(chara.characterData.current_horniness, 0, chara.characterData.max_horniness)

			if ennemy_are_ambushed:
				chara.surprised()
			chara.update_ui()

		ui.set_MenuPerso(gm.characters)
		_start_combat_flow()

	for chara in heroes + enemies:
		chara.skill_animation_started.connect(_on_skill_animation_started)
		chara.skill_animation_finished.connect(_on_skill_animation_finished)

	# --- Assure que chaque bouton de skill a sa propre instance de
	# ShaderMaterial (sinon ils partageraient l'outline_width).
	_ensure_unique_skill_button_materials()


# ════════════════════════════════════════════════════════════════════
#  TUTORIEL DE LA LUST (combat du tutoriel)
# ════════════════════════════════════════════════════════════════════
## Jauges de lust des héros masquées (lues aussi par PositionSlot quand un
## héros change de case).
var lust_hidden: bool = false
var _lust_baseline: Dictionary = {}   # Character -> lust au début du combat
## L'ennemi déclencheur vient de jouer : dialogue au prochain tour.
var _lust_trigger_pending: bool = false
## Délai entre la fin de l'action du Spitter et l'ouverture du dialogue.
@export var lust_tutorial_delay: float = 0.5


func _setup_lust_tutorial() -> void:
	var room: RoomResource = gm.current_room_Ressource
	if room == null or room.combat_lust_tutorial == null or gm.tutorials.get("lust", false):
		return
	lust_hidden = true
	_lust_baseline.clear()
	for hero in heroes:
		if is_instance_valid(hero):
			_lust_baseline[hero] = hero.characterData.current_horniness
	_apply_lust_visibility()


func _apply_lust_visibility() -> void:
	var shown := not lust_hidden
	for hero in heroes:
		if is_instance_valid(hero) and hero._current_slot and hero._current_slot.CharaUI:
			set_chara_ui_lust_visible(hero._current_slot.CharaUI, shown)
	if ui:
		# Culpabilité masquée avec la lust : elle apparaît en même temps.
		for path in ["CanvasLayer/StatLustIcon", "CanvasLayer/Horny2", "CanvasLayer/LustProgressBar",
				"CanvasLayer/StatGuiltIcon", "CanvasLayer/Guilt2", "CanvasLayer/GuiltProgressBar"]:
			var n := ui.get_node_or_null(path) as CanvasItem
			if n != null:
				n.visible = shown


static func set_chara_ui_lust_visible(chara_ui, shown: bool) -> void:
	for key in ["TheHornyBar", "LustProgressBar", "LustProgressBarSeparator"]:
		var n = chara_ui.get(key)
		if n is CanvasItem:
			n.visible = shown


## Combat du tutoriel : l'ennemi déclencheur joue toujours la même action
## (lust_tutorial_skill sur lust_tutorial_target), pour que le dialogue qui
## suit colle à ce qu'on vient de voir. {} = l'IA décide normalement (skill
## en recharge, cible hors de combat…).
var _forced_action_done: bool = false

func forced_ai_decision(c: Character) -> Dictionary:
	var room: RoomResource = gm.current_room_Ressource
	if _forced_action_done or room == null or room.lust_tutorial_after == "" 			or room.lust_tutorial_skill == "":
		return {}
	if c.characterData.Charaname != room.lust_tutorial_after:
		return {}
	var skill: Skill = null
	for s in c.skills:
		# Nom interne, nom affiché ou nom du fichier .tres : on accepte les trois.
		var wanted := room.lust_tutorial_skill
		if s.name == wanted or s.descriptionName == wanted \
				or s.resource_path.get_file().get_basename() == wanted:
			skill = s
			break
	if skill == null:
		push_warning("Tutoriel : %s n'a pas la compétence %s." % [c.characterData.Charaname, room.lust_tutorial_skill])
		return {}
	var target := get_hero_by_name(room.lust_tutorial_target)
	if target == null or not is_instance_valid(target) or target.is_dead() 			or target.characterData.grab or target._current_slot == null:
		push_warning("Tutoriel : cible %s indisponible." % room.lust_tutorial_target)
		return {}
	# Première action de cet ennemi uniquement, et sans condition : ni
	# recharge, ni position requise (Skill.use() revérifie can_use()), ni
	# raté — sinon le dialogue qui suit n'aurait plus de sens. Les skills
	# sont dupliquées par personnage (_updateSkills) : seul ce Spitter change.
	_forced_action_done = true
	skill.current_cooldown = 0
	skill.required_position = Skill.position_requirement.ANY
	skill.allways_hit = true
	print("🎯 Tutoriel : %s utilise %s sur %s" % [c.characterData.Charaname, skill.name, target.characterData.Charaname])
	var slots: Array[PositionSlot] = [target._current_slot]
	return {"skill": skill, "target": slots}


## Appelé entre deux tours : si un héros a pris de la lust (coup, poison,
## avalage…), dialogue du tutoriel, combat en pause, héros masqués pour ne
## laisser voir que les ennemis. Une seule fois.
func _maybe_lust_tutorial() -> void:
	if not lust_hidden:
		return
	# Déclenché par la première action de l'ennemi désigné par la salle
	# (lust_tutorial_after), pas par un gain de lust : certains héros en
	# prennent en attaquant (tag « sadist »…), ce qui le lançait trop tôt.
	if not _lust_trigger_pending or not gm.tutorial_once("lust"):
		return
	_lust_trigger_pending = false

	GameState.Pause = true
	# Petite pause après l'attaque du Spitter, le temps de la voir, avant que
	# le dialogue ne s'ouvre (le combat est déjà figé par Pause).
	if lust_tutorial_delay > 0.0:
		await get_tree().create_timer(lust_tutorial_delay).timeout
	var hidden_uis: Array = []
	for hero in heroes:
		if is_instance_valid(hero):
			hero.visible = false
			if hero._current_slot and hero._current_slot.CharaUI and hero._current_slot.CharaUI.visible:
				hero._current_slot.CharaUI.visible = false
				hidden_uis.append(hero._current_slot.CharaUI)
	var overlay = gm.show_history_scene(gm.current_room_Ressource.combat_lust_tutorial)
	await overlay.history_finished
	for hero in heroes:
		if is_instance_valid(hero):
			hero.visible = true
	for cui in hidden_uis:
		if is_instance_valid(cui):
			cui.visible = true
	# Retour au combat : les jauges de lust apparaissent.
	lust_hidden = false
	_apply_lust_visibility()
	# Didacticiel de la lust (nœud LustTuto de la scène de combat), juste
	# après le dialogue. Le combat reprend quand il est refermé.
	var tuto := get_tree().get_first_node_in_group("tuto_lust")
	if tuto != null:
		tuto.showTuto()
		await tuto.closed
	GameState.Pause = false


func _start_combat_flow() -> void:
	_setup_lust_tutorial()
	if ui:
		ui.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Animatique et histoire pré-combat (système existant)
	if gm.current_room_Ressource.before_combat_scene_History:
		var overlay = gm.show_history_scene(gm.current_room_Ressource.before_combat_scene_History)
		await overlay.history_finished
	if gm.current_room_Ressource.before_combat_Animatic_scene:
		var overlay = gm.show_Animatic_scene(gm.current_room_Ressource.before_combat_Animatic_scene, cam)
		await overlay.Animatic_finished


	await _play_opening_bark()

	if ui:
		ui.mouse_filter = Control.MOUSE_FILTER_STOP

	start_combat()


## Réplique d'un ennemi avant le premier tour (CombatEncounter.opening_bark_*).
## On attend que la bulle ait disparu pour lancer le combat.
func _play_opening_bark() -> void:
	if encounter == null or encounter.opening_bark_text == "":
		return
	for e in enemies:
		if is_instance_valid(e) and e.characterData != null \
				and e.characterData.Charaname == encounter.opening_bark_speaker:
			await get_tree().create_timer(0.4).timeout
			await e.show_bark(encounter.opening_bark_text, -1.0, 3.0)
			return

func start_combat():
	combat_state = CombatState.IDLE
	var all_characters: Array[Character] = []
	all_characters.append_array(heroes)
	all_characters.append_array(enemies)
	turn_queue = build_turn_queue(all_characters)
	ui.update_turn_queue_ui(turn_queue)
	create_selector_sprite()
	next_turn()

func build_turn_queue(characters: Array[Character]) -> Array[Character]:
	var queue: Array[Character] = characters.duplicate()
	queue.sort_custom(func(a: Character, b: Character) -> bool:
		# compare via characterData.initiative
		return a.characterData.initiative > b.characterData.initiative
	)
	return queue
func is_pause() -> bool:
	return pause


func next_turn():
	while is_animation_playing():
		await get_tree().process_frame

	# Attendus : sans await, le tour suivant démarrait pendant leur
	# animation (avancée du front) et relançait la victoire.
	await _check_victory()
	if combatEnd:
		return
	await _check_defeat()
	if combatEnd:
		return

	await _maybe_lust_tutorial()

	while is_pause():
		await get_tree().process_frame
	while GameState.Pause:
		await get_tree().process_frame

	if combatEnd:
		return

	turnNumber += 1

	# ── Compteur de round ─────────────────────────────────────────────
	if not turn_queue.is_empty() and turnNumber > turn_queue.size():
		round_number += 1
		turnNumber = 1
		print("⚔️ Round ", round_number, " !")
		await _trigger_round_effects()

	if turn_queue.is_empty():
		turn_queue = build_turn_queue(heroes + enemies)
		ui.update_turn_queue_ui(turn_queue)
	ui.update_turn_queue_ui(turn_queue)
	current_character = turn_queue.pop_front()
	_turn_passed = false

	for char in turn_queue:
		char.resetVisuel()

	if current_character.characterData.acte_twice:
		current_character.characterData.acte_twice = false
		turn_queue.push_front(current_character)
		print("Hunter Acte_twice")
	await get_tree().process_frame

	for position in enemy_positions:
		if position.occupant == null:
			position.CharaUI.visible = false

	ui.hide_Panel_action()

	selectorChara.position = current_character._current_slot.CharaUI.global_position if current_character._current_slot else Vector2.ZERO
	selectorChara.position.y += 45
	if current_character.characterData.is_player_controlled:
		selectorChara.modulate = Color(0.9, 0.95, 0.7)
	else:
		selectorChara.modulate = Color(0.1, 0.1, 0.1)

	current_character.start_turn()

	for chara in turn_queue:
		chara.update_ui()

	# Compétences à l'écran seulement quand le joueur peut s'en servir : ni
	# pendant le tour d'un ennemi, ni pour un héros qui passe son tour.
	ui.show_skills(_player_can_act(current_character))

	# ══════════════════════════════════════════════════════════════════
	#  CHECKS D'INCAPACITÉ — TOUT EN HAUT, avant tout affichage UI
	# ══════════════════════════════════════════════════════════════════

	# ── Stamina épuisée ──
	if current_character.characterData.current_stamina <= 0:
		print("🚫 SKIP (tired): ", current_character.characterData.Charaname)
		ui.log(current_character.characterData.Charaname + " is tired")
		await end_currentChara_Turn()
		return

	# ── Stun / Surprise ──
	# Avant la lust max : un personnage étourdi perd son tour, sans que
	# ses kinks aient l'occasion de prendre le dessus.
	# IMPORTANT : on traite le stun AVANT d'afficher le menu joueur,
	# sinon l'UI flash brièvement pour rien.
	if current_character.characterData.stun == true:
		print("🚫 SKIP (stun): ", current_character.characterData.Charaname)
		ui.log(current_character.characterData.Charaname + " is stunned")
		if current_character.exclamation != null:
			current_character.exclamation.free()
			ui.log(current_character.characterData.Charaname + " is surprised")
		if current_character.characterData.is_player_controlled:
			for button: Button in ui.skill_buttons:
				button.disabled = true
		current_character.characterData.stun = false
		await end_currentChara_Turn()
		return

	# ── Horniness max ──
	if current_character.characterData.current_horniness >= 100:
		print("🚫 SKIP (horny): ", current_character.characterData.Charaname)
		current_character.characterData.current_horniness = 100
		ui.log(current_character.characterData.Charaname + " is overwhelmed by lust")
		# Disable les boutons même pour un héros (cohérence visuelle)
		if current_character.characterData.is_player_controlled:
			for button: Button in ui.skill_buttons:
				button.disabled = true
		# Lust montée au max hors d'un coup (objet, effet…) : l'écran
		# d'extase n'a pas encore été vu, on le montre avant.
		await current_character.check_ecstasy()
		await get_tree().create_timer(0.6).timeout
		# Un de ses kinks prend le dessus (cf. characters/LustBreak.gd).
		await LustBreak.play(current_character, self)
		await end_currentChara_Turn()
		return

	# ── Grab (boss capture) ──
	if current_character.characterData.grab == true:
		print("🚫 SKIP (grabbed): ", current_character.characterData.Charaname)
		ui.log(current_character.characterData.Charaname + " is grabbed")
		if current_character.characterData.is_player_controlled:
			for button: Button in ui.skill_buttons:
				button.disabled = true
		await end_currentChara_Turn()
		return

	# ══════════════════════════════════════════════════════════════════
	#  Le perso peut jouer : décision joueur vs IA
	# ══════════════════════════════════════════════════════════════════

	if current_character.characterData.is_player_controlled:
		ui.MenuPerso.select_character(current_character.characterData)
		await get_tree().process_frame
		current_character.sprite.modulate = current_character.CharaColor
		# Didacticiel du combat (salle du tutoriel) : au premier tour d'un
		# héros, quand ses compétences sont à l'écran.
		var tuto := get_tree().get_first_node_in_group("tuto_combat")
		if tuto != null and not tuto.played and not gm.current_room_Ressource.ennemikilled:
			tuto.showTuto()
	else:
		await get_tree().create_timer(1.5).timeout
		current_character.play_ai_turn(heroes, enemies)
		# Tutoriel de la lust : il suit la première action de cet ennemi.
		if lust_hidden and current_character.characterData.Charaname \
				== gm.current_room_Ressource.lust_tutorial_after:
			_lust_trigger_pending = true
		await end_currentChara_Turn()


# ─────────────────────────────────────────────────────────────────────
#  Effets de début de round (allié passif non ciblable)
#  Applique chaque SkillEffect de round_effects sur tous les héros vivants.
#  Pour ajouter un effet : créer une ressource SkillEffect dans l'inspecteur
#  et l'ajouter au tableau round_effects du CombatManager.
# ─────────────────────────────────────────────────────────────────────
func _trigger_round_effects() -> void:
	if round_effects.is_empty():
		return


	var caster: Character = null
	for hero in heroes:
		if is_instance_valid(hero) and not hero.is_dead():
			caster = hero
			break

	if caster == null:
		return

	for hero in heroes:
		if not is_instance_valid(hero) or hero.is_dead():
			continue
		if hero._current_slot == null:
			continue
		for effect: SkillEffect in round_effects:
			effect.apply(caster, hero._current_slot)
		hero.update_ui()


func end_currentChara_Turn():
	if current_character.characterData.current_stamina >= 0:
		print("🚫 SKIP TURN: ", current_character.characterData.Charaname,
		" stamina=", current_character.characterData.current_stamina,
		" stun=", current_character.characterData.stun,
		" grab=", current_character.characterData.grab,
		" horny=", current_character.characterData.current_horniness)
	await get_tree().create_timer(1.5).timeout
	current_character.end_turn()
	while is_animation_playing():
		await get_tree().process_frame

	turn_queue.append(current_character)
	await flush_endTurn_affinity_reactions()
	next_turn()

var active_animations := 0

func create_selector_sprite():
	var sprite := Sprite2D.new()
	sprite.texture = SELECTOR_TEX
	add_child(sprite)
	selectorChara=sprite
	selectorChara.scale= Vector2(0.9,1.1)
	selectorChara.offset.y =-4.0
	selectorChara.z_index = 3


func _on_skill_animation_started():
	active_animations += 1
	#print("-_-_-_-_  "+ str(active_animations) )
func _on_skill_animation_finished():
	active_animations -= 1

func is_animation_playing() -> bool:
	return active_animations > 0

## Vrai si `c` est un héros qui va réellement jouer (mêmes conditions que les
## tours sautés de next_turn).
func _player_can_act(c: Character) -> bool:
	var cd := c.characterData
	return cd.is_player_controlled and cd.current_stamina > 0 and not cd.stun \
			and cd.current_horniness < 100 and not cd.grab


func _is_incapacitated(c: Character) -> bool:
	if not is_instance_valid(c) or c.characterData == null:
		return true
	if c.is_dead():
		return true
	if c.characterData.current_stamina <= 0:
		return true
	if c.characterData.current_horniness >= c.characterData.max_horniness:
		return true
	if c.characterData.grab:
		return true
	return false


func _check_victory():
	# ── 1. Nettoyage des ennemis MORTS (libère grabs, slots, queue_free) ──
	for enemy: Character in enemies.duplicate():
		if enemy.dead:
			turn_queue.erase(enemy)
			if enemy.CharaGrab != null:
				enemy.CharaGrab._current_slot.remove_character()
				enemy.CharaGrab.characterData.grab = false
				enemy.CharaGrab.visible = true
				for pos: PositionSlot in hero_positions:
					if not pos.is_occupied():
						pos.assign_character(enemy.CharaGrab, 0.3)
			if enemy._current_slot:
				enemy._current_slot.remove_character()
			# Seulement SES icônes : la barre appartient au slot, un autre
			# personnage peut y avoir les siennes.
			enemy.clear_buff_icons()
			# Un non-démon vaincu se ramène ligoté. On le compte ICI, juste
			# avant de le retirer : à la victoire il ne serait plus dans la
			# liste. Les démons, eux, donnent un cristal.
			if enemy.characterData and not enemy.characterData.IsDemon:
				nb_prisoners += 1
				print("⛓️ prisonnier : ", enemy.characterData.Charaname)
			enemies.erase(enemy)
			enemy.queue_free()
	await _check_frontline_advance() 
	# ── 2. Victoire : aucun ennemi en état de combattre ──
	var any_active_enemy := false
	for enemy: Character in enemies:
		if not _is_incapacitated(enemy):
			any_active_enemy = true
			break

	if not any_active_enemy:
		# Bonus cristaux : chaque démon encore présent (vivant mais incapacité)
		# en donne 1. Les démons morts par magie ont déjà été comptés dans
		# Character.take_damage().
		# Les survivants incapacités se répartissent selon leur nature :
		# démon → cristal, le reste → prisonnier.
		for enemy: Character in enemies:
			if not is_instance_valid(enemy) or enemy.characterData == null or enemy.is_dead():
				continue
			if enemy.characterData.IsDemon:
				nb_crystaleloot += 1
				print("💎 +1 cristal (démon incapacité : ", enemy.characterData.Charaname, ")")
			else:
				nb_prisoners += 1
				print("⛓️ prisonnier (incapacité) : ", enemy.characterData.Charaname)
		_show_victory()


func _check_defeat():
	# ── 1. Nettoyage des héros morts ──
	for ally: Character in heroes.duplicate():
		if ally.dead:
			turn_queue.erase(ally)
			if ally._current_slot:
				ally._current_slot.remove_character()
			ScreenLooseChara.visible = true
			pause = true
			ally.clear_buff_icons()
			heroes.erase(ally)
			ally.queue_free()
	await _check_frontline_advance() 
	# ── 2. Défaite : aucun héros en état de combattre ──
	var any_active_hero := false
	for ally: Character in heroes:
		if not _is_incapacitated(ally):
			any_active_hero = true
			break

	if not any_active_hero:
		combatEnd = true
		_show_defeat()


## Fin de combat : chaque bonus « N prochains combats » perd un combat.
func _consume_fight_buffs() -> void:
	for hero in heroes:
		if not is_instance_valid(hero) or hero.characterData == null:
			continue
		var list: Array[Buff] = hero.characterData.fight_buffs
		for i in range(list.size() - 1, -1, -1):
			list[i].fights_left -= 1
			if list[i].fights_left <= 0:
				list.remove_at(i)


func _show_defeat():
	_consume_fight_buffs()
	ResultScreen_label.text = "Defeat !"
	ResultScreen_label.visible=true
	ResultScreen_label.modulate = Color(1, 1, 1, 1)
	# Laisse le temps de lire « Defeat ! », puis retour au menu principal.
	await get_tree().create_timer(2.5).timeout
	var game_manager := get_tree().root.get_node_or_null("GameManager") as GameManager
	if game_manager:
		game_manager.return_to_start_menu()



## Stamina rendue à chaque héros à la victoire (seul soin entre les combats).
const VICTORY_STAMINA := 5

func _recover_after_victory() -> void:
	var game_manager := get_tree().root.get_node_or_null("GameManager") as GameManager
	if game_manager == null:
		return
	for cd: CharacterData in game_manager.characters:
		cd.current_stamina = mini(cd.max_stamina, cd.current_stamina + VICTORY_STAMINA)
	for h: Character in heroes:
		if is_instance_valid(h):
			h.animate_heal(VICTORY_STAMINA, h)
			h.update_ui()


func _show_victory():
	if _victory_shown:
		return
	_victory_shown = true
	combatEnd = true
	_consume_fight_buffs()
	_recover_after_victory()
	# Copie : le butin tiré au sort ne doit pas s'ajouter à la ressource de
	# la rencontre (il s'y accumulait d'un combat à l'autre).
	var loots := encounter.loots.duplicate()

	var victory_ui_scene = preload("res://UI/victory.tscn")
	var victory_ui = victory_ui_scene.instantiate()
	# Cristaux des démons vaincus : versés au compteur de cristaux (comme
	# l'était l'or), plus d'objet occupant une case du sac. La « bourse »
	# défile sur l'écran de victoire puis add_to_inventory la verse au compteur.
	if nb_crystaleloot > 0:
		loots.append(MoneyPouch.make(nb_crystaleloot, cristal_texture))
	gm = get_tree().root.get_node("GameManager") as GameManager

	# ── Butin aléatoire (potions) ────────────────────────────────────
	# Le butin fixe de la rencontre reste garanti ; la table globale du
	# GameManager y ajoute ce qu'elle tire. `loot_bonus_rolls` permet à une
	# rencontre (un boss) d'en tirer davantage.
	for extra in gm.roll_loot(loot_bonus_rolls, loot_drop_chance):
		loots.append(extra)

	# Plus de cristaux tirés au sort dans le butin : seuls les démons
	# vaincus en donnent (nb_crystaleloot, plus haut).

	# ── Prisonniers ──────────────────────────────────────────────────
	# Ramassés automatiquement, sans passer par l'écran de butin.
	gm.add_prisoners(nb_prisoners)
	nb_prisoners = 0

	# ── Carte d'affinité ─────────────────────────────────────────────
	var card: AffinityCard = gm.roll_card(encounter)
	if card != null:
		victory_ui.pending_card = card

	victory_ui.showLoot(loots, gm)

	gm.current_room_Ressource.ennemikilled=true
	canvas.add_child(victory_ui)



func use_skill(index: int):
	if is_animation_playing():
		return
	var skill = current_character.get_skill(index)
	pending_skill = skill
	combat_state = CombatState.SELECTING_FIRST_TARGET
	if skill.can_use():
		pending_skill = skill
		start_target_selection(skill)
		# --- Outline : grossit l'outline_width du shader du bouton ---
		if index >= 0 and index < ui.skill_buttons.size():
			_set_skill_button_outline(ui.skill_buttons[index])

func get_current_character() -> Character:
	return current_character

func start_target_selection(skill: Skill):
	match combat_state:
		CombatState.SELECTING_FIRST_TARGET :
			print("selecting first target")
			skill.select_targets(self)
		CombatState.SELECTING_SECOND_TARGET :
			print("selecting second target")
			skill.select_second_target(self)
	SkillPreview.outline_selected(self)

func _on_target_selected(targets: Array[PositionSlot]):
	if _turn_passed or pending_skill == null:
		return   # cible déjà validée, ou tour déjà passé
	stop_target_selection()

	match combat_state:

		# ── Premier groupe de cibles ──────────────────────────────────
		CombatState.SELECTING_FIRST_TARGET:
			if pending_skill.two_target_Type:
				pending_skill.target1 = targets
				combat_state = CombatState.SELECTING_SECOND_TARGET
				start_target_selection(pending_skill)
				return

			_turn_passed = true   # compétence lancée : on ne peut plus passer
			# ── 1. Animation d'abord ──────────────────────────────────
			if pending_skill.name != "move":
				var target_chars := _slots_to_characters(targets)
				if not target_chars.is_empty():
					await current_character.animate_attack(target_chars, pending_skill)

			# ── 2. Effets après ───────────────────────────────────────
			for slot in targets:
				# Move peut viser une position alliée vide (cf. PositionSlot).
				if slot.occupant != null or PositionSlot.skill_moves(pending_skill):
					await pending_skill.use(slot)
					if slot.occupant != null:
						slot.occupant.update_ui()
					ui.update_ui_for_current_character(current_character)

			await flush_startSkills_affinity_reaction()
			ui.log(pending_skill.name)
			pending_skill.end_turn(self)
			pending_skill = null
			_clear_skill_button_outline()  # --- restore outline_width

		# ── Deuxième groupe de cibles ─────────────────────────────────
		CombatState.SELECTING_SECOND_TARGET:

			_turn_passed = true
			# ── 1. Animation d'abord ──────────────────────────────────
			if pending_skill.name != "move":
				var target_chars := _slots_to_characters(pending_skill.target1)
				if not target_chars.is_empty():
					await current_character.animate_attack(target_chars, pending_skill)

			# ── 2. Effets après ───────────────────────────────────────
			for slot in pending_skill.target1:
				if slot.occupant != null or PositionSlot.skill_moves(pending_skill):
					await pending_skill.use(slot)
					if slot.occupant != null:
						slot.occupant.update_ui()

			for slot in targets:
				if slot.occupant != null:
					await pending_skill.use(slot, true)
					slot.occupant.update_ui()

			await flush_startSkills_affinity_reaction()
			ui.log(pending_skill.name)
			pending_skill.end_turn(self)
			pending_skill = null
			_clear_skill_button_outline()  # --- restore outline_width

func stop_target_selection():
	SkillPreview.clear(self)
	SkillPreview.clear_outline(self)
	for enemy in enemies:
		enemy.set_targetable(false)
		enemy.resetVisuel()
		if enemy.target_selected.is_connected(_on_target_selected):
			enemy.target_selected.disconnect(_on_target_selected)

	for ally in heroes:
		ally.set_targetable(false)
		if ally != current_character:
			ally.resetVisuel()
		if ally.target_selected.is_connected(_on_target_selected):
			ally.target_selected.disconnect(_on_target_selected)

## Slot de combat correspondant à la position choisie en exploration.
## Une valeur hors bornes ou déjà prise retombe sur le premier slot libre :
## deux héros sur le même slot casseraient _current_slot et la file de tour.
func _resolve_hero_slot(chara: Character, taken: Array[int]) -> int:
	var wanted: int = clamp(chara.characterData.Chara_position, 0, hero_positions.size() - 1)
	if not taken.has(wanted):
		return wanted
	for i in hero_positions.size():
		if not taken.has(i):
			push_warning("Slot %d déjà occupé — %s placé en %d." % [wanted, chara.characterData.Charaname, i])
			return i
	return wanted


func get_positions(is_playercontroled: bool) -> Array[PositionSlot]:
	return hero_positions if is_playercontroled else enemy_positions

func move_character_to(character: Character, slot: PositionSlot, movetime: int):
	if slot == null:
		return
	var currentslot = character._current_slot

	# Arrivée (personnage tout juste créé) : posé tout de suite à sa place et à
	# sa taille. assign_character attend 0.2 s avant de le placer, et tous les
	# personnages apparaissaient entre-temps empilés en haut à gauche.
	if currentslot == null:
		character.global_position = slot.global_position
		character.scale = slot.position_data.chara_scale()

	slot.Set_CharaUI()
	slot.CharaUI.visible=true

	slot.assign_character(character,movetime)

	character._current_slot = slot
	character.update_ui()
func move_character_to_async(character: Character, slot: PositionSlot, movetime: float) -> void:
	if slot == null or not is_instance_valid(character):
		return

	slot.Set_CharaUI()
	if slot.CharaUI != null:
		slot.CharaUI.visible = true

	await slot.assign_character(character, movetime)

	if not is_instance_valid(character):
		return
	character._current_slot = slot
	character.update_ui()


func swap_characters(slot_a: PositionSlot, slot_b: PositionSlot,movetime: float):
	var char_a = slot_a.occupant
	var char_b = slot_b.occupant

	if char_a != null:
		slot_b.assign_character(char_a,movetime)
	if char_b != null:
		slot_a.assign_character(char_b,movetime)

	if char_a:
		char_a.update_ui()
	if char_b:
		char_b.update_ui()
func get_hero_by_name(chara_name: String) -> Character:
	for hero in heroes:
		if hero.characterData.Charaname == chara_name:
			return hero
	return null
func queue_endTurn_affinity_reaction(reaction: Callable) -> void:
	endTurn_affinity_reaction_queue.append(reaction)

func queue_startSkills_affinity_reaction (reaction: Callable) -> void:
	startSkills_affinity_reaction_queue.append(reaction)

func flush_startSkills_affinity_reaction()->void:
	for reaction in startSkills_affinity_reaction_queue:
		await reaction.call()

	startSkills_affinity_reaction_queue.clear()

func flush_endTurn_affinity_reactions() -> void:
	for reaction in endTurn_affinity_reaction_queue:
		await reaction.call()
	endTurn_affinity_reaction_queue.clear()

## Vrai dès qu'un tour est passé, jusqu'au début du tour suivant (next_turn) :
## des clics rapides sur le bouton ne doivent passer qu'un seul tour.
var _turn_passed := false

## Repos gagné quand le joueur passe volontairement son tour (pas sur les
## tours sautés : étourdi, attrapé, incapacité). Affiché sur le bouton.
const PASS_STAMINA := 5
const PASS_LUST := 8

func _rest_on_pass(c: Character) -> void:
	var cd := c.characterData
	var stamina := mini(PASS_STAMINA, cd.max_stamina - cd.current_stamina)
	var lust := mini(PASS_LUST, cd.current_horniness)
	if stamina > 0:
		cd.current_stamina += stamina
		c.animate_heal(stamina, c)
	if lust > 0:
		cd.current_horniness -= lust
		# Décalé pour que les deux chiffres ne se recouvrent pas.
		get_tree().create_timer(0.5 if stamina > 0 else 0.0).timeout.connect(func():
			if is_instance_valid(c):
				c.animate_heal(lust, c, Color.HOT_PINK))
	c.update_ui()
	ui.update_ui_for_current_character(c)
	passButton.disabled = true


func PassButtonDown():
	if _turn_passed:
		return
	if current_character and current_character.characterData.is_player_controlled:
		_turn_passed = true
		passButton.disabled = true
		_clear_skill_button_outline()  # --- restore outline_width
		stop_target_selection()   # plus de cible cliquable après coup
		_rest_on_pass(current_character)
		ui.disableActionButton()

		current_character.animate_start_Turn()
		await end_currentChara_Turn()
		ui.disableActionButton()

## Retourne les Character occupant les slots (filtre les slots vides)
func _slots_to_characters(slots: Array[PositionSlot]) -> Array[Character]:
	var result: Array[Character] = []
	for slot in slots:
		if slot.occupant != null:
			result.append(slot.occupant)
	return result


## Joue le son de la skill si présent (appelé par Character.animate_attack)
func _play_skill_sound(skill: Skill) -> void:
	if not AudioManager.SFX_ENABLED:
		return
	if skill != null and skill.attack_sound != null:
		audio.stream = skill.attack_sound
		audio.pitch_scale = randf_range(0.9, 1.0)
		audio.play()


# ─────────────────────────────────────────────────────────────────────
#  OUTLINE DU BOUTON DE SKILL SÉLECTIONNÉ
#  On NE crée PAS de nouveau matériel : on modifie le paramètre
#  outline_width du ShaderMaterial déjà assigné aux boutons dans l'éditeur.
# ─────────────────────────────────────────────────────────────────────

## Duplique le ShaderMaterial de chaque bouton pour qu'il soit unique.
## Sinon, modifier outline_width sur un bouton affecterait tous les
## boutons qui partagent la même ressource .tres.
func _ensure_unique_skill_button_materials() -> void:
	if ui == null or ui.skill_buttons == null:
		return
	for button: Button in ui.skill_buttons:
		if button == null:
			continue
		if button.material is ShaderMaterial:
			# duplicate(true) → copie profonde, indépendante du .tres
			button.material = button.material.duplicate(true)


## Active l'outline du bouton donné en augmentant outline_width.
func _set_skill_button_outline(button: Button) -> void:
	_clear_skill_button_outline()
	if button == null:
		return
	var mat := button.material as ShaderMaterial
	if mat == null:
		push_warning("Skill button n'a pas de ShaderMaterial — outline ignoré.")
		return
	mat.set_shader_parameter("enabled",true)
	mat.set_shader_parameter("outline_width", OUTLINE_WIDTH_SELECTED)
	#print ("add the outline to the skill button ")
	_outlined_skill_button = button


## Remet l'outline du dernier bouton outliné à sa largeur normale.
func _clear_skill_button_outline() -> void:
	if _outlined_skill_button != null and is_instance_valid(_outlined_skill_button):
		#print ("clear outline skill button ")
		var mat := _outlined_skill_button.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("outline_width", OUTLINE_WIDTH_NORMAL)
	_outlined_skill_button = null
func _check_frontline_advance() -> void:
	_advance_group_if_front_empty(hero_positions, heroes)
	_advance_group_if_front_empty(enemy_positions, enemies)

## Boss qui garde sa place quoi qu'il arrive. Mommy est posée sur deux slots
## arrière (cf. le spawn des ennemis) : l'avancer la décalait à l'écran et
## la mettait en front, où Mommy Grab (réservé au back) devient inutilisable.
## La tentacule aussi : la ramener au premier rang cassait sa libération
## (elle tient le héros capturé depuis son propre slot).
func _is_anchored(character: Character) -> bool:
	return is_instance_valid(character) and character.characterData != null \
			and character.characterData.Charaname in ["Mommy", "Tentacle"]


## Pour le ciblage « premier rang » : un ennemi ancré (Mommy, tentacule)
## compte comme au premier rang quand plus aucun autre ennemi ne l'occupe.
## Il ne bouge pas pour autant — les slots avant restent libres pour les
## Spitters que Mommy invoque.
func reaches_as_front(enemy: Character) -> bool:
	if not is_instance_valid(enemy) or enemy._current_slot == null:
		return false
	if enemy._current_slot.position_data.isFront:
		return true
	if not _is_anchored(enemy):
		return false
	for e in enemies:
		if is_instance_valid(e) and not e.is_dead() and not _is_anchored(e) \
				and e._current_slot != null and e._current_slot.position_data.isFront:
			return false
	return true


func _advance_group_if_front_empty(positions: Array[PositionSlot], group: Array[Character]) -> void:
	# Vérifie si au moins une position front existe et est vide
	var front_slots: Array[PositionSlot] = []
	var back_slots_occupied: Array[PositionSlot] = []

	var seen: Array[Character] = []
	for slot in positions:
		if slot.position_data.isFront:
			front_slots.append(slot)
		elif slot.occupant != null:
			# Un boss ancré ne quitte jamais sa place, et un personnage qui
			# occupe deux slots (Mommy) ne doit être compté qu'une fois.
			if _is_anchored(slot.occupant) or slot.occupant in seen:
				continue
			seen.append(slot.occupant)
			back_slots_occupied.append(slot)

	# Y a-t-il encore quelqu'un en front ?
	var front_is_empty := true
	for slot in front_slots:
		if slot.occupant != null:
			front_is_empty = false
			break

	# Si le front est vide ET qu'il reste des gens en back → on avance
	if front_is_empty and not back_slots_occupied.is_empty():
		# Trouve les slots front libres et les slots back occupés
		var free_front_slots: Array[PositionSlot] = []
		for slot in front_slots:
			if slot.occupant == null:
				free_front_slots.append(slot)

		for i in min(free_front_slots.size(), back_slots_occupied.size()):
			var character := back_slots_occupied[i].occupant
			await move_character_to_async(character, free_front_slots[i], 0.4)
			ui.log(character.characterData.Charaname + " moves to the front !")
