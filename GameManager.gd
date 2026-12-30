extends Node
class_name GameManager

@export var donjon: DonjonResource
var room_container: Node
var current_room_Ressource: RoomResource
@export var TheRoom_we_are_in : RoomResource
@export var LastRoom_we_were_in :RoomResource
@export var last_room_Ressource: RoomResource
@export var current_room_node: Node
@export_file("*.tscn") var campement_scene_path: String = "res://lvl/campement.tscn"
var campement_node: Node = null
@onready var end =$endGame
@export var inventory: Array[Equipment] = []
## Table de butin aléatoire commune à tout le donjon : les récompenses de fin
## de combat et les coffres y piochent. Laisser vide utilise la table par
## défaut ci-dessous ; l'assigner dans l'inspecteur la remplace.
@export var loot_table: LootTable
const DEFAULT_LOOT_TABLE_PATH := "res://Items/loot/PotionLootTable.tres"

# ── Ressources de l'équipe ───────────────────────────────────────────
# Deux compteurs, distincts du sac : ils n'occupent aucune case et sont
# affichés par le panneau d'inventaire (exploration, porte, combat).
# ATTENTION : l'argent n'a rien à voir avec les cristaux de combat, qui
# restent, eux, un objet rangé dans le sac.
@export var money: int = 0
## Ennemis non-démons vaincus, ramenés automatiquement en fin de combat.
@export var prisoners: int = 0
signal resources_changed(money: int, prisoners: int)

@export var characters: Array[CharacterData] = []
@onready var sceneTransition = $SceneTransition
@export var start_menu_scene: PackedScene = preload("res://UI/menuBase.tscn")
## Écran de tirage des attirances, joué une fois au début de chaque partie.
## Laisser vide utilise la scène par défaut ci-dessous. On la charge à la
## demande plutôt qu'en preload : un preload qui échoue (assets pas encore
## importés au premier lancement) casserait tout le GameManager.
@export var taste_roll_scene: PackedScene
const DEFAULT_TASTE_ROLL_SCENE := "res://UI/taste_roll_menu.tscn"
@export var teamCorrupted = false
var start_menu: StartMenu = null
var game_started: bool = false
## Didacticiels et dialogues « une seule fois par partie » déjà vus
## (clé -> true). Remis à zéro à chaque nouvelle partie, sauvegardé.
var tutorials: Dictionary = {}

# ── Sauvegarde ────────────────────────────────────────────────────────
## Nature de la scène actuellement chargée, cf. les constantes SCENE_* de
## SaveManager. C'est elle qui dit au chargement quoi ré-instancier : la
## phase de GameState ne suffit pas (une porte est marquée EXPLORATION).
var current_scene_kind: String = ""
## Dernière position du pointeur d'équipe sur la mini-carte. La carte est
## ré-instanciée à chaque scène : sans cette mémoire, le pointeur repartirait
## de sa position d'origine au lieu de glisser depuis la salle précédente.
## Vector2.INF = pas encore posé, il apparaît alors sans animation.
var map_pointer_position: Vector2 = Vector2.INF
## Sauvegarde automatique dans le slot 0 à chaque changement de scène.
@export var autosave_enabled: bool = true
@onready var save_menu: SaveMenu = $SaveMenu

func _ready():
	var screen_index := 0
	
	if screen_index < DisplayServer.get_screen_count():
		DisplayServer.window_set_current_screen(screen_index)
	
	if not room_container:
		room_container = Node2D.new()
		add_child(room_container)
	
	
	# Les Resources (.tres) gardent en mémoire les mutations de la session
	# précédente. On les remet à plat AVANT de photographier l'état d'origine,
	# qui sert ensuite de base propre aux nouvelles parties et aux chargements.
	if donjon != null:
		for room: RoomResource in donjon.rooms:
			room.reset_runtime_state()
	initialize_affinities(characters)
	# Main de départ : prise dans l'état d'origine, donc rendue à chaque
	# nouvelle partie.
	affinity_cards.assign(starting_cards.filter(func(c): return c != null))
	ensure_innate_cards()
	SaveManager.capture_pristine(self)

	if save_menu:
		save_menu.hide_menu()
	await sceneTransition.fade_in()

