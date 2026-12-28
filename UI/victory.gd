extends Control
class_name Victory_UI
@onready var itemsContainer = $VictoryBox/HBoxContainer
@onready var continue_button = $ContinueButton
@export var item_ui_scene: PackedScene = preload("res://UI/item_ui.tscn")
## Carte d'affinité gagnée (posée par CombatManager._show_victory).
var pending_card: AffinityCard = null

func showLoot(items: Array[Equipment], gm:GameManager):
	for i in min(gm.characters.size(), $HBoxContainer.get_child_count()):
		var chara = gm.characters[i]
		for key in chara.affinity:
				chara.change_affinity(key, 5)
		var portrait_rect: TextureRect = $HBoxContainer.get_child(i).get_node("chara")
		portrait_rect.texture = chara.explorationPortrait
		portrait_rect.visible=true
	if itemsContainer == null:
		itemsContainer = $VictoryBox/HBoxContainer
		continue_button =$ContinueButton
	continue_button.pressed.connect(_on_continue_pressed)
	
	for child in itemsContainer.get_children():
		if is_instance_valid(child):
			child.queue_free()
	
	for item in items:
		if item == null:
			continue
		var item_ui = item_ui_scene.instantiate()
		item_ui.setObject(item.icon, item.name)
		# Objet seul, sans la case derrière (les coffres la gardent).
		(item_ui.get_node("boxUI") as TextureRect).texture = null
		itemsContainer.add_child(item_ui)
		_add_item_hover(item_ui.get_node("boxUI") as Control, item)
		await item_ui.animation_finished
		
		gm.add_to_inventory(item)

	# Carte d'affinité gagnée : montrée après le butin, puis mise en main.
	if pending_card != null:
		var slot := Control.new()
		slot.custom_minimum_size = CardView.SIZE * CARD_SMALL
		var view := CardView.make(pending_card, CARD_SMALL)
		# Pivot au centre dès le départ (rendu identique) : le grossissement
		# au survol part ainsi de la carte telle qu'elle est affichée.
		view.pivot_offset = CardView.SIZE * 0.5
		view.position = (CardView.SIZE * CARD_SMALL - CardView.SIZE) * 0.5
		slot.add_child(view)
		itemsContainer.add_child(slot)
		view.modulate.a = 0.0
		view.create_tween().tween_property(view, "modulate:a", 1.0, 0.3)
		# Survol suivi en _process (cf. _update_card_hover) : la carte et ses
		# enfants ignorent la souris, sinon chaque texte de la carte et le
		# décalage de l'agrandissement provoquaient des sorties en boucle.
		_set_mouse_ignore(view)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hover_cards.append({"slot": slot, "view": view, "on": false})
		gm.add_card(pending_card)
		pending_card = null



	
## Infobulle (état, effets) au survol d'un objet gagné.
var _item_tip: ItemTooltip = null

func _add_item_hover(box: Control, item: Equipment) -> void:
	if _item_tip == null:
		_item_tip = ItemTooltip.new()
		add_child(_item_tip)
	var btn := Button.new()
	btn.name = "Hover"
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_child(btn)
	btn.mouse_entered.connect(func():
		_item_tip.show_item(item, btn, btn.get_global_rect(), true))
	btn.mouse_exited.connect(_item_tip.hide_tip)


# ── Carte agrandie au survol ──────────────────────────────────────────
## Au survol, la carte elle-même grossit jusqu'à l'échelle CARD_ZOOM
## (2.33× la petite carte), centrée sur sa place et passée au premier plan,
## sans sortir de l'écran.
const CARD_SMALL := 0.45
const CARD_ZOOM := CARD_SMALL * 2.33


