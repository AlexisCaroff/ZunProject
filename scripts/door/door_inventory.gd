extends Control
class_name DoorInventory
# ════════════════════════════════════════════════════════════════════
#  SAC D'ÉQUIPE — panneau de la scène porte
# ════════════════════════════════════════════════════════════════════
#  Affiche gm.inventory (le sac partagé par tout le groupe) dans le coin
#  bas-droit, en alternance avec la carte du donjon. Le ré-équipement passe
#  toujours par InventoryUI (menu_Characters.tscn) — en revanche les
#  potions se boivent directement d'ici : cliquer dessus ouvre le popup de
#  confirmation et la potion part au personnage sélectionné devant la porte.
#
#  La grille et la colonne de compteurs sont construites par code et se
#  dimensionnent sur le rectangle du panneau : la même scène sert en
#  exploration, devant une porte et en combat sans réglage par scène.
# ════════════════════════════════════════════════════════════════════

const EMPTY_SLOT_TEX := preload("res://UI/UI inventory/UI_inventory_pack_frame.png")
const MONEY_TEX      := preload("res://UI/UI boxes/UI_crystal.png")
const PRISONER_TEX   := preload("res://UI/UI boxes/UI_prisoner.png")

@export var columns: int = 5
@export var rows: int = 3
## Taille MAXIMALE d'une case : elle est réduite si le panneau est trop
## étroit pour loger à la fois la grille et les compteurs.
@export var cell_size: Vector2 = Vector2(84, 84)
@export var cell_separation: int = 6
## Permet de boire les potions depuis ce panneau.
@export var potions_usable: bool = true
## Cliquer un objet d'équipement l'équipe sur le personnage sélectionné
## (exploration, porte). Désactivé en combat.
@export var equip_enabled: bool = true

@export_group("Compteurs")
## Colonne argent / prisonniers, à droite de la grille.
@export var show_counters: bool = true
@export var counter_width: float = 112.0
@export var counter_icon_size: float = 46.0
@export var counter_font_size: int = 26
@export_group("")

@onready var grid: GridContainer = $Grid
@onready var tooltip: Label = $Tooltip

var _cells: Array[TextureRect] = []
## Mode Assessment (campement) : les objets inconnus sont mis en évidence.
var assess_scan := false
var _money_label: Label = null
var _prisoner_label: Label = null

## Rendu par la scène hôte (Door) : à qui profite la potion.
var _target_provider: Callable = Callable()
var _popup: PotionConfirmPopup = null
## Infobulle de la case survolée (nom, état, effets).
var _item_tip: ItemTooltip = null
var _hovered: int = -1
var _using_potion: bool = false

## Émis après qu'une potion a été bue, pour que la porte rafraîchisse ses jauges.
signal potion_used(potion: Potion, target: CharacterData)
## Un objet vient d'être équipé depuis ce sac : la fiche doit se redessiner.
signal item_equipped(item: Equipment, target: CharacterData)


## La scène porte déclare ici comment trouver le personnage sélectionné :
##     inventory_panel.set_target_provider(func(): return selected_character)
func set_target_provider(provider: Callable) -> void:
	_target_provider = provider


func _ready() -> void:
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", cell_separation)
	grid.add_theme_constant_override("v_separation", cell_separation)
	_layout()
	_build_cells()
	if show_counters:
		_build_counters()
	if tooltip:
		tooltip.text = ""


## Répartit la largeur du panneau entre la grille et la colonne de
## compteurs, et rétrécit les cases si besoin. Sans ça, une grille réglée
## pour un panneau large déborde du cadre dans un panneau plus étroit.
func _layout() -> void:
	var pad := 18.0
	var reserved: float = counter_width if show_counters else 0.0
	var avail: float = size.x - pad * 2.0 - reserved
	var cols: int = max(1, columns)
	var cell: float = min(cell_size.x,
			(avail - cell_separation * (cols - 1)) / float(cols))
	cell = max(24.0, cell)
	cell_size = Vector2(cell, cell)

	var grid_w: float = cell * cols + cell_separation * (cols - 1)
	var grid_h: float = cell * max(1, rows) + cell_separation * (max(1, rows) - 1)
	# Grille + colonne de compteurs centrées ensemble dans le panneau (au lieu
	# d'être calées à gauche, ce qui laissait un vide à droite).
	var block_w: float = grid_w + ((14.0 + reserved) if show_counters else 0.0)
	var left: float = max(pad, (size.x - block_w) * 0.5)
	grid.set_anchors_preset(Control.PRESET_TOP_LEFT)
	grid.offset_left = left
	grid.offset_top = max(10.0, (size.y - grid_h) * 0.5 - 12.0)
	grid.offset_right = grid.offset_left + grid_w
	grid.offset_bottom = grid.offset_top + grid_h

	if tooltip:
		tooltip.set_anchors_preset(Control.PRESET_TOP_LEFT)
		tooltip.offset_left = left
		tooltip.offset_top = grid.offset_bottom + 4.0
		tooltip.offset_right = left + block_w
		tooltip.offset_bottom = tooltip.offset_top + 30.0