## La lust n'est pas encore présentée au joueur : avant le combat du
## tutoriel (salle avec combat_lust_tutorial non nettoyée) et tant que son
## dialogue n'est pas passé. Les jauges de lust restent masquées partout.
func lust_ui_hidden() -> bool:
	if tutorials.get("lust", false) or donjon == null:
		return false
	for r: RoomResource in donjon.rooms:
		if r != null and r.combat_lust_tutorial != null and not r.ennemikilled:
			return true
	return false


## Vrai la PREMIÈRE fois qu'on le demande pour `key` dans la partie, puis
## faux : sert à ne montrer chaque tutoriel / dialogue scénarisé qu'une fois.
func tutorial_once(key: String) -> bool:
	if tutorials.get(key, false):
		return false
	tutorials[key] = true
	return true


## Défilement + voix du narrateur, joués après « Start » (et non plus avant
## le menu). Ne se joue qu'une fois par lancement : le nœud se libère à la fin.
func _play_intro_cinematic() -> void:
	var cine := sceneTransition.get_node_or_null("Cinematic")
	if cine == null or not cine.has_signal("finished"):
		return
	cine.visible = true
	cine._Start()
	await sceneTransition.fade_in()
	await cine.finished
	await sceneTransition.fade_out()


func spawn_start_menu():
	if start_menu_scene == null:
		push_error("❌ Start menu scene not set")
		return

	start_menu = start_menu_scene.instantiate()
	add_child(start_menu)

	start_menu.game_manager = self
	
	
## Menu principal ouvert en cours de partie, par-dessus la salle (cf.
## StartMenu.in_game) : la partie est mise en pause et reprend telle quelle.
func open_pause_menu() -> void:
	if start_menu and is_instance_valid(start_menu):
		return
	spawn_start_menu()


## Défaite : ferme la partie en cours et revient au menu principal. « Start »
## relancera une partie neuve (start_game remet tout à l'état d'origine).
func return_to_start_menu() -> void:
	await sceneTransition.fade_out()
	if current_room_node and is_instance_valid(current_room_node):
		current_room_node.queue_free()
		current_room_node = null
	if campement_node and is_instance_valid(campement_node):
		campement_node.queue_free()
		campement_node = null
	if end:
		end.visible = false
	game_started = false
	current_scene_kind = ""
	GameState.current_phase = GameStat.GamePhase.EXPLORATION
	await get_tree().process_frame
	spawn_start_menu()
	await sceneTransition.fade_in()


func start_game():
	if game_started:
		return
 
	game_started = true
 
	# Repart de l'état d'origine des Resources (salles ET personnages) : sans
	# ça, une nouvelle partie hérite des jauges et des affinités de la précédente.
	SaveManager.restore_pristine(self)
	SaveManager.delete_slot(SaveManager.AUTO_SLOT)
	tutorials = {}
	identified_items.clear()
	# L'équipement de départ est connu : seuls les objets ramassés en
	# chemin restent à examiner (Assessment).
	for it in inventory:
		if it != null and not identified_items.has(it.item_key()):
			identified_items.append(it.item_key())
	for cd in characters:
		if cd != null:
			for it in cd.equipped_items:
				if it != null and not identified_items.has(it.item_key()):
					identified_items.append(it.item_key())
	map_pointer_position = Vector2.INF
 
	await sceneTransition.fade_out()
	if start_menu and is_instance_valid(start_menu):
		start_menu.queue_free()
		start_menu = null

	# Introduction du donjon par le narrateur, juste après « Start ».
	await _play_intro_cinematic()

	# Tirage des attirances, entre le menu principal et la première salle.
	# Bloquant : le donjon ne se charge qu'une fois le joueur d'accord.
	await run_taste_roll()

	if donjon and donjon.start_room_id != "":
		var start_room = get_room_by_id(donjon.start_room_id)

		if start_room:
			current_room_Ressource = start_room
			call_deferred("_enter_scene_in_current_room", start_room.exploration_scene)
		else:
			push_error("❌ Start room introuvable pour ID : " + donjon.start_room_id)
 
			
		
