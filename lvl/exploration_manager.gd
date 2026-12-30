extends Node2D
class_name ExplorationManager


@export var chara_explo_scene : PackedScene
@onready var Doortext = $Button/Doortext
@onready var DoorButton = $Button
@onready var slots : Array[ExplorationPosition] = []
var characters: Array[Node] = []
var big_size = Vector2(1.1, 1.1)
var startsize = Vector2(1.0, 1.0)
var current_tween: Tween = null
var selected_character: CharaExplo = null
var over_chara: CharaExplo
var move_mode: bool = false
## Duree du glissement lors d'un echange de position, alignee sur le 0.5 s
## de Move.gd en combat.
@export var swap_move_time: float = 0.5
## Vrai pendant l'animation d'echange : bloque les clics et le bouton move.
var _swapping: bool = false
@onready var viewport: Viewport = $"../SubViewportContainer/SubViewport"
@onready var donjon_map: Map = $"../SubViewportContainer/SubViewport/map"
@onready var portraits = $"../Portraits".get_children()
@onready var portrait_selector =$"../Portraits/ExploCharaselector"
var DoorNumber:int =0
var gm : GameManager
@onready var campButton: Button = $Campement
@onready var interactable =  $Interactable
@onready var menuPerso = $"../MenuPerso"
@onready var bouton_menuPerso=$"../charaPortrait2/charaPortraitButton"
@onready var NameLabel= $"../Name"
## Même organisation que la porte : portrait du sélectionné dans le grand
## cadre, colonne de portraits (charaPortraitFrame1..4) pour sélectionner,
## et bloc Kinks entre les stats et les boutons de capacité.
@onready var selected_portrait: TextureRect = get_node_or_null("../charaPortrait")
@onready var kinks_block: RichTextLabel = get_node_or_null("../Kinks")
## Composant de la colonne de portraits (préchargé : pas de dépendance au
## cache des class_name).
const PORTRAIT_COLUMN := preload("res://UI/portrait_column.gd")
var portrait_entries: Array = []
@onready var Stamina=$"../Stamina"
@onready var Horny=$"../Horny"
@onready var Guilt=$"../Guilt"
@onready var Att=$"../AttLabel"
@onready var Def =$"../DefLabel"
@onready var WillPower= $"../WillPower"
@onready var StaminaProgressBar = $"../StaminaProgressBar"
@onready var LustProgressBar =$"../LustProgressBar"
@onready var GuiltProgressBar = $"../GuiltProgressBar"
@onready var Items =$"../Items"
const SELECTOR_TEX = preload("res://UI/UI boxes/UI_combat_selector.png")
var selectorChara : Sprite2D
@onready var campTexture=$Campement/CampFire2
@onready var GoToCampement=$GoToCampement
@onready var DoorTuto=$DoorTuto
@export var showselector = true

# --- Bouton skill exploration (à AJOUTER dans la scène, voir notes en bas)
# Mets le node Button dans ta scène à : ../ExploSkillButton  (ou adapte le chemin)
@onready var explo_skill_button: Button = $"../ExploSkillButton"
@onready var explo_move_button: Button = $"../ExploSkillButtonMove"

# --- État de sélection de cible pour un skill d'exploration
var pending_explo_skill: ExplorationSkill = null
var is_selecting_explo_target: bool = false

# ── Panneau bas-droit : carte OU sac d'équipe ────────────────────────
# Même mécanique que la scène porte : les deux occupent le même coin, le
# bouton bascule de l'un à l'autre. Le sac réutilise DoorInventory, qui
# lit gm.inventory et sait faire boire les potions.
@onready var map_container = get_node_or_null("../SubViewportContainer")
@onready var contour_map = get_node_or_null("../ContourMap")
@onready var inventory_panel: DoorInventory = get_node_or_null("../InventoryPanel")
@onready var toggle_map_inventory: Button = get_node_or_null("../ToggleMapInventory")
var showing_inventory: bool = false
## Boutons carte / sac côte à côte (cf. UI/map_bag_buttons.gd).
var map_bag_buttons: Dictionary = {}

# ── Ligne « Buffs : » de la fiche personnage ─────────────────────────
# Les icônes sont construites par code (cf. UI/buff_row.gd). Si la scène
# contient un libellé nommé "Buffs", elles se posent automatiquement juste
# derrière son texte ; sinon la ligne dessine son propre titre à
# buffs_row_position.
## Coin haut-gauche de la ligne quand la scène n'a pas de libellé "Buffs".
@export var buffs_row_position: Vector2 = Vector2(700, 994)
## Décalage à appliquer aux icônes posées derrière le libellé "Buffs".
@export var buffs_icons_nudge: Vector2 = Vector2.ZERO
var buff_row: BuffRow = null


