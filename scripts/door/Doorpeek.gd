extends Button
@onready var peektext       : TextureRect = $peek_texture
@onready var peekscene                    = $"../SubViewportContainer"
@onready var doorbutton                   = $"../Door"
@onready var pose2                        = $"../pose2"
var big_size   = Vector2(1.0, 1.0)
var startsize  = Vector2(.8, 0.8)
var current_tween: Tween = null
@onready var sub_viewport   = $"../SubViewportContainer/SubViewport"
@onready var ExitPeekButton = $"../ExitPeek"


func _ready() -> void:
	var empty := StyleBoxEmpty.new()
	add_theme_stylebox_override("focus", empty)


func _on_mouse_entered() -> void:
	peektext.scale = startsize
	peektext.set_pivot_offset(peektext.size / 2)
	if current_tween:
		current_tween.kill()
	current_tween = create_tween()
	current_tween.tween_property(peektext, "scale", big_size, 0.2)


func _on_mouse_exited() -> void:
	peektext.scale = big_size
	peektext.set_pivot_offset(peektext.size / 2)
	if current_tween:
		current_tween.kill()
	current_tween = create_tween()
	current_tween.tween_property(peektext, "scale", startsize, 0.2)


var _opening: bool = false


func _on_button_down() -> void:
	# Porte verrouillée : on regarde quand même par la serrure, mais on ne
	# voit rien (cf. Door.startpeeking / peek.set_blind).
	if _opening:
		return
	_opening = true
	disabled = true

	# Le personnage s'avance d'abord vers la porte ; la vue de peek, qui
	# recouvre tout l'ecran, n'apparait qu'une fois le glissement termine.
	await doorbutton.on_peek_enter()

	# Réactive le process avant d'afficher
	sub_viewport.process_mode = Node.PROCESS_MODE_INHERIT

	peekscene.visible   = true
	doorbutton.position = pose2.position
	doorbutton.peeking  = true
	doorbutton.startpeeking()
	ExitPeekButton.visible = true
	doorbutton.show_peek_tuto()

	_opening = false
	disabled = false