## Écran de tirage des attirances (res://UI/taste_roll_menu.tscn), joué une
## fois par partie entre le menu principal et la première salle. On attend
## `finished` : le joueur peut relancer le tirage autant qu'il veut avant de
## valider. Un fichier manquant ne bloque pas le démarrage.
func run_taste_roll() -> void:
	if taste_roll_scene == null and ResourceLoader.exists(DEFAULT_TASTE_ROLL_SCENE):
		var res = load(DEFAULT_TASTE_ROLL_SCENE)
		if res is PackedScene:
			taste_roll_scene = res
	if taste_roll_scene == null:
		push_warning("GameManager : écran de tirage introuvable, étape ignorée.")
		return

	var menu := taste_roll_scene.instantiate()
	# Assigné AVANT l'entrée dans l'arbre : _ready() construit les cases avec.
	menu.characters = characters
	add_child(menu)

	# L'écran arrive sur un fondu au noir : on rouvre pour le montrer.
	await sceneTransition.fade_in()
	await menu.finished
	await sceneTransition.fade_out()

	if is_instance_valid(menu):
		menu.queue_free()
	await get_tree().process_frame


## `skip_fade` : la scène porte enchaîne elle-même un glissement de décor
## avant d'appeler enter_room ; un fondu par-dessus casserait le raccord.
func enter_room(room: RoomResource, changedoor: bool = false, skip_fade: bool = false):
	if not changedoor:
		last_room_Ressource = current_room_Ressource
	current_room_Ressource = room
 
	# Salle sans porte (Hall1, premier contact) : on y entre directement, en
	# combat si l'ennemi est encore là, sinon en exploration.
	if room.skip_door:
		if room.combat_scene and room.encounter and not room.ennemikilled:
			GameState.current_phase = GameStat.GamePhase.COMBAT
			_enter_scene_in_current_room(room.combat_scene)
		elif room.after_combat_room_id != "":
			# Salle de combat déjà nettoyée et sans exploration : on passe à
			# la suite. changedoor = true garde la salle précédente comme
			# « retour » de la porte.
			var next_room := get_room_by_id(room.after_combat_room_id)
			if next_room:
				current_room_Ressource = last_room_Ressource
				enter_room(next_room, true)
		else:
			GameState.current_phase = GameStat.GamePhase.EXPLORATION
			_enter_scene_in_current_room(room.exploration_scene)
		return

	# Une porte n'est pas du combat — on remet la phase à EXPLORATION.
	GameState.current_phase = GameStat.GamePhase.EXPLORATION
	current_scene_kind = SaveManager.SCENE_DOOR

	print("🏰 Current room is ", current_room_Ressource.room_id)
	if not skip_fade:
		await sceneTransition.fade_out()
	if current_room_node:
		current_room_node.queue_free()
		current_room_node = null
 
	var scene_to_load: PackedScene = null
	if room.door_scene:
		scene_to_load = room.door_scene
		print("🔓 Load door scene : " + scene_to_load.resource_name)
 
	if scene_to_load:
		var new_scene = scene_to_load.instantiate()
		room_container.add_child(new_scene)
		current_room_node = new_scene
	if not skip_fade:
		await sceneTransition.fade_in()
 
	if room.door_scene_History != null and not room.door_history_played:
		print("📖 Door history pour ", room.room_id)
		show_history_scene(room.door_scene_History)
		room.door_history_played = true

	autosave()
 


func go_back() -> void:
	print("↩️ go_back vers ", last_room_Ressource.room_id if last_room_Ressource else "?", " — appelé par : ", get_stack())
	if last_room_Ressource == null:
		push_warning("go_back : aucune salle précédente enregistrée.")
		return
	if last_room_Ressource.exploration_scene == null:
		push_error("go_back : %s n'a pas d'exploration_scene." % last_room_Ressource.room_id)
		return
 
	await sceneTransition.fade_out()
 
	current_room_Ressource = last_room_Ressource
	TheRoom_we_are_in      = last_room_Ressource
 
	# On revient à de l'exploration → reset de phase.
	GameState.current_phase = GameStat.GamePhase.EXPLORATION
	current_scene_kind = SaveManager.SCENE_EXPLORATION

	if current_room_node and is_instance_valid(current_room_node):
		current_room_node.queue_free()
		current_room_node = null
 
	var new_scene = current_room_Ressource.exploration_scene.instantiate()
	room_container.add_child(new_scene)
	current_room_node = new_scene
 
	print("↩️ Retour à l'exploration de ", current_room_Ressource.room_id)
	await sceneTransition.fade_in()
	autosave()
	
	