func _zoom_card(view: CardView, on: bool) -> void:
	if not is_instance_valid(view):
		return
	var target := CARD_ZOOM if on else CARD_SMALL
	view.z_index = 100 if on else 0
	# Pivot au centre, décalé si la carte agrandie déborderait de l'écran.
	var small := CardView.SIZE * CARD_SMALL
	var big := CardView.SIZE * target
	var origin: Vector2 = Vector2.ZERO
	var parent := view.get_parent() as CanvasItem
	if parent != null:
		origin = parent.get_global_transform_with_canvas().origin
	var screen: Vector2 = get_viewport_rect().size
	var top_left: Vector2 = origin + small * 0.5 - big * 0.5
	var shift := Vector2.ZERO
	if on:
		shift.x = clampf(top_left.x, 8.0, screen.x - big.x - 8.0) - top_left.x
		shift.y = clampf(top_left.y, 8.0, screen.y - big.y - 8.0) - top_left.y
	# pivot_offset est en pixels non mis à l'échelle de la vue.
	view.pivot_offset = CardView.SIZE * 0.5
	var pos := (small - CardView.SIZE) * 0.5 + shift
	var tw := view.create_tween().set_parallel(true)
	tw.tween_property(view, "scale", Vector2.ONE * target, 0.12)
	tw.tween_property(view, "position", pos, 0.12)


func _hide_card_zoom() -> void:
	for c in _hover_cards:
		if c.on and is_instance_valid(c.view):
			c.on = false
			_zoom_card(c.view, false)


var _hover_cards: Array = []


func _set_mouse_ignore(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in n.get_children():
		_set_mouse_ignore(ch)


## Grandit quand la souris entre dans la place de la petite carte ; reste
## grande tant qu'elle est sur la carte agrandie (zone qui ne bouge plus
## une fois l'animation finie) : plus de va-et-vient.
func _process(_delta: float) -> void:
	if _hover_cards.is_empty() or _continuing:
		return
	var mouse := get_viewport().get_mouse_position()
	for c in _hover_cards:
		var slot: Control = c.slot
		var view: Control = c.view
		if not is_instance_valid(slot) or not is_instance_valid(view):
			continue
		var inside: bool
		if c.on:
			inside = view.get_global_rect().has_point(mouse) 					or slot.get_global_rect().has_point(mouse)
		else:
			inside = slot.get_global_rect().has_point(mouse)
		if inside != c.on:
			c.on = inside
			_zoom_card(view, inside)


var _continuing: bool = false

func _on_continue_pressed() -> void:
	# Un seul passage : un second clic (ou un clic qui traverse le dialogue
	# post-combat) relançait la suite en double.
	if _continuing:
		return
	_continuing = true
	_hide_card_zoom()
	continue_button.disabled = true
	GameState.current_phase = GameStat.GamePhase.EXPLORATION

	var gm: GameManager = get_tree().root.get_node("GameManager") as GameManager
	if not gm or not gm.current_room_Ressource:
		push_error("GameManager introuvable ou current_room vide")
		return
	# La salle du combat, figée AVANT le dialogue : la suite ne doit pas
	# dépendre de ce qui a pu changer pendant qu'il s'affichait.
	var combat_room: RoomResource = gm.current_room_Ressource
	print("🏁 Victoire dans ", combat_room.room_id, " → suite : ",
			combat_room.after_combat_room_id if combat_room.after_combat_room_id != "" else "exploration")

	
	if gm.current_room_Ressource.Post_combat_scene_History != null \
			and not gm.current_room_Ressource.post_combat_history_played:
		gm.current_room_Ressource.post_combat_history_played = true
		var history = gm.current_room_Ressource.Post_combat_scene_History
		var overlay = gm.show_history_scene(history)

	
		await overlay.history_finished

	# Combat du tutoriel : pas d'exploration, on enchaîne sur la porte de la
	# salle suivante (Hall1). changedoor = true : le « retour » de cette
	# porte reste la salle d'avant le combat (l'entrée du donjon).
	var next_id: String = combat_room.after_combat_room_id
	if next_id != "":
		var next_room := gm.get_room_by_id(next_id)
		if next_room:
			gm.enter_room(next_room, true)
			return

	if gm.current_room_Ressource.exploration_scene:
		call_deferred("_enter_exploration_scene", gm)
	else:
		push_error("Pas de scene exploration définie pour cette salle")
func _enter_exploration_scene(gm: GameManager) -> void:
	gm._enter_scene_in_current_room(gm.current_room_Ressource.exploration_scene)