func _ready():
	for child in $"../HeroPosition".get_children():
		if child is ExplorationPosition:
			slots.append(child)
	DoorButton.connect("mouse_entered",Door_over)
	DoorButton.connect("mouse_exited",Door_notover)
	DoorTuto.visible=false
	gm = get_tree().root.get_node("GameManager") as GameManager
	GameState.current_phase = GameStat.GamePhase.EXPLORATION
	GoToCampement.visible=false
	# Lust pas encore présentée (avant le combat du tutoriel) : ligne de la
	# fiche masquée aussi (les jauges des slots, elles, sont gérées par
	# positionexplo.gd).
	if gm.lust_ui_hidden():
		# La culpabilité arrive avec la lust : la montrer seule laisserait le
		# trou de la ligne lust juste au-dessus.
		for path in ["../Horny", "../LustProgressBar", "../LustIcon",
				"../Guilt", "../GuiltProgressBar", "../GuiltIcon"]:
			var n := get_node_or_null(path) as CanvasItem
			if n != null:
				n.visible = false
	GoToCampement.scale=Vector2(0.0,0.0)
	if gm.current_room_Ressource.CanCamp:
		campButton=$Campement
		campButton.visible=true
		#interactable.visible=false
		campButton.connect("button_down",go_to_campement)
		campButton.connect("mouse_entered",campement_over)
		campButton.connect("mouse_exited",campement_notover)
		# Même contour au survol que les objets interactifs.
		INTERACTABLE.setup_outline(campTexture)
		if gm.current_room_Ressource.CampDone:
			campButton.disabled=true
			campTexture.texture=preload("res://camp_imgs/PROP_campfire_closed.png")
			campTexture.modulate= Color.DARK_GRAY
	else :
		campButton.visible=false
		#interactable.visible=true
	menuPerso.characters=gm.characters
	print ("characters atribués ")
	menuPerso.change_in_equipment.connect(_on_character_equipment_changed)
	# Une potion bue depuis le menu perso change les jauges : la fiche
	# affichée en exploration doit suivre.
	menuPerso.potion_used.connect(_on_potion_used)
	# Nouvelle salle : chacun peut de nouveau recevoir le fouet.
	for cd in gm.characters:
		if cd != null and cd.explo_skill_room != _room_id():
			cd.explo_skill_room = ""
	#explo_skill_button.connect("button_down",_on_explo_skill_button_pressed)
	_setup_buff_row()
	load_characters_from_gamestat()
	for chara in characters:
		chara.update_display()
	selected_character =characters[0]
	selected_character.animate_selected()
	var history_overlay: Node = null
	if gm.current_room_Ressource.exploration_scene_history != null \
			and not gm.current_room_Ressource.exploration_history_played:
		print("find history Scene")
		history_overlay = gm.show_history_scene(gm.current_room_Ressource.exploration_scene_history)
		gm.current_room_Ressource.exploration_history_played = true
	# Premier campement trouvé de la partie : dialogue, après celui de la salle.
	var room_res: RoomResource = gm.current_room_Ressource
	if room_res.CanCamp and not room_res.CampDone and gm.tutorial_once("camp_found"):
		_play_after(history_overlay, CAMP_FOUND_DIALOGUE)
	# Tutoriel d'exploration : première salle nettoyée, après le combat du
	# tutoriel (dans la salle de départ, une partie de l'interface est cachée).
	elif not gm.lust_ui_hidden() and gm.tutorial_once("explo"):
		_show_explo_tuto(history_overlay)

	portrait_selector.position = portraits[0].position

	bouton_menuPerso.connect("button_down", showMenuPerso)

	if donjon_map== null:
		donjon_map=$"../SubViewportContainer/SubViewport/map"
	donjon_map.focus_on_room(gm.current_room_Ressource,viewport)
		#donjon_map.move_to_position(donjon_map.curentposition)
	create_selector_sprite()
	call_deferred("_init_selection")

	load_interactable()

	# --- Bouton du skill d'exploration
	if explo_skill_button != null:
		explo_skill_button.connect("button_down", _on_explo_skill_button_pressed)
		_refresh_explo_skill_button()

	# --- Bouton de deplacement (echange de position entre deux heros)
	if explo_move_button != null:
		explo_move_button.connect("button_down", _on_move_skill_button_pressed)
		_refresh_move_button()

	# --- Bascule carte / sac d'équipe, dans le coin bas-droit
	_setup_map_inventory_toggle()
	_setup_portrait_column()
	_align_hud()

const CAMP_FOUND_DIALOGUE := "res://dialogue/tuto/campFound.tres"


## Joue un dialogue (HistoryScene) une fois `previous` refermé, sans bloquer
## le _ready() qui l'appelle.
func _play_after(previous: Node, history_path: String) -> void:
	if previous != null and is_instance_valid(previous):
		await previous.history_finished
	var res := load(history_path) as HistoryScene
	if res != null:
		gm.show_history_scene(res)


const TUTO := preload("res://lvl/Hall1/tuto.gd")

func _show_explo_tuto(dialogue: Node) -> void:
	var tuto := Control.new()
	tuto.name = "ExploTuto"
	tuto.set_script(TUTO)
	tuto.tutorial = "explo"
	tuto.visible = false
	get_parent().add_child.call_deferred(tuto)
	if dialogue != null and is_instance_valid(dialogue):
		await dialogue.history_finished
	else:
		# Le temps que l'interface et la carte prennent leur place.
		await get_tree().create_timer(0.8).timeout
	if is_instance_valid(tuto) and tuto.is_inside_tree():
		tuto.showTuto()


func _init_selection():
	selectCharacter(characters[0])
	_move_selectors_to_selected()