## Colonne à droite de la grille : une pastille par ressource, avec son
## nombre. Les valeurs viennent du GameManager et se rafraîchissent sur
## son signal resources_changed.
func _build_counters() -> void:
	var old := get_node_or_null("Counters")
	if old:
		old.free()

	var col := VBoxContainer.new()
	col.name = "Counters"
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 14)
	add_child(col)
	col.set_anchors_preset(Control.PRESET_TOP_LEFT)
	col.offset_left = grid.offset_right + 14.0
	col.offset_right = col.offset_left + counter_width
	col.offset_top = grid.offset_top + 6.0
	col.offset_bottom = grid.offset_bottom

	_money_label = _make_counter_row(col, MONEY_TEX, "Crystals")
	_prisoner_label = _make_counter_row(col, PRISONER_TEX, "Prisoners")

	var gm := get_tree().root.get_node_or_null("GameManager") as GameManager
	if gm != null:
		if not gm.resources_changed.is_connected(_on_resources_changed):
			gm.resources_changed.connect(_on_resources_changed)
		_on_resources_changed(gm.money, gm.prisoners)


func _make_counter_row(parent: Control, tex: Texture2D, tip: String) -> Label:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)

	var icon := TextureRect.new()
	icon.texture = tex
	icon.custom_minimum_size = Vector2(counter_icon_size, counter_icon_size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.tooltip_text = tip
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)

	var value := Label.new()
	value.text = "0"
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.add_theme_font_size_override("font_size", counter_font_size)
	value.add_theme_color_override("font_color", Color(0.95, 0.90, 0.75))
	value.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	value.add_theme_constant_override("outline_size", 6)
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(value)
	return value


func _on_resources_changed(money: int, prisoners: int) -> void:
	if is_instance_valid(_money_label):
		_money_label.text = str(money)
	if is_instance_valid(_prisoner_label):
		_prisoner_label.text = str(prisoners)


## Relit les compteurs directement sur le GameManager, et rattrape au
## passage un branchement de signal qui n'aurait pas pu se faire.
func _refresh_counters() -> void:
	if not show_counters:
		return
	var gm := get_tree().root.get_node_or_null("GameManager") as GameManager
	if gm == null:
		return
	if not gm.resources_changed.is_connected(_on_resources_changed):
		gm.resources_changed.connect(_on_resources_changed)
	_on_resources_changed(gm.money, gm.prisoners)


func _build_cells() -> void:
	for child in grid.get_children():
		child.queue_free()
	_cells.clear()

	for i in columns * rows:
		var cell := TextureRect.new()
		cell.custom_minimum_size = cell_size
		cell.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cell.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cell.texture = EMPTY_SLOT_TEX
		cell.mouse_filter = Control.MOUSE_FILTER_PASS

		# L'icône de l'objet se superpose au cadre vide plutôt que de le
		# remplacer : le cadre reste visible sous chaque item.
		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(icon)

		# Le compteur couvre toute la case et se cale en bas à droite. Ancré
		# sur le coin (PRESET_BOTTOM_RIGHT), le Label débordait de sa case et
		# le nombre semblait appartenir à la case voisine.
		var count := Label.new()
		count.name = "Count"
		count.set_anchors_preset(Control.PRESET_FULL_RECT)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		count.add_theme_font_size_override("font_size", 20)
		count.add_theme_color_override("font_color", Color(0.95, 0.90, 0.75))
		count.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		count.add_theme_constant_override("outline_size", 6)
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(count)

		# Bouton transparent par-dessus la case : c'est lui qui capte le clic
		# sur une potion. Il laisse passer le survol pour le tooltip.
		var btn := Button.new()
		btn.name = "Btn"
		btn.flat = true
		btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_cell_pressed.bind(i))
		# Clic droit : jeter l'objet (confirmation).
		btn.gui_input.connect(_on_cell_gui_input.bind(i))
		# Le bouton recouvre la case : c'est lui qui reçoit le survol.
		btn.mouse_entered.connect(_on_cell_hovered.bind(i))
		btn.mouse_exited.connect(_on_cell_unhovered)
		cell.add_child(btn)

		cell.mouse_entered.connect(_on_cell_hovered.bind(i))
		cell.mouse_exited.connect(_on_cell_unhovered)
		grid.add_child(cell)
		_cells.append(cell)


