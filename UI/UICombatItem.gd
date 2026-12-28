extends Sprite2D
@onready var button= $Button
@export var normal_color: Color = Color.WHITE
@export var hover_color: Color = Color.BISQUE

@export var hover_scale: Vector2 = Vector2(1.2, 1.2)
var normal_scale: Vector2 
var equipement : Equipment = null
@onready var label = $RichTextLabel

## Clic droit > « Remove item » sur un objet équipé. Seules les scènes qui
## le connectent (exploration, porte, campement, combat) permettent de
## déséquiper.
signal unequip_requested(item: Equipment)

var _menu: PopupMenu = null

## Infobulle de l'objet, à DROITE de la case pour ne pas la recouvrir.
var _tip: ItemTooltip = null
## Demi-côté du cadre de la case (~112 px, centré sur 0), repère local.
const HALF_BOX := 56.0


const ITEM_BOX := preload("res://UI/UI boxes/UI_combat_itembox.png")


func _ready():
	_ensure_box()
	# Le cadre (TextureRect) est parfois placé APRÈS le bouton dans la scène
	# (case de droite en exploration) : il captait la souris, le clic droit
	# n'arrivait jamais au bouton. Seul le bouton reçoit la souris.
	for child in get_children():
		if child is Control and child != button:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.connect("mouse_entered", over)
	button.connect("mouse_exited",exit)
	normal_scale= scale
	
	
	button.gui_input.connect(_on_button_input)

	# L'ancienne bulle de la scène n'est plus utilisée (cf. ItemTooltip).
	label.visible = false
	_tip = ItemTooltip.new()
	add_child(_tip)


func _on_button_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed
			and event.button_index == MOUSE_BUTTON_RIGHT):
		return
	if equipement == null or unequip_requested.get_connections().is_empty():
		return
	button.accept_event()
	_open_menu()


## Petit menu contextuel à la souris.
func _open_menu() -> void:
	if _menu == null:
		_menu = PopupMenu.new()
		_menu.add_item("Remove item", 0)
		_menu.add_theme_font_override("font", CardView.BODY_FONT)
		_menu.add_theme_font_size_override("font_size", 22)
		_menu.id_pressed.connect(func(_id: int):
			if equipement != null:
				emit_signal("unequip_requested", equipement))
		add_child(_menu)
	var mouse := Vector2i(get_viewport().get_mouse_position())
	_menu.popup(Rect2i(mouse, Vector2i.ZERO))


## Le cadre doit rester visible, vide ou non. En combat il était la texture
## du Sprite lui-même : l'icône de l'objet l'écrasait, et remove_item()
## l'effaçait. On le déplace dans un enfant dessiné derrière, la texture du
## Sprite ne porte plus que l'icône. L'exploration a déjà son cadre en
## enfant (TextureRect) : rien à faire.
func _ensure_box() -> void:
	for child in get_children():
		if child is TextureRect and child.texture == ITEM_BOX:
			return
	var box := Sprite2D.new()
	box.name = "Box"
	box.texture = ITEM_BOX
	box.show_behind_parent = true
	add_child(box)
	move_child(box, 0)
	if texture == ITEM_BOX:
		texture = null


func assigne_item(item:Equipment):
	
	equipement = item
	texture= equipement.icon
	# Équipé alors que la souris est déjà sur la case : mouse_entered ne se
	# redéclenchera pas, on affiche l'infobulle tout de suite.
	if button != null and button.is_hovered():
		over()
func remove_item():
	equipement = null
	texture=null
	if _tip != null:
		_tip.hide_tip()
func over():
	if equipement == null:
		return
	var xf := get_global_transform_with_canvas()
	var area := Rect2(xf.origin, Vector2.ZERO).grow(HALF_BOX * xf.get_scale().x)
	_tip.show_item(equipement, button, area, false,
			"" if unequip_requested.get_connections().is_empty() else "Right-click: remove")
	var tween = create_tween()
	tween.tween_property(self, "self_modulate", hover_color, 0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func exit():
	_tip.hide_tip()
	var tween = create_tween()
	tween.tween_property(self, "self_modulate", normal_color, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