# 🔍 Retourne une RoomResource depuis son ID
func get_room_by_id(room_id: String) -> RoomResource:
	for r in donjon.rooms:
		if r.room_id == room_id:
			return r
	return null


# ════════════════════════════════════════════════════════════════════
#  COFFRES PIÉGÉS
# ════════════════════════════════════════════════════════════════════

## Vrai si le coffre de `room` cache encore un slime. Le tirage de tout le
## donjon se fait au premier appel de la partie (état -1 partout).
func chest_is_trapped(room: RoomResource) -> bool:
	if room == null:
		return false
	if room.chest_trap_state < 0:
		roll_chest_traps()
	# Un coffre ALWAYS l'est quoi qu'en dise un tirage antérieur (sauvegarde
	# faite avant que le coffre ne passe en ALWAYS), tant qu'il n'a pas servi.
	var data := room.interactable as InteractableObjectResource
	if room.chest_trap_state == 0 and data != null and not room.interactable_used 			and data.trap_mode == InteractableObjectResource.TrapMode.ALWAYS:
		room.chest_trap_state = 1
	print("Coffre de %s piégé : %s" % [room.room_id, room.chest_trap_state == 1])
	return room.chest_trap_state == 1


## Tire les coffres piégés du donjon : chaque coffre RANDOM l'est avec
## chest_trap_chance, les ALWAYS toujours, puis on corrige pour rester entre
## min_trapped_chests et max_trapped_chests. Les coffres déjà ouverts ou
## déjà déclenchés ne sont pas retirés.
func roll_chest_traps() -> void:
	if donjon == null:
		return
	var forced: Array[RoomResource] = []
	var candidates: Array[RoomResource] = []
	for r: RoomResource in donjon.rooms:
		if r == null:
			continue
		if r.chest_trap_state >= 0:
			if r.chest_trap_state > 0:
				forced.append(r)   # déjà piégé / déclenché : compte dans les bornes
			continue
		var data := r.interactable as InteractableObjectResource
		if data == null or r.interactable_used:
			r.chest_trap_state = 0
			continue
		match data.trap_mode:
			InteractableObjectResource.TrapMode.ALWAYS:
				forced.append(r)
				r.chest_trap_state = 1
			InteractableObjectResource.TrapMode.RANDOM:
				candidates.append(r)
			_:
				r.chest_trap_state = 0

	candidates.shuffle()
	var trapped: Array[RoomResource] = []
	var safe: Array[RoomResource] = []
	for r in candidates:
		if randf() < donjon.chest_trap_chance:
			trapped.append(r)
		else:
			safe.append(r)
	var lo := maxi(donjon.min_trapped_chests, 0)
	var hi := maxi(donjon.max_trapped_chests, lo)
	while forced.size() + trapped.size() < lo and not safe.is_empty():
		trapped.append(safe.pop_back())
	while forced.size() + trapped.size() > hi and not trapped.is_empty():
		safe.append(trapped.pop_back())
	for r in trapped:
		r.chest_trap_state = 1
	for r in safe:
		r.chest_trap_state = 0
	print("Coffres piégés : ", (forced + trapped).map(func(r): return r.room_id))


func go_to_connected_room(index: int):
	if not current_room_Ressource:
		push_error("❌ Current room undefined.")
		return

	if index < 0 or index >= current_room_Ressource.connected_room_ids.size():
		push_error("❌ Invalid room index")
		return

	var next_room_id = current_room_Ressource.connected_room_ids[index]
	var next_room = get_room_by_id(next_room_id)
	if not next_room:
		push_error("❌ Connected room introuvable pour ID : " + next_room_id)
		return

	enter_room(next_room)