func load_characters_from_gamestat():
	characters.clear()

	for i in gm.characters.size():
		var hero_data = gm.characters[i]
		var chara = chara_explo_scene.instantiate()
		chara.characterData = hero_data
		add_child(chara)
		chara.load_chara()
		characters.append(chara)

		# Placement dans le slot correspondant
		var slot_index = hero_data.Chara_position
		move_character_to_slot(chara, slots[slot_index])

		portraits[slot_index].set_occupant(chara)


## --- Nouvelle logique pour passer à la prochaine room ---
func go_to_next_room():

	if not gm:
		push_error("ExplorationManager: GameManager introuvable dans la scène !")
		return

	if not gm.current_room_Ressource:
		push_error("ExplorationManager: aucune room courante !")
		return

	# Récupère la liste d'IDs des rooms connectées
	var connected_ids: Array = gm.current_room_Ressource.connected_room_ids
	if connected_ids == null or connected_ids.is_empty():
		push_warning("ExplorationManager: aucune salle connectée depuis " + str(gm.current_room_Ressource.room_id))
		return

	# Vérifie DoorNumber
	if DoorNumber < 0 or DoorNumber >= connected_ids.size():
		push_error("ExplorationManager: DoorNumber invalide (%d)" % DoorNumber)
		return

	# Récupère l'ID de la room cible et résoud la ressource via le GameManager
	var next_room_id: String = connected_ids[DoorNumber]
	var next_room: RoomResource = gm.get_room_by_id(next_room_id)
	if next_room == null:
		push_error("ExplorationManager: impossible de trouver la room pour ID '%s'" % next_room_id)
		return

	print("ExplorationManager → Passage à la room suivante :", next_room.room_id)
	gm.enter_room(next_room)

func move_character_to_slot(chara: CharaExplo, slot: ExplorationPosition):

	slot.set_occupant(chara)


func _swap_characters(chara1: CharaExplo, chara2: CharaExplo) -> void:
	var slot1 = chara1.characterData.Chara_position
	var slot2 = chara2.characterData.Chara_position
	var portrait1= chara1.exploPortrait
	var portrait2= chara2.exploPortrait

	_swapping = true

	# Les deux personnages glissent EN MEME TEMPS vers la place de l'autre :
	# assign_character() est une coroutine, on ne l'attend donc pas ici, sinon
	# le second ne partirait qu'une fois le premier arrive.
	slots[slot2].assign_character(chara1, swap_move_time)
	slots[slot1].assign_character(chara2, swap_move_time)

	chara1.characterData.Chara_position = slot2
	chara2.characterData.Chara_position = slot1
	portrait2.set_occupant(chara1)
	portrait1.set_occupant(chara2)

	# Les portraits ont echange leurs occupants : les selecteurs suivent, au
	# meme rythme que les personnages.
	_move_selectors_to_selected(swap_move_time)

	await get_tree().create_timer(swap_move_time).timeout
	_swapping = false
	_refresh_move_button()


func selectCharacter(thechara: CharaExplo):
	# Les clics sont ignores tant que l'echange en cours n'est pas termine.
	if _swapping:
		return

	# --- INTERCEPTION : mode deplacement (bouton ExploSkillButtonMove)
	if move_mode:
		if thechara != null and thechara != selected_character:
			_swap_characters(thechara, selected_character)
		set_move_mode(false)
		return

	# --- INTERCEPTION : mode "choix de cible pour un skill exploration"
	if is_selecting_explo_target and pending_explo_skill != null:
		if pending_explo_skill.can_target(thechara.characterData, _room_id()):
			_apply_explo_skill_to_target(thechara)
			return
		# Déjà fouetté dans cette salle : on annule, le clic le sélectionne.
		is_selecting_explo_target = false
		pending_explo_skill = null
		_highlight_explo_targets(false)

	thechara.animate_selected()

	var chara = thechara.characterData
	print (chara.Charaname+ " is selected")
	if !move_mode:
		selected_character.unselected()
		selected_character = thechara
		(thechara.sprite.material as ShaderMaterial).set_shader_parameter("enabled", true)
		# Le portrait suit le SLOT du personnage, pas son index de spawn :
		# characters.find() designait le mauvais portrait apres un echange.
		_move_selectors_to_selected()
		NameLabel.text=chara.Name
		if selected_portrait != null:
			selected_portrait.texture = chara.explorationPortrait
		if kinks_block != null:
			kinks_block.bbcode_enabled = true
			if chara.tags.is_empty():
				kinks_block.text = "Kinks: [color=AAAAAA][i]none[/i][/color]"
			else:
				kinks_block.text = "Kinks: %s" % ", ".join(chara.kink_labels())
		Def.bbcode_enabled = true
		Att.bbcode_enabled = true
		WillPower.bbcode_enabled = true
		Stamina.bbcode_enabled = true
		Guilt.bbcode_enabled = true
		Horny.bbcode_enabled = true
		# Valeur = base + kinks + équipement + buffs ; le détail au survol.
		_show_stat(Att, chara, "attack")
		_show_stat(Def, chara, "defense")
		_show_stat(WillPower, chara, "willpower")
		StatHover.pack_stat_row([[get_node_or_null("../Attack"), Att],
				[get_node_or_null("../BuffDeff"), Def],
				[get_node_or_null("../WillPowerIcon"), WillPower]])

		Stamina.text = "%d / %d" % [chara.current_stamina, chara.max_stamina]
		StaminaProgressBar.max_value= chara.max_stamina
		StaminaProgressBar.value=chara.current_stamina
		Guilt.text = "%d / %d" % [chara.current_stress, chara.max_stress]
		GuiltProgressBar.max_value=chara.max_stress
		GuiltProgressBar.value=chara.current_stress
		Horny.text = "%d / %d" % [chara.current_horniness, chara.max_horniness]
		LustProgressBar.max_value=chara.max_horniness
		LustProgressBar.value=chara.current_horniness
		if buff_row != null:
			buff_row.show_for(chara)
		update_equipment_icons(chara)

		# Refresh des boutons d'action (cooldown, disponibilité, etc.)
		_refresh_explo_skill_button()
		_refresh_move_button()

