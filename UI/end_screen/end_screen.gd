extends Control
class_name EndScreen
## Écran de fin du prototype : des pages de texte sur l'image de fond, un clic
## passe à la suivante, puis le logo du jeu et le bouton de retour au menu.
## Pour changer un texte ou ajouter une page : les Label sous « Pages ».

signal back_to_menu

const FADE := 0.6
## Un clic n'est pris en compte qu'une fois la page affichée : les clics
## donnés pendant la cinématique ne font pas sauter de texte.
const CLICK_DELAY := 0.8

@onready var background: TextureRect = $Background
@onready var pages: Array = $Pages.get_children()
@onready var next_hint: TextureRect = $Next
@onready var logo: Control = $Logo
@onready var menu_button: Button = $BackToMenu

var _index := -1
var _busy := true


func _ready() -> void:
	menu_button.pressed.connect(_on_menu_pressed)
	var pulse := create_tween().set_loops()
	pulse.tween_property(next_hint, "self_modulate:a", 0.25, 0.7)
	pulse.tween_property(next_hint, "self_modulate:a", 0.9, 0.7)
	background.modulate.a = 0.0
	create_tween().tween_property(background, "modulate:a", 1.0, 1.0)
	_advance()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_advance_if_ready()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		_advance_if_ready()


func _advance_if_ready() -> void:
	if not _busy:
		_advance()


func _advance() -> void:
	_busy = true
	next_hint.visible = false
	if _index >= 0:
		await _fade(pages[_index], false)
	_index += 1
	if _index >= pages.size():
		_show_logo()   # dernier écran : seul le bouton répond, _busy reste vrai
		return
	_fade(pages[_index], true)
	await get_tree().create_timer(CLICK_DELAY).timeout
	next_hint.visible = true
	_busy = false


func _show_logo() -> void:
	create_tween().tween_property(background, "modulate:a", 0.0, FADE)
	_fade(logo, true)
	await _fade(menu_button, true)


func _fade(node: CanvasItem, on: bool) -> void:
	if on:
		node.modulate.a = 0.0
		node.visible = true
	var tween := create_tween()
	tween.tween_property(node, "modulate:a", 1.0 if on else 0.0, FADE if on else FADE * 0.5)
	await tween.finished
	if not on:
		node.visible = false


func _on_menu_pressed() -> void:
	menu_button.disabled = true
	back_to_menu.emit()