func _enter_scene_in_current_room(scene: PackedScene, ennemy_are_embushed: bool = false, heroes_are_embushed: bool = false):
	if TheRoom_we_are_in != current_room_Ressource:
		LastRoom_we_were_in = TheRoom_we_are_in
		TheRoom_we_are_in = current_room_Ressource
	current_room_Ressource.explored = true
	var cellar := get_room_by_id("Cellar")
	if cellar != null and cellar.ennemikilled == true:
		end.visible = true

	# Détermine la phase en fonction de la scène chargée.
	var loading_combat := current_room_Ressource.combat_scene \
			and scene == current_room_Ressource.combat_scene \
			and current_room_Ressource.ennemikilled == false
	GameState.current_phase = GameStat.GamePhase.COMBAT if loading_combat else GameStat.GamePhase.EXPLORATION
	current_scene_kind = SaveManager.SCENE_COMBAT if loading_combat else SaveManager.SCENE_EXPLORATION

	await sceneTransition.fade_out()
	if scene:
		if current_room_node:
			print("old scene is ", current_room_node.name)
			print("free old room")
			current_room_node.free()
			current_room_node = null
 
		var new_scene
		if loading_combat:
			new_scene = scene.instantiate()
			var combat_manager = new_scene.find_child("CombatManager", true, false)
			if combat_manager:
				combat_manager.encounter = current_room_Ressource.encounter
				combat_manager.ennemy_are_ambushed = ennemy_are_embushed
				combat_manager.heroes_are_ambushed = heroes_are_embushed
				print("⚔️ Encounter assigned to CombatManager")
			else:
				push_error("⚠️ CombatManager introuvable dans la scène de combat")
		else:
			new_scene = current_room_Ressource.exploration_scene.instantiate()
 
		room_container.add_child(new_scene)
		current_room_node = new_scene
		print("Start new room: ", new_scene.name)
		await sceneTransition.fade_in()
	autosave()

func go_to_campement():
	await sceneTransition.fade_out()
	if current_room_node and is_instance_valid(current_room_node):
		current_room_node.queue_free()
		current_room_node = null

	GameState.current_phase = GameStat.GamePhase.CAMP
	current_scene_kind = SaveManager.SCENE_CAMP
	var campement_scene: PackedScene = load(campement_scene_path)
	campement_node = campement_scene.instantiate()
	room_container.add_child(campement_node)
	await sceneTransition.fade_in()
	autosave()

func return_to_exploration():
	await sceneTransition.fade_out()
 
	# Sortie du camp = retour en exploration.
	GameState.current_phase = GameStat.GamePhase.EXPLORATION
	current_scene_kind = SaveManager.SCENE_EXPLORATION

	if campement_node and is_instance_valid(campement_node):
		campement_node.queue_free()
		campement_node = null
 
	var scene_to_load: PackedScene = null
	if current_room_Ressource and current_room_Ressource.exploration_scene:
		scene_to_load = current_room_Ressource.exploration_scene
 
	if scene_to_load:
		var new_scene = scene_to_load.instantiate()
		room_container.add_child(new_scene)
		current_room_node = new_scene
		var exploManager = new_scene.get_node("ExplorationManager") as ExplorationManager

	await sceneTransition.fade_in()
	autosave()

#------------------------------------------------------
signal inventory_changed

## Équipements identifiés (clés Equipment.item_key()). Un objet non identifié
## cache sa corruption, son effet maudit et ses bonus négatifs. Une fois un
## objet examiné par la Mystique, tous ses exemplaires sont connus.
var identified_items: Array[String] = []


func is_identified(item: Equipment) -> bool:
	if item == null or item is Potion or item is MoneyPouch:
		return true
	return identified_items.has(item.item_key())


## Identifie tout l'équipement du groupe : le sac et les objets portés.
## Renvoie les objets corrompus découverts à cette occasion.
func identify_all_items() -> Array[Equipment]:
	var all: Array[Equipment] = []
	all.append_array(inventory)
	for cd in characters:
		if cd != null:
			all.append_array(cd.equipped_items)
	var cursed: Array[Equipment] = []
	for it in all:
		if it == null or is_identified(it):
			continue
		identified_items.append(it.item_key())
		if it.isCursed:
			cursed.append(it)
	emit_signal("inventory_changed", null)
	return cursed


# ════════════════════════════════════════════════════════════════════
#  CARTES D'AFFINITÉ (cf. scripts/cards/affinity_card.gd)
# ════════════════════════════════════════════════════════════════════
signal cards_changed
## Cartes possédées (une même carte peut figurer plusieurs fois).
var affinity_cards: Array[AffinityCard] = []
## Réserve dans laquelle les combats tirent, sauf réserve propre au combat.
@export var card_pool: Array[AffinityCard] = []
## Chance de gagner une carte à chaque victoire (sauf réglage du combat).
@export_range(0.0, 1.0) var card_drop_chance: float = 0.6
## Cartes en main au début d'une nouvelle partie.
@export var starting_cards: Array[AffinityCard] = []