func update_equipment_icons(character: CharacterData):
	var slots = [
		Items.get_node("Item1"),
		Items.get_node("Item2")
	]
	for s in slots:
		if not s.unequip_requested.is_connected(_on_unequip_requested):
			s.unequip_requested.connect(_on_unequip_requested)

	for s in slots:
		s.remove_item()

	for i in range(character.equipped_items.size()):
		if i >= slots.size(): break
		var equip: Equipment = character.equipped_items[i]
		slots[i].assigne_item(equip)

## Objet équipé depuis le petit sac : fiche, cases d'objet et stats.
func _on_item_equipped(_item: Equipment, _target: CharacterData) -> void:
	if selected_character != null:
		selectCharacter(selected_character)


func _on_unequip_requested(item: Equipment) -> void:
	if selected_character == null:
		return
	_unequip_item(item, selected_character.characterData)
	selectCharacter(selected_character)
	if showing_inventory and inventory_panel != null and gm != null:
		inventory_panel.refresh(gm.inventory)


## Clic sur un objet des cases sous le portrait : il retourne dans le sac
## d'équipe. add_to_inventory() prévient aussi le menu personnage, qui range
## l'objet dans sa grille.
func _unequip_item(item: Equipment, chara: CharacterData) -> void:
	if chara == null or item == null:
		return
	var idx := chara.equipped_items.find(item)
	if idx < 0:
		return
	chara.equipped_items.remove_at(idx)
	var gm_node := get_tree().root.get_node_or_null("GameManager") as GameManager
	if gm_node != null:
		gm_node.add_to_inventory(item)
	DoorInventory.recompute_stats(chara)


func _on_character_equipment_changed(_chara: CharacterData):
	selectCharacter(selected_character)


## Une potion vient d'être bue : jauges du héros concerné, puis fiche à
## l'écran si c'est lui qui est sélectionné.
func _on_potion_used(_potion, target: CharacterData) -> void:
	for chara in characters:
		if chara != null and chara.characterData == target:
			chara.update_display()
			break
	if selected_character != null and selected_character.characterData == target:
		_refresh_stats_display(target)


# ════════════════════════════════════════════════════════════════════
#  PANNEAU BAS-DROIT — carte OU sac d'équipe
# ════════════════════════════════════════════════════════════════════

func _setup_map_inventory_toggle() -> void:
	# Le sac doit savoir à qui profitent les potions bues depuis ici, et les
	# jauges doivent suivre juste après. Ce câblage ne dépend pas du bouton
	# de bascule : on le fait avant d'en sortir.
	if inventory_panel != null:
		inventory_panel.set_target_provider(func():
			return selected_character.characterData if selected_character != null else null)
		if not inventory_panel.potion_used.is_connected(_on_potion_used):
			inventory_panel.potion_used.connect(_on_potion_used)
		if not inventory_panel.item_equipped.is_connected(_on_item_equipped):
			inventory_panel.item_equipped.connect(_on_item_equipped)
		# Un objet ramassé pendant que le sac est ouvert doit s'y afficher.
		if gm != null and not gm.inventory_changed.is_connected(_on_bag_inventory_changed):
			gm.inventory_changed.connect(_on_bag_inventory_changed)

	if toggle_map_inventory == null:
		return
	map_bag_buttons = MapBagButtons.split(toggle_map_inventory, null, null, 88.0)
	# Le cadre des icônes est transparent au centre : sans fond opaque, le
	# contour de la carte se voyait à travers (comme à la porte).
	MapBagButtons.ensure_box(map_bag_buttons.map, BOX_PX)
	MapBagButtons.ensure_box(map_bag_buttons.bag, BOX_PX)
	map_bag_buttons.map.pressed.connect(_show_inventory.bind(false))
	map_bag_buttons.bag.pressed.connect(_show_inventory.bind(true))
	_apply_map_inventory_view()


func _show_inventory(on: bool) -> void:
	showing_inventory = on
	_apply_map_inventory_view()


func _on_toggle_map_inventory() -> void:
	showing_inventory = not showing_inventory
	_apply_map_inventory_view()


func _on_bag_inventory_changed(_item = null) -> void:
	if showing_inventory and inventory_panel != null and gm != null:
		inventory_panel.refresh(gm.inventory)


