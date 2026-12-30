extends Control
class_name StartMenu
@onready var button_start: Button = $CanvasLayer/background2/VBoxContainer/ButtonStart
@onready var button_load: Button = $CanvasLayer/background2/VBoxContainer/ButtonLoad
@onready var button_option: Button = $CanvasLayer/background2/VBoxContainer/Buttonoption
@onready var button_gallerie: Button = $CanvasLayer/background2/VBoxContainer/ButtonGallerie
@onready var button_glossaire: Button = $CanvasLayer/background2/VBoxContainer/ButtonGlossaire
@onready var button_didacticiel: Button =$CanvasLayer/background2/VBoxContainer/ButtonDitactitiel
@onready var button_quit: Button = $CanvasLayer/background2/VBoxContainer/Button2Quit
@onready var game_manager: GameManager = get_parent() as GameManager
@onready var options_panel: OptionsPanel = $CanvasLayer/OptionsPanel 


## Ouvert pendant une partie (engrenage de la fiche de personnage) : posé
## par-dessus la salle, qui est mise en pause ; Start devient « Resume ».
var in_game := false
var _pause_before := false
## Au-dessus des dialogues (8) et du tirage (10), sous les sauvegardes (13).
const PAUSE_LAYER := 12


func _ready():
	options_panel.hide()
	in_game = game_manager != null and game_manager.game_started
	if in_game:
		$CanvasLayer.layer = PAUSE_LAYER
		button_start.text = "Resume"
		_pause_before = GameState.Pause
		GameState.Pause = true
	
	button_start.pressed.connect(_on_start_pressed)
	button_start.animscale()
	# Grisé tant qu'aucune sauvegarde n'existe.
	button_load.pressed.connect(_on_load_pressed)
	button_load.disabled = not SaveManager.has_any_save()
	button_option.pressed.connect(_on_option_pressed)
	button_gallerie.pressed.connect(_on_gallerie_pressed)
	button_glossaire.pressed.connect(_on_glossaire_pressed)
	button_didacticiel.pressed.connect(_on_didacticiel_pressed)
	button_quit.pressed.connect(_on_quit_pressed)
	# Liens de soutien sous le logo : ouverts dans le navigateur.
	_link_button("CanvasLayer/SupportLinks/ButtonSubscribeStar", SUBSCRIBESTAR_URL)
	_link_button("CanvasLayer/SupportLinks/ButtonPatreon", PATREON_URL)
	if in_game:
		return   # la musique de la partie continue
	
	AudioManager.register_tracks(
		[preload("res://Audio/Music/Track_01.ogg"),
		 preload("res://Audio/Music/Track_02.ogg"), 
		preload("res://Audio/Music/boss01.ogg"), 
		preload("res://Audio/Music/camp01.ogg"), 
		preload("res://Audio/Music/dungeon01.ogg")],
		
		["Thème 01", "Camp 02","Boss 01","Camp01","Dungeon 01"]
	)
	AudioManager.play()
	
const SUBSCRIBESTAR_URL := "https://subscribestar.art/dastardly_devil"
const PATREON_URL := "https://www.patreon.com/darksideofzun"


func _link_button(path: String, url: String) -> void:
	var b := get_node_or_null(path) as Button
	if b == null:
		return
	b.tooltip_text = url
	b.pressed.connect(func(): OS.shell_open(url))


func _unhandled_input(event: InputEvent) -> void:
	if in_game and event.is_action_pressed("ui_cancel") and not options_panel.visible:
		get_viewport().set_input_as_handled()
		resume()


## Referme le menu de pause et rend la main à la partie.
func resume() -> void:
	GameState.Pause = _pause_before
	if game_manager and game_manager.start_menu == self:
		game_manager.start_menu = null
	queue_free()


func _on_start_pressed():
	if in_game:
		resume()
		return
	if game_manager:
		game_manager.start_game()
	# get_tree().change_scene_to_file("res://Scenes/Game.tscn")


func _on_load_pressed():
	if game_manager:
		game_manager.open_load_menu()


func _on_option_pressed():
	
	options_panel.refresh()
	options_panel.show()
	# open_options_menu()


func _on_gallerie_pressed():
	print("Gallerie")


func _on_glossaire_pressed():
	print("Glossaire")


func _on_didacticiel_pressed():
	print("Didacticiel")


func _on_quit_pressed():
	get_tree().quit()