## Remplit la grille depuis le sac d'équipe. Les cases en trop restent vides.
func refresh(items: Array[Equipment]) -> void:
	# Filet de sécurité : si le GameManager n'était pas encore dans l'arbre
	# quand les compteurs ont été construits, le signal n'a pas pu être
	# branché. Les relire ici garantit des nombres justes à chaque ouverture.
	_refresh_counters()
	if _cells.is_empty():
		return
	for i in _cells.size():
		var cell := _cells[i]
		var icon := cell.get_node("Icon") as TextureRect
		var count := cell.get_node("Count") as Label
		var it: Equipment = items[i] if i < items.size() else null
		if it != null:
			icon.texture = it.icon
			count.text = str(it.number) if it.number > 1 else ""
		else:
			icon.texture = null
			count.text = ""
		# Inconnu (?) / sûr (doré) / corrompu (rose), cf. ItemIdentity.
		ItemIdentity.decorate(cell, it, Rect2(Vector2.ZERO, cell.custom_minimum_size),
				null, assess_scan)

	# Le contenu a changé sous la souris (objet équipé, bu, examiné…).
	if _hovered >= 0 and _item_tip != null and _item_tip.is_shown():
		_on_cell_hovered(_hovered)

	if items.size() > _cells.size():
		push_warning("DoorInventory : %d objets pour %d cases — les derniers ne sont pas affichés."
				% [items.size(), _cells.size()])


## Active / coupe la mise en évidence des objets que l'Assessment examinera.
func set_assess_scan(on: bool) -> void:
	assess_scan = on
	refresh(_current_items())


func _current_items() -> Array[Equipment]:
	var gm := get_tree().root.get_node_or_null("GameManager") as GameManager
	return gm.inventory if gm != null else [] as Array[Equipment]


func _on_cell_hovered(index: int) -> void:
	var items := _current_items()
	if index >= items.size() or items[index] == null:
		_on_cell_unhovered()
		return
	if tooltip != null:
		tooltip.text = ""
	_hovered = index
	var it := items[index]
	var hint := "Right-click: discard"
	if it is Potion:
		if potions_usable:
			hint = "Click: drink  -  " + hint
	elif equip_enabled:
		hint = "Click: equip  -  " + hint
	if _item_tip == null:
		_item_tip = ItemTooltip.new()
		add_child(_item_tip)
	var cell := _cells[index]
	var area: Rect2 = cell.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, cell.size)
	_item_tip.show_item(it, cell.get_node("Btn") as Button, area, true, hint)


func _on_cell_unhovered() -> void:
	_hovered = -1
	if tooltip:
		tooltip.text = ""
	if _item_tip != null:
		_item_tip.hide_tip()


# ════════════════════════════════════════════════════════════════════
#  JETER
# ════════════════════════════════════════════════════════════════════

func _on_cell_gui_input(event: InputEvent, index: int) -> void:
	if not (event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_RIGHT):
		return
	var items := _current_items()
	if index >= items.size() or items[index] == null or _using_potion:
		return
	var item: Equipment = items[index]
	if is_instance_valid(_popup):
		_popup.queue_free()
		_popup = null
	var anchor: Vector2 = _cells[index].global_position + Vector2(cell_size.x * 0.5, 0)
	_popup = PotionConfirmPopup.open_discard(get_tree().current_scene, item, anchor, self)
	_popup.confirmed.connect(func(): _discard(item))


func _discard(item: Equipment) -> void:
	var gm := get_tree().root.get_node_or_null("GameManager") as GameManager
	if gm == null:
		return
	gm.discard_from_inventory(item)
	refresh(gm.inventory)


# ════════════════════════════════════════════════════════════════════
#  POTIONS
# ════════════════════════════════════════════════════════════════════