## La carte et le sac occupent le même coin : l'un cache l'autre. L'icône du
## bouton montre la vue vers laquelle on basculera.
func _apply_map_inventory_view() -> void:
	if map_container:
		map_container.visible = not showing_inventory
	if contour_map:
		contour_map.visible = not showing_inventory
	if inventory_panel:
		inventory_panel.visible = showing_inventory
		if showing_inventory and gm != null:
			inventory_panel.refresh(gm.inventory)
	MapBagButtons.set_active(map_bag_buttons, showing_inventory)


func _on_button_button_down() -> void:
	DoorNumber = 0
	call_deferred("go_to_next_room")

func _on_button_mouse_entered() -> void:
	Doortext.scale = startsize
	Doortext.set_pivot_offset(Doortext.size / 2)

	if current_tween:
		current_tween.kill()
	current_tween = create_tween()
	current_tween.tween_property(Doortext , "scale", big_size, 0.2)

func _on_button_mouse_exited() -> void:
	Doortext.scale = big_size
	Doortext.set_pivot_offset(Doortext.size / 2)
	if current_tween:
		current_tween.kill()
	current_tween = create_tween()
	current_tween.tween_property(Doortext, "scale", startsize, 0.2)

## Ancien bouton "move" apparaissant au survol (scene exploration35 heritee).
## Redirige vers le mode deplacement du bouton ExploSkillButtonMove.
func _on_move_button_button_down() -> void:
	_on_move_skill_button_pressed()


func _on_button_2_button_down() -> void:
	DoorNumber = 1
	call_deferred("go_to_next_room")


const INTERACTABLE := preload("res://InteractibleObjectsScenes/InteractableObject.gd")

func go_to_campement() -> void:
	# Le campement n'est consommé qu'à la première capacité utilisée
	# (Campement.mark_camp_used) : entrer puis ressortir sans rien faire
	# (mauvais clic) le laisse disponible.
	gm.go_to_campement()

func sortie_du_camp():
	for chara in characters:
		chara.current_stamina = min(chara.max_stamina, chara.current_stamina + 10)
		chara.animate_heal(10, chara)
		chara.update_display()

func showMenuPerso():
	menuPerso.showMenu()

func create_selector_sprite():
	var sprite := Sprite2D.new()
	sprite.texture = SELECTOR_TEX
	add_child(sprite)
	selectorChara=sprite
	selectorChara.scale= Vector2(0.9,1.1)
	selectorChara.offset.y =-4.0
	selectorChara.z_index = 3
	if !showselector:
		selectorChara.modulate.a=0.0
func campement_over():
	if campButton != null and not campButton.disabled:
		INTERACTABLE.set_outline(campTexture, true)
	if !gm.current_room_Ressource.CampDone:
		GoToCampement.scale= Vector2(0.0,0.0)
		GoToCampement.visible=true
		var tween : Tween = create_tween()

		tween.set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(GoToCampement,"scale",Vector2(1.0,1.0),0.3).set_delay(0.3)
func campement_notover():
	INTERACTABLE.set_outline(campTexture, false)
	GoToCampement.visible=false
func Door_over():
	DoorTuto.scale= Vector2(0.0,0.0)
	DoorTuto.visible=true
	var tween : Tween = create_tween()
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(DoorTuto,"scale",Vector2(1.0,1.0),0.3).set_delay(0.8)
func Door_notover():
	DoorTuto.visible=false

func load_interactable():
	var room := gm.current_room_Ressource
	if room.interactable == null:
		print("no interactable in this room")
		return

	var obj := room.interactable.scene.instantiate()
	obj.data = room.interactable
	# Donne au coffre la référence vers SA salle, pour qu'il puisse
	# persister son état (ouvert/utilisé) après son queue_free().
	obj.room = room
	interactable.add_child(obj)


# --------------------------------------------------------------------
# MODE DEPLACEMENT (bouton ExploSkillButtonMove)
# --------------------------------------------------------------------

## Recale les deux selecteurs (portrait en haut, marqueur au sol) sur le
## personnage selectionne, en passant par son portrait et son slot courants
## plutot que par son index dans `characters`.
## `movetime` > 0 fait glisser les selecteurs au lieu de les teleporter.
func _show_stat(label: RichTextLabel, chara: CharacterData, stat: String) -> void:
	if label == null:
		return
	label.text = " %d" % chara.stat_breakdown(stat).total


# ════════════════════════════════════════════════════════════════════
#  ALIGNEMENTS DU HUD (faits en code : indépendants de la scène)
# ════════════════════════════════════════════════════════════════════

## Hauteur commune des icônes Attack / Défense / Volonté, à l'écran.
@export var stat_icon_height: float = 36.0
## Écart entre une icône de stat et sa valeur.
@export var stat_label_gap: float = 6.0
## Écart entre deux boutons du coin carte (même que carte / sac).
@export var hud_button_spacing: float = 88.0


const STAT_HOVER := preload("res://UI/stat_hover.gd")
const BOX_PX := 81.0   # cadre des boutons sac / carte (cf. MapBagButtons)


func _align_hud() -> void:
	_align_menu_button()
	_align_stat_row()
	# Survol immédiat d'une stat (icône OU valeur) : détail + grossissement.
	StatHover.use_will_icon(get_node_or_null("../WillPowerIcon"))
	var hover = STAT_HOVER.new(get_parent())
	for p in [["../Attack", Att, "attack"], ["../BuffDeff", Def, "defense"],
			["../WillPowerIcon", WillPower, "willpower"]]:
		hover.attach(get_node_or_null(p[0]), p[1], _stat_text.bind(p[2]))
	_setup_cards()