func add_card(card: AffinityCard) -> void:
	if card == null:
		return
	if card.innate and affinity_cards.has(card):
		return
	affinity_cards.append(card)
	emit_signal("cards_changed")


func remove_card(card: AffinityCard) -> void:
	var i := affinity_cards.find(card)
	if i >= 0:
		affinity_cards.remove_at(i)
		emit_signal("cards_changed")


## Cartes propres aux personnages (Ribaldry, Tales of old, Sermon…) :
## toujours en main, en un seul exemplaire. Elles sont cherchées dans la
## réserve et la main de départ.
func ensure_innate_cards() -> void:
	var innate: Array[AffinityCard] = []
	for c in card_pool + starting_cards:
		if c != null and c.innate and not innate.has(c):
			innate.append(c)
	for c in innate:
		var n := affinity_cards.count(c)
		if n == 0:
			affinity_cards.append(c)
		while n > 1:
			affinity_cards.erase(c)
			n -= 1
	emit_signal("cards_changed")


## Carte gagnée à la victoire (ou null) : chance et réserve du combat si
## elles sont réglées, sinon celles du GameManager.
func roll_card(encounter = null) -> AffinityCard:
	var chance := card_drop_chance
	var pool: Array[AffinityCard] = card_pool
	if encounter is CombatEncounter:
		if encounter.card_drop_chance >= 0.0:
			chance = encounter.card_drop_chance
		if not encounter.card_pool.is_empty():
			pool = encounter.card_pool
	# Les cartes propres aux personnages ne se trouvent pas dans le donjon.
	var usable := pool.filter(func(c): return c != null and not c.innate)
	if usable.is_empty() or randf() >= chance:
		return null
	return usable.pick_random()

## Charge une scène arbitraire hors du flux salle-par-salle (branches du boss).
## Pas d'autosave ici : la scène chargée n'est pas celle référencée par la
## RoomResource, un chargement rejouerait donc le combat de la salle depuis son
## intro — ce qui reste cohérent, mais ne mérite pas d'écraser l'autosave.
func load_scene_direct(scene: PackedScene, encounter: CombatEncounter = null) -> void:
	current_scene_kind = SaveManager.SCENE_COMBAT
	await sceneTransition.fade_out()
 
	if current_room_node and is_instance_valid(current_room_node):
		current_room_node.free()
		current_room_node = null
 
	var new_scene = scene.instantiate()
 
	# Si un encounter est fourni, on le passe au CombatManager de la scène
	if encounter != null:
		var combat_manager = new_scene.find_child("CombatManager", true, false)
		if combat_manager:
			combat_manager.encounter = encounter
		else:
			push_error("load_scene_direct : CombatManager introuvable dans la scène.")
 
	room_container.add_child(new_scene)
	current_room_node = new_scene
	await sceneTransition.fade_in()
	
## Ajoute un objet au sac d'équipe. Une potion se range dans une pile
## existante quand il y en a une (et que la pile n'est pas pleine), sinon
## elle occupe une nouvelle case.
## Le signal porte toujours l'objet effectivement présent dans `inventory` :
## InventoryUI s'en sert pour savoir s'il doit créer une case ou juste
## rafraîchir le compteur d'une case déjà affichée.
func add_to_inventory(item: Equipment):
	if item == null:
		return
	AudioManager.play_sfx("pickup")

	# Une bourse traverse l'écran de victoire comme une carte de butin, puis
	# verse son contenu au compteur. Elle n'occupe jamais de case.
	if item is MoneyPouch:
		add_money((item as MoneyPouch).number)
		return

	if item is Potion:
		var incoming: Potion = item as Potion
		# On ne met jamais le .tres partagé dans l'inventaire : `number` est
		# muté à chaque gorgée, ça corromprait la ressource pour tout le jeu.
		if incoming.origin_path == "" and incoming.resource_path != "":
			incoming = Potion.make(incoming, incoming.number)

		for existing in inventory:
			if existing is Potion and (existing as Potion).can_stack_with(incoming):
				var stack: Potion = existing as Potion
				if stack.number + incoming.number <= stack.max_stack:
					stack.number += incoming.number
					emit_signal("inventory_changed", stack)
					print("add %d %s to inventory (pile : %d)" % [incoming.number, stack.name, stack.number])
					return
		inventory.append(incoming)
		emit_signal("inventory_changed", incoming)
		print("add " + incoming.name + " to inventory")
		return

	inventory.append(item)
	emit_signal("inventory_changed", item)
	print ("add "+ item.name+" to inventory")
	for i in inventory:
		print ( i.name + " is in Inventory GM ")