func _on_cell_pressed(index: int) -> void:
	var items := _current_items()
	if index >= items.size() or items[index] == null:
		return
	if not (items[index] is Potion):
		if equip_enabled:
			_equip(items[index])
		return
	if not potions_usable or _using_potion:
		return
	var potion := items[index] as Potion

	if is_instance_valid(_popup):
		_popup.queue_free()
		_popup = null

	var target := _selected_target()
	var can_use := true
	var reason := ""
	if target == null:
		can_use = false
		reason = "No character selected."
	elif not potion.is_usable(false):
		can_use = false
		reason = "Only during combat."

	var anchor: Vector2 = _cells[index].global_position + Vector2(cell_size.x * 0.5, 0)
	var target_name := target.Name if target != null and target.Name != "" else "this character"

	# Le popup est posé sur la scène courante (et non sur ce panneau, qui
	# n'occupe qu'un coin de l'écran) pour rester centré et cliquable.
	_popup = PotionConfirmPopup.open(
		get_tree().current_scene, potion, target_name, anchor, can_use, reason, self)
	_popup.confirmed.connect(func(): _use_potion(potion))


# ════════════════════════════════════════════════════════════════════
#  ÉQUIPEMENT
# ════════════════════════════════════════════════════════════════════

## Même règle que le menu personnage (InvetoryUI.try_equip_on_character) :
## deux objets au plus, une potion ne s'équipe pas.
const MAX_EQUIPPED := 2


func _equip(item: Equipment) -> void:
	var target := _selected_target()
	if target == null:
		_flash_tooltip("No character selected.")
		return
	if target.equipped_items.size() >= MAX_EQUIPPED:
		_flash_tooltip("%s already carries two items." % target.Name)
		return

	var gm := get_tree().root.get_node_or_null("GameManager") as GameManager
	if gm != null:
		var idx := gm.inventory.find(item)
		if idx >= 0:
			gm.inventory.remove_at(idx)
	target.equipped_items.append(item)
	recompute_stats(target)
	if gm != null:
		refresh(gm.inventory)
	_flash_tooltip("%s equipped %s." % [target.Name, item.name])
	emit_signal("item_equipped", item, target)


## Stats d'une CharacterData = base + objets + buffs. Même calcul que le menu
## personnage (InvetoryUI.select_character), pour qu'un objet équipé d'ici
## compte immédiatement.
static func recompute_stats(chara: CharacterData) -> void:
	chara.recompute_stats()


func _flash_tooltip(text: String) -> void:
	if tooltip != null:
		tooltip.text = text


func _use_potion(potion: Potion) -> void:
	if _using_potion or potion == null:
		return
	var target := _selected_target()
	if target == null or not potion.is_usable(false):
		return

	_using_potion = true
	AudioManager.play_sfx("potion")
	potion.apply_to_data(target)

	var gm := get_tree().root.get_node_or_null("GameManager") as GameManager
	if gm != null:
		gm.remove_from_inventory(potion, 1)
		refresh(gm.inventory)

	_using_potion = false
	emit_signal("potion_used", potion, target)


func _selected_target() -> CharacterData:
	if _target_provider.is_valid():
		var t = _target_provider.call()
		if t is CharacterData:
			return t
	return null


# ════════════════════════════════════════════════════════════════════
#  FABRIQUE — panneau construit par code
# ════════════════════════════════════════════════════════════════════
#  L'exploration et la porte ont leur panneau posé dans la scène. Le
#  combat, lui, existe en quatre scènes (normale + trois boss) : plutôt
#  que d'ajouter les mêmes nœuds quatre fois à la main, ui_combat.gd
#  appelle cette fabrique. Un seul endroit à corriger.
#
#  Les enfants sont créés AVANT l'entrée dans l'arbre : les @onready
#  $Grid et $Tooltip doivent déjà exister quand _ready() se déclenche.
# ════════════════════════════════════════════════════════════════════

static func create_panel(rect: Rect2, bg_tex: Texture2D = null) -> DoorInventory:
	var panel := DoorInventory.new()
	panel.name = "InventoryPanel"
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.offset_left = rect.position.x
	panel.offset_top = rect.position.y
	panel.offset_right = rect.position.x + rect.size.x
	panel.offset_bottom = rect.position.y + rect.size.y
	panel.custom_minimum_size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_PASS

	if bg_tex != null:
		var bg := TextureRect.new()
		bg.name = "Bg"
		bg.texture = bg_tex
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.set_anchors_preset(Control.PRESET_TOP_LEFT)
		bg.offset_left = -10.0
		bg.offset_top = -8.0
		bg.offset_right = rect.size.x + 10.0
		bg.offset_bottom = rect.size.y + 6.0
		panel.add_child(bg)

	var g := GridContainer.new()
	g.name = "Grid"
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(g)

	var tip := Label.new()
	tip.name = "Tooltip"
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_size_override("font_size", 20)
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(tip)

	return panel