## Cartes d'affinité : consultables ici, jouables seulement au camp.
var card_hand: CardHand = null

func _setup_cards() -> void:
	if map_bag_buttons.is_empty() or card_hand != null:
		return
	card_hand = CardHand.install_hud(get_parent(),
			[map_bag_buttons.map, map_bag_buttons.bag, get_node_or_null("../charaPortrait2")],
			inventory_panel)
	map_bag_buttons.map.pressed.connect(card_hand.close)
	map_bag_buttons.bag.pressed.connect(card_hand.close)
	# Carte, sac et cartes : même rectangle, même cadre, boutons au-dessus.
	HudFrame.install(get_parent(), HudFrame.rect_of(inventory_panel), map_container,
			contour_map, inventory_panel, [map_bag_buttons.map, map_bag_buttons.bag,
			get_node_or_null("../charaPortrait2"), card_hand.toggle_button])


func _stat_text(stat: String) -> String:
	if selected_character == null:
		return ""
	return selected_character.characterData.stat_tooltip(stat)


## Bouton du menu personnage rangé avec les boutons sac et carte : même
## ligne, même écart, à gauche du sac.
func _align_menu_button() -> void:
	var menu := get_node_or_null("../charaPortrait2") as Control
	var bag := map_bag_buttons.get("bag") as Control
	if menu == null or bag == null:
		return
	var bag_center := Vector2((bag.offset_left + bag.offset_right) * 0.5,
			(bag.offset_top + bag.offset_bottom) * 0.5)
	var center := bag_center - Vector2(hud_button_spacing, 0)
	var w := menu.offset_right - menu.offset_left
	var h := menu.offset_bottom - menu.offset_top
	# Le bouton grandit depuis son centre (pivot) : c'est le centre du
	# rectangle, pas son coin, qui doit tomber sur la ligne sac / carte.
	menu.pivot_offset = Vector2(w, h) * 0.5
	menu.offset_left = center.x - w * 0.5
	menu.offset_top = center.y - h * 0.5
	menu.offset_right = menu.offset_left + w
	menu.offset_bottom = menu.offset_top + h
	# Survol : +15 % comme sac et carte (son script visait une échelle
	# absolue de 1.2 alors qu'il est à ~0.68 au repos).
	if "hover_scale" in menu:
		menu.hover_scale = menu.scale * 1.15
	# Même rang que sac et carte : au-dessus du panneau du sac (z 8).
	menu.z_as_relative = false
	menu.z_index = 10
	MapBagButtons.track_menu(menu, menuPerso)
	# Même fond que les boutons sac et carte : le cadre d'objet, à la même
	# taille à l'écran, centré sur l'icône.
	var box := menu.get_node_or_null("charaPortrait3") as TextureRect
	if box != null:
		box.visible = true
		# Au rang du bouton (dessiné derrière lui) et non un cran dessous :
		# à z -1 il tombait au rang du contour de la carte, qui passait devant.
		box.z_index = 0
		box.show_behind_parent = true
		box.scale = Vector2.ONE
		var local := Vector2(BOX_PX, BOX_PX) / menu.scale
		box.set_anchors_preset(Control.PRESET_TOP_LEFT)
		box.size = local
		box.position = Vector2(w, h) * 0.5 - local * 0.5


## Icônes de stats à la même hauteur et sur la même ligne, chaque valeur
## collée à droite de son icône et centrée sur elle.
func _align_stat_row() -> void:
	var pairs := [["../Attack", Att], ["../BuffDeff", Def], ["../WillPowerIcon", WillPower]]
	var icons: Array = []
	var center_y := 0.0
	for p in pairs:
		var icon := get_node_or_null(p[0]) as Sprite2D
		if icon == null or icon.texture == null or p[1] == null:
			return
		icons.append(icon)
		center_y += icon.position.y
	center_y /= float(icons.size())
	for i in icons.size():
		var icon: Sprite2D = icons[i]
		var label: RichTextLabel = pairs[i][1]
		var k := stat_icon_height / float(icon.texture.get_height())
		icon.scale = Vector2(k, k)
		icon.position.y = center_y
		var half_w := icon.texture.get_width() * k * 0.5
		var fsize := label.get_theme_font_size("normal_font_size")
		var line_h := float(fsize) * 1.2
		label.position = Vector2(icon.position.x + half_w + stat_label_gap, center_y - line_h * 0.5)


# ── Colonne de portraits (charaPortraitFrame1..4) : clic = sélection ──
func _setup_portrait_column() -> void:
	PORTRAIT_COLUMN.fit_selected(selected_portrait,
			get_node_or_null("../charaPortraitFrame") as Control)
	var frames: Array = []
	for i in 4:
		frames.append(get_node_or_null("../charaPortraitFrame%d" % (i + 1)))
	if frames.all(func(f): return f == null):
		return
	portrait_entries = PORTRAIT_COLUMN.build(frames, _on_portrait_frame_clicked)
	_refresh_portrait_column()


## Cadre i = position i de la formation. En mode déplacement,
## selectCharacter fait l'échange, comme un clic sur un ancien portrait.
func _on_portrait_frame_clicked(slot_index: int) -> void:
	for c in characters:
		if c != null and c.characterData.Chara_position == slot_index:
			selectCharacter(c)
			return