# ════════════════════════════════════════════════════════════════════
#  ARGENT & PRISONNIERS
# ════════════════════════════════════════════════════════════════════

## Verse (ou retire, avec un montant négatif) de l'argent. Le total ne
## descend jamais sous zéro.
func add_money(amount: int) -> void:
	if amount == 0:
		return
	money = max(0, money + amount)
	emit_signal("resources_changed", money, prisoners)
	print("💎 %+d → %d crystals" % [amount, money])


## Ajoute des prisonniers ramenés d'un combat.
func add_prisoners(count: int) -> void:
	if count == 0:
		return
	prisoners = max(0, prisoners + count)
	emit_signal("resources_changed", money, prisoners)
	print("⛓️ %+d → %d prisonnier(s)" % [count, prisoners])


## Dépense `amount` si l'équipe en a les moyens. Retourne false et ne
## touche à rien sinon — de quoi brancher une boutique sans y repenser.
func spend_money(amount: int) -> bool:
	if amount <= 0 or money < amount:
		return false
	money -= amount
	emit_signal("resources_changed", money, prisoners)
	return true


## Retire `count` exemplaires d'un objet du sac. Retourne true si la pile est
## tombée à zéro (la case doit alors être vidée côté UI).
func remove_from_inventory(item: Equipment, count: int = 1) -> bool:
	if item == null:
		return false
	if item is Potion:
		var potion: Potion = item as Potion
		potion.number -= count
		if potion.number > 0:
			return false
	var idx := inventory.find(item)
	if idx >= 0:
		inventory.remove_at(idx)
	return true


## Jette un objet du sac : toute la pile disparaît. Le signal (avec null)
## fait reconstruire les inventaires affichés.
func discard_from_inventory(item: Equipment) -> void:
	if item == null or not inventory.has(item):
		return
	inventory.erase(item)
	print("discard ", item.name)
	emit_signal("inventory_changed", null)


## Tire du butin dans la table globale. `rolls`/`chance` à -1 reprennent les
## réglages de la table. Les objets tirés ne sont PAS ajoutés à l'inventaire :
## l'appelant décide quand (écran de victoire, ouverture de coffre…).
func roll_loot(rolls: int = -1, chance: float = -1.0) -> Array[Equipment]:
	var table := get_loot_table()
	if table == null:
		return [] as Array[Equipment]
	return table.roll(rolls, chance)


## Résout la table de butin : celle de l'inspecteur si elle est réglée, sinon
## la table par défaut du projet (chargée à la demande pour qu'un fichier
## manquant n'empêche pas le jeu de démarrer).
func get_loot_table() -> LootTable:
	if loot_table == null and ResourceLoader.exists(DEFAULT_LOOT_TABLE_PATH):
		var res = load(DEFAULT_LOOT_TABLE_PATH)
		if res is LootTable:
			loot_table = res
		else:
			push_warning("GameManager : %s n'est pas une LootTable." % DEFAULT_LOOT_TABLE_PATH)
	return loot_table

func initialize_affinities(thecharacters: Array[CharacterData]):
	for chara in thecharacters:
		chara.affinity = {}
		chara.talked_with = []
		for other in thecharacters:
			if other != chara:
				chara.affinity[other.Charaname] = 0
	
func show_history_scene(history_res: HistoryScene) -> Node:
	var overlay_scene := preload("res://scripts/History/history.tscn")
	var overlay := overlay_scene.instantiate()

	overlay.history_scene = history_res
	get_tree().current_scene.add_child(overlay)

	return overlay
func show_Animatic_scene(Anim: Animatic, cam: Camera) -> Node:
	var Animatic_scene := preload("res://animatic/animatic_scene.tscn")
	var overlay := Animatic_scene.instantiate()
	
	overlay.animatic = Anim
	#overlay.cam=cam
	get_tree().current_scene.add_child(overlay)

	return overlay


