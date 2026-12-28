extends Node
class_name GameStat

enum GamePhase { EXPLORATION, COMBAT, CAMP,PEEK, DOOR }
var current_phase: GamePhase = GamePhase.EXPLORATION
var Pause:bool = false
var saveRunning :bool = false


## Pas de contour blanc de focus quand on clique un bouton : thème du projet
## (Projet > Paramètres > GUI > Thème > Custom). Filet de sécurité si le
## réglage a sauté : on l'applique à la fenêtre principale.
const NO_FOCUS_THEME := "res://UI/theme/no_focus_theme.tres"

func _ready() -> void:
	var root := get_tree().root
	if root.theme == null and ProjectSettings.get_setting("gui/theme/custom", "") == "":
		root.theme = load(NO_FOCUS_THEME)