func _refresh_portrait_column() -> void:
	if portrait_entries.is_empty():
		return
	var by_slot: Array = [null, null, null, null]
	for c in characters:
		if c != null:
			by_slot[clampi(c.characterData.Chara_position, 0, 3)] = c.characterData
	var sel: CharacterData = selected_character.characterData if selected_character != null else null
	PORTRAIT_COLUMN.refresh(portrait_entries, by_slot, sel)


func _move_selectors_to_selected(movetime: float = 0.0) -> void:
	# Appelé à chaque sélection et après chaque échange de places.
	_refresh_portrait_column()
	if selected_character == null:
		return

	var portrait_target: Vector2 = portrait_selector.position
	if selected_character.exploPortrait != null:
		portrait_target = selected_character.exploPortrait.position

	var has_ground_target: bool = selectorChara != null and selected_character.CharaPosition != null
	var ground_target: Vector2 = Vector2.ZERO
	if has_ground_target:
		ground_target = selected_character.CharaPosition.charaUI.global_position
		ground_target.y += 45

	if movetime <= 0.0:
		portrait_selector.position = portrait_target
		if has_ground_target:
			selectorChara.position = ground_target
		return

	var tween := create_tween()
	tween.parallel().tween_property(portrait_selector, "position", portrait_target, movetime) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if has_ground_target:
		tween.parallel().tween_property(selectorChara, "position", ground_target, movetime) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Grise le bouton quand aucun personnage n'est selectionne ou que celui-ci ne
## peut pas etre deplace, et signale visuellement le mode actif.
func _refresh_move_button() -> void:
	if explo_move_button == null:
		return
	var usable: bool = selected_character != null \
			and selected_character.characterData != null \
			and selected_character.characterData.can_be_moved
	explo_move_button.disabled = not usable or _swapping
	explo_move_button.modulate = Color(1.4, 1.0, 0.6) if move_mode else Color.WHITE


## Bascule le mode deplacement : une fleche apparait au-dessus de chaque
## personnage NON selectionne. Cliquer sur l'un d'eux (sur la scene ou sur son
## portrait) echange sa position avec celle du personnage selectionne.
func set_move_mode(on: bool) -> void:
	move_mode = on
	for c in characters:
		if c != null:
			c.set_move_target(on and c != selected_character)
	_refresh_move_button()


func _on_move_skill_button_pressed() -> void:
	if selected_character == null:
		return
	if move_mode:
		set_move_mode(false)
		return
	if selected_character.characterData != null and not selected_character.characterData.can_be_moved:
		print("%s ne peut pas etre deplace." % selected_character.characterData.Charaname)
		return

	# Le mode deplacement et le ciblage de skill s'excluent.
	if is_selecting_explo_target:
		is_selecting_explo_target = false
		pending_explo_skill = null
		_highlight_explo_targets(false)
		if selected_character.sprite.material is ShaderMaterial:
			(selected_character.sprite.material as ShaderMaterial).set_shader_parameter("enabled", true)

	set_move_mode(true)


# --------------------------------------------------------------------
# SKILL D'EXPLORATION (lust -> guilt, etc.)
# --------------------------------------------------------------------

## Met à jour l'icône / l'état disabled du bouton skill en fonction du
## personnage sélectionné et de son cooldown.
## Sprite2D d'icône posée dans la scène sous le bouton de skill. C'est elle
## qu'on met à jour — voir _refresh_explo_skill_button().
func _skill_button_icon() -> Sprite2D:
	if explo_skill_button == null:
		return null
	for child in explo_skill_button.get_children():
		if child is Sprite2D:
			return child
	return null


func _refresh_explo_skill_button() -> void:
	if explo_skill_button == null:
		return

	# L'icône était affichée DEUX FOIS : par la Sprite2D de la scène (texture du
	# fouet en dur, centrée et à l'échelle 0.83) et par Button.icon assigné ici
	# avec la même texture, mais dessinée à sa taille native et au placement du
	# thème. On ne garde que la Sprite2D : elle suit le personnage sélectionné
	# et s'aligne sur l'icône du bouton de déplacement, juste en dessous.
	explo_skill_button.icon = null
	var icon_sprite := _skill_button_icon()

	var skill: ExplorationSkill = null
	if selected_character != null:
		var skills: Array = selected_character.characterData.exploration_skill_resources
		if not skills.is_empty() and skills[0] != null:
			skill = skills[0]

	if skill == null:
		explo_skill_button.disabled = true
		if icon_sprite != null:
			icon_sprite.visible = false
		return

	if icon_sprite != null:
		icon_sprite.texture = skill.icon
		icon_sprite.visible = skill.icon != null
	explo_skill_button.disabled = not _explo_skill_ready(skill)
	if icon_sprite != null:
		icon_sprite.modulate = Color(0.4, 0.4, 0.4) if explo_skill_button.disabled else Color.WHITE


func _room_id() -> String:
	return gm.current_room_Ressource.room_id if gm.current_room_Ressource != null else ""


## Utilisable, et il reste au moins un personnage à cibler dans cette salle.
func _explo_skill_ready(skill: ExplorationSkill) -> bool:
	if not skill.can_use(selected_character.characterData):
		return false
	for c in characters:
		if c != null and skill.can_target(c.characterData, _room_id()):
			return true
	return false