# ════════════════════════════════════════════════════════════════════
#  SAUVEGARDE / CHARGEMENT
# ════════════════════════════════════════════════════════════════════

## Sauvegarde automatique, appelée à la fin de chaque transition de scène.
func autosave() -> void:
	if not autosave_enabled or not game_started:
		return
	SaveManager.save_to_slot(SaveManager.AUTO_SLOT, self)


## Sauvegarde manuelle dans un slot choisi par le joueur.
func save_to_slot(slot: int) -> bool:
	return SaveManager.save_to_slot(slot, self)


## Restaure une partie et charge la scène correspondante.
## Le combat éventuellement en cours au moment de la sauvegarde est rejoué
## depuis son début : seul l'état persistant (party, inventaire, donjon) est
## restitué, jamais le déroulé d'un tour.
func load_game(slot: int) -> bool:
	var data: Dictionary = SaveManager.read_slot(slot)
	if data.is_empty():
		push_error("❌ Slot %d vide ou illisible." % slot)
		SaveManager.load_finished.emit(slot, false)
		return false

	if save_menu:
		save_menu.hide_menu()

	# On repart de l'état d'origine pour que tout ce que la sauvegarde ne
	# couvre pas (partie en cours, run précédent) soit effacé.
	SaveManager.restore_pristine(self)
	if not SaveManager.apply_state(data, self):
		push_error("❌ Chargement du slot %d impossible." % slot)
		SaveManager.load_finished.emit(slot, false)
		return false

	game_started = true
	# Le pointeur se repose directement sur la salle chargée, sans traverser
	# la carte depuis là où il était avant le chargement.
	map_pointer_position = Vector2.INF

	await sceneTransition.fade_out()
	if start_menu and is_instance_valid(start_menu):
		start_menu.queue_free()
		start_menu = null
	if campement_node and is_instance_valid(campement_node):
		campement_node.queue_free()
		campement_node = null
	if current_room_node and is_instance_valid(current_room_node):
		current_room_node.queue_free()
		current_room_node = null
	await get_tree().process_frame

	_restore_scene(str(data.get("scene_kind", SaveManager.SCENE_EXPLORATION)))
	print("📂 Partie chargée depuis le slot %d" % slot)
	SaveManager.load_finished.emit(slot, true)
	return true


## Ré-instancie la scène correspondant à la nature enregistrée. Chaque branche
## délègue aux fonctions de transition existantes pour garder un seul chemin de
## câblage (encounter du CombatManager, fades, phase de jeu).
func _restore_scene(kind: String) -> void:
	if current_room_Ressource == null:
		push_warning("Chargement : salle inconnue, repli sur la salle de départ.")
		current_room_Ressource = get_room_by_id(donjon.start_room_id) if donjon else null
		if current_room_Ressource == null:
			push_error("❌ Impossible de restaurer une salle.")
			await sceneTransition.fade_in()
			return

	var room := current_room_Ressource
	if kind == SaveManager.SCENE_CAMP:
		if room.CanCamp:
			await go_to_campement()
			return
		push_warning("Chargement : camp impossible dans %s, repli sur l'exploration." % room.room_id)

	elif kind == SaveManager.SCENE_DOOR:
		if room.door_scene:
			# changedoor=true pour ne pas écraser la salle précédente
			# restaurée depuis la sauvegarde.
			await enter_room(room, true)
			return
		push_warning("Chargement : %s n'a pas de door_scene, repli sur l'exploration." % room.room_id)

	elif kind == SaveManager.SCENE_COMBAT:
		if room.combat_scene and not room.ennemikilled:
			await _enter_scene_in_current_room(room.combat_scene)
			return
		# Combat déjà gagné entre-temps : on retombe sur l'exploration.

	if room.exploration_scene == null:
		push_error("❌ %s n'a pas d'exploration_scene, chargement impossible." % room.room_id)
		await sceneTransition.fade_in()
		return
	await _enter_scene_in_current_room(room.exploration_scene)


## Ouvre l'écran de sauvegarde (bouton du GameManager).
func open_save_menu() -> void:
	if save_menu:
		save_menu.open(SaveMenu.Mode.SAVE)


## Ouvre l'écran de chargement (menu principal).
func open_load_menu() -> void:
	if save_menu:
		save_menu.open(SaveMenu.Mode.LOAD)
