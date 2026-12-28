extends TextureRect

var chara :CharacterData
@onready var button =$Button
## Nœud qui sait sélectionner un personnage : le menu d'inventaire
## (InvetoryUI.gd) ou le camp (campement.gd). Cherché en remontant l'arbre,
## la profondeur n'étant pas la même dans les deux scènes.
@onready var inventory: Node = _find_selector()
@export var normal_color: Color = Color.WHITE
@export var hover_color: Color = Color.BISQUE

@export var hover_scale: Vector2 = Vector2(1.2, 1.2)
@onready var thetexture = $chara
@onready var AffinityCrystals = [
	$AffinityCrystalBack1,
	$AffinityCrystalBack2,
	$AffinityCrystalBack3,
]
@onready var progressBar = $LustProgressBar3
var normal_scale: Vector2 

func _ready():
	button.connect("button_down",select_Chara)
	button.connect("mouse_entered", over)
	button.connect("mouse_exited",exit)
	normal_scale = thetexture.scale
#	thetexture.pivot_offset = thetexture.size / 2
func _find_selector() -> Node:
	var n := get_parent()
	while n != null:
		if n.has_method("select_character"):
			return n
		n = n.get_parent()
	return null


func  select_Chara():
	if inventory == null or chara == null:
		return
	inventory.select_character(chara)
## `talked` : le premier dialogue de camp a eu lieu. Sans lui la jauge monte,
## mais aucun cristal ne s'allume (le premier l'exige, les suivants viennent
## après lui).
func set_chara(character:CharacterData, affinity: int, talked: bool):
	chara=character
	thetexture.texture=character.explorationPortrait
	#thetexture.position = Vector2(-12.0,29.0)
	#print(character.Charaname+ " is updated")
	progressBar.max_value = CharacterData.AFFINITY_MAX
	progressBar.value=affinity
	update_affinity_crystals(affinity if talked else 0, AffinityCrystals)
	
func update_affinity_crystals(affinity: int, crystals: Array):
	var count := 0

	for step in CharacterData.AFFINITY_STEPS:
		if affinity >= step:
			count += 1

	# Activer/désactiver automatiquement
	for i in range(crystals.size()):
		var crystal = crystals[i]
		for child in crystal.get_children():
			child.visible = i < count
	
func over():
		
	var tween = create_tween()
	tween.tween_property( thetexture, "scale", hover_scale, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property( thetexture, "self_modulate", hover_color, 0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	
	
func exit():
	
	
	var tween = create_tween()
	tween.tween_property( thetexture, "scale", normal_scale, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property( thetexture, "self_modulate", normal_color, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