## Quand l'utilisateur clique sur le bouton de skill : entre en mode
## "sélection de cible". Le prochain clic sur un portrait/chara sera
## interprété comme une cible (voir selectCharacter()).
func _on_explo_skill_button_pressed() -> void:
	if selected_character == null:
		return
	var skills: Array = selected_character.characterData.exploration_skill_resources
	if skills.is_empty() or skills[0] == null:
		return

	var skill: ExplorationSkill = skills[0]
	if not _explo_skill_ready(skill):
		print("Skill non utilisable (cooldown ou pas assez de Lust)")
		return

	set_move_mode(false)
	pending_explo_skill = skill

	# Si le skill ne cible que le caster, on l'applique direct
	if skill.target_type == ExplorationSkill.TargetType.SELF:
		_apply_explo_skill_to_target(selected_character)
		return

	is_selecting_explo_target = true
	print("Sélectionne une cible pour le skill : ", skill.descriptionName)
	# Feedback visuel sur les portraits/charas ciblables (optionnel)
	_highlight_explo_targets(true)


## Active/désactive un feedback visuel sur les cibles potentielles.
func _highlight_explo_targets(on: bool) -> void:
	for c in characters:
		if c == null:
			continue
		# Petit pulse via le shader d'outline existant
		var mat := c.sprite.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("enabled", on and (pending_explo_skill == null \
					or pending_explo_skill.can_target(c.characterData, _room_id())))


## Applique réellement le skill : animations caster + target, puis effet.
func _apply_explo_skill_to_target(target: CharaExplo) -> void:
	var caster: CharaExplo = selected_character
	var skill: ExplorationSkill = pending_explo_skill

	# Fin du mode sélection
	is_selecting_explo_target = false
	pending_explo_skill = null
	_highlight_explo_targets(false)
	# Remet le outline sur le selected
	if caster != null and caster.sprite.material is ShaderMaterial:
		(caster.sprite.material as ShaderMaterial).set_shader_parameter("enabled", true)

	if skill == null or caster == null or target == null:
		return

	# Vérifie le ciblage
	match skill.target_type:
		ExplorationSkill.TargetType.SELF:
			if target != caster:
				target = caster
		ExplorationSkill.TargetType.ALLY:
			# n'importe quel allié, y compris soi → OK
			pass
		ExplorationSkill.TargetType.ANY:
			pass

	# Animation du lanceur
	caster.skill_animation_finished.connect(
		func(): target.animate_explo_skill_target(skill, caster),
		CONNECT_ONE_SHOT
	)

	# On lance l'anim du caster SANS await — elle continue son cours,
	# et au moment où elle émet le signal, l'anim de la cible se lance en parallèle.
	caster.animate_explo_skill_cast(skill, target)

	# Effet logique
	var stam_loss := skill.stamina_cost_for(target.characterData)
	var guilt_before: int = target.characterData.current_stress
	skill.apply_effect(caster, target)
	target.characterData.explo_skill_room = _room_id()
	var guilt: int = target.characterData.current_stress - guilt_before
	# Pas avant que le jeu ait présenté la lust et la culpabilité.
	if guilt > 0 and not gm.lust_ui_hidden():
		target.float_text("+%d Guilt" % guilt, Color("#b98cff"))
	if stam_loss > 0:
		target.animate_heal(stam_loss, caster, Color(0.9, 0.25, 0.2))

	# Refresh visuel
	caster.update_display()
	if target != caster:
		target.update_display()

	# Refresh des stats à l'écran si le caster est encore le selected
	if selected_character == caster:
		# Re-sync les jauges/labels via selectCharacter (sans casser l'outline)
		_refresh_stats_display(caster.characterData)
	_refresh_explo_skill_button()


## Mise à jour des labels/jauges sans repasser par toute la logique de selectCharacter.
func _refresh_stats_display(chara: CharacterData) -> void:
	Stamina.text = "%d / %d" % [chara.current_stamina, chara.max_stamina]
	StaminaProgressBar.max_value = chara.max_stamina
	StaminaProgressBar.value = chara.current_stamina
	Guilt.text = "%d / %d" % [chara.current_stress, chara.max_stress]
	GuiltProgressBar.max_value = chara.max_stress
	GuiltProgressBar.value = chara.current_stress
	Horny.text = "%d / %d" % [chara.current_horniness, chara.max_horniness]
	LustProgressBar.max_value = chara.max_horniness
	LustProgressBar.value = chara.current_horniness
	if buff_row != null:
		buff_row.show_for(chara)


## Pose les icônes de buff dans le panneau du bas. Si la scène porte déjà un
## libellé nommé "Buffs", elles se collent derrière son texte et aucun titre
## n'est écrit ; sinon la ligne dessine son propre « Buffs : ».
func _setup_buff_row() -> void:
	var host := get_parent()
	if host == null:
		return
	var anchor := host.get_node_or_null("Buffs") as Control
	if anchor != null:
		buff_row = BuffRow.create(host,
				BuffRow.position_after(anchor) + buffs_icons_nudge,
				anchor, false)
	else:
		buff_row = BuffRow.create(host, buffs_row_position, Att, true)
