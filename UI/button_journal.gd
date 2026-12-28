extends Button
class_name ButtonJournal

@export var normal_color: Color = Color.WHITE
@export var hover_color: Color = Color(0.74,0.6,0.48)

## Conteneur des boutons qui glissent depuis le journal (Save, Quit).
@onready var slide_panel: Control = $VBoxContainer

@export var normal_scale: Vector2 = Vector2.ONE
@export var hover_scale: Vector2 = Vector2(1.2, 1.2)
@export var centered : bool = true

## Position repliée (hors écran, à gauche) et dépliée du panneau.
@export var hidden_position: Vector2 = Vector2(-160, 113)
@export var shown_position: Vector2 = Vector2(0, 113)

@export_group("Pendant les dialogues")
## Zone du coin haut-gauche qui fait redescendre le journal au survol.
@export var reveal_zone: Rect2 = Rect2(0, 0, 170, 150)
## Hauteur dont il remonte pour sortir de l'écran, et durée du trajet.
@export var retract_offset: float = 200.0
@export var retract_time: float = 0.25

## Groupe des interfaces de dialogue (DialogueManager, AnonDialogue).
const DIALOGUE_GROUP := "dialogue_ui"

## 0 = en place, 1 = rentré en haut de l'écran.
var _retract: float = 0.0
var _home_y: float = 0.0
## Rappelé avec Échap : reste affiché jusqu'au prochain Échap ou à la fin
## du dialogue.
var _pinned: bool = false

var gm: GameManager
var _hide_timer: SceneTreeTimer = null
## Bloque les infobulles et survols derrière un dialogue.
var _shield: DialogueShield = null

func _ready():
	gm = get_tree().root.get_node_or_null("GameManager") as GameManager
	add_to_group("journal")
	_shield = DialogueShield.install(self)
	_home_y = position.y
	if centered:
		pivot_offset = size / 2
	self_modulate = normal_color
	scale = normal_scale
	if disabled:
		modulate.a = 0.0

	slide_panel.position = hidden_position

	connect("mouse_entered", Callable(self, "_on_mouse_entered"))
	connect("mouse_exited", Callable(self, "_on_mouse_exited"))

	# Chaque bouton du panneau garde celui-ci ouvert tant qu'il est survolé,
	# sinon le panneau se replierait dès que la souris quitte le journal.
	for child in slide_panel.get_children():
		if child is Control:
			child.mouse_entered.connect(_on_child_mouse_entered)
			child.mouse_exited.connect(_on_child_mouse_exited)


func _process(delta: float) -> void:
	_update_retract(delta)
	# Le journal vit sur SaveLayer (au-dessus de toutes les UI de jeu) : il doit
	# donc se masquer explicitement sur le menu principal, qui a son propre Quit.
	var should_show: bool = gm != null and gm.game_started
	if visible == should_show:
		return
	visible = should_show
	if not should_show:
		_cancel_hide()
		scale = normal_scale
		slide_panel.position = hidden_position


## Pendant un dialogue, le journal remonte hors de l'écran ; il redescend si
## la souris passe dans son coin, ou avec Échap.
func _update_retract(delta: float) -> void:
	var talking := _dialogue_open()
	_shield.set_active(talking)
	if not talking:
		_pinned = false
	var hide_it := talking and not _pinned and not _in_use()
	_retract = move_toward(_retract, 1.0 if hide_it else 0.0, delta / maxf(retract_time, 0.01))
	position.y = _home_y - retract_offset * ease(_retract, -2.0)


func _dialogue_open() -> bool:
	for n in get_tree().get_nodes_in_group(DIALOGUE_GROUP):
		if n is CanvasItem and (n as CanvasItem).is_visible_in_tree():
			return true
	return false


## Souris dans le coin, panneau Save / Quit déplié ou menu de sauvegarde ouvert.
func _in_use() -> bool:
	return reveal_zone.has_point(get_viewport().get_mouse_position()) \
			or slide_panel.position.x > hidden_position.x + 1.0 \
			or _save_menu_open()


func _save_menu_open() -> bool:
	return gm != null and gm.save_menu != null and gm.save_menu.visible


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel") and _dialogue_open():
		_pinned = not _pinned
		get_viewport().set_input_as_handled()


## Vrai si un clic à cet endroit vise le journal (ou le menu de sauvegarde
## ouvert par lui) : il ne doit pas faire avancer le dialogue en dessous.
func catches_click(at: Vector2) -> bool:
	if not visible:
		return false
	if _save_menu_open():
		return true
	if _retract < 1.0 and reveal_zone.has_point(at):
		return true
	return slide_panel.position.x > hidden_position.x + 1.0 \
			and slide_panel.get_global_rect().grow(10.0).has_point(at)


static func click_is_for_journal(node: Node, event: InputEvent) -> bool:
	if not (event is InputEventMouseButton):
		return false
	var journal := node.get_tree().get_first_node_in_group("journal") as ButtonJournal
	return journal != null and journal.catches_click((event as InputEventMouseButton).position)


func _on_mouse_entered():
	if disabled:
		return
	_cancel_hide()
	var tween = create_tween()
	tween.tween_property(self, "scale", hover_scale, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(slide_panel, "position", shown_position, 0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _on_mouse_exited():
	if disabled:
		return
	_schedule_hide()

func _on_child_mouse_entered():
	_cancel_hide()

func _on_child_mouse_exited():
	_schedule_hide()

func _schedule_hide():
	_hide_timer = get_tree().create_timer(0.15)
	_hide_timer.timeout.connect(_do_hide)

func _cancel_hide():
	_hide_timer = null

func _do_hide():
	if _hide_timer == null:
		return
	_hide_timer = null
	var tween = create_tween()
	tween.tween_property(self, "scale", normal_scale, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(slide_panel, "position", hidden_position, 0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
