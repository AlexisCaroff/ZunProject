extends Node2D
class_name CharaExplo

# --- Données d'affichage

@export var dead_portrait_texture: Texture2D
@export var initiative_icon: Texture2D
var portrait_path: String = ""
var dead_portrait_path: String = ""
var initiative_icon_path: String = ""

@onready var sprite = $pivot/HerosTexture1
## Flèche affichée au-dessus de la tête quand ce personnage est une cible
## d'échange valide (mode déplacement).
@onready var arrow: Sprite2D = $Arrow

@onready var buff_bar = $HBoxContainer
var hp_Jauge

var hornyJauge
var LustProgressBar

const healEffectScene := preload("res://actions/damageEffect/HealVFX.tscn")
const BUFF_UI := preload("res://UI/buffUi.tscn")
# --- Infos de base
@export var Charaname: String = "name"
@export var IsDemon: bool = false



var CharaPosition :ExplorationPosition
var characterData : CharacterData
var exploPortrait : ExploPortrait

func _ready() -> void:
	#print("chara ready")
	# Permet à l'inventaire (menu perso) de retrouver la silhouette d'un
	# personnage pour jouer le VFX de soin quand il boit une potion.
	add_to_group("chara_explo")
	var mat := ShaderMaterial.new()
	mat.shader = load("res://characters/character_outline.gdshader")
	sprite.material = mat
	(sprite.material as ShaderMaterial).set_shader_parameter("enabled", false)
	arrow.visible = false
	# Taille des personnages (cf. CharaSize) : image et flèche.
	var foot := CharaSize.foot_y(sprite.get_parent(), sprite)
	CharaSize.shrink_images(sprite.get_parent(), sprite)
	CharaSize.move_arrow(arrow, CharaSize.shrink_point(arrow.position, foot) - arrow.position)

# Appelée après instanciation, pour charger les données du GameStat
func load_chara() -> void:
	Charaname = characterData.Charaname
	sprite.texture =characterData.portrait_texture

	# Les icônes de buff ne sont PAS posées ici. À cet instant buff_bar
	# désigne encore la HBoxContainer locale de la scène, au-dessus de la
	# tête ; ExplorationPosition._bind_occupant la remplace ensuite par
	# celle du slot puis appelle update_display(), qui la remplit. Remplir
	# les deux affichait chaque buff en double.


func update_display() -> void:
	sprite.texture = characterData.portrait_texture

	hp_Jauge.max_value = characterData.max_stamina
	hp_Jauge.value = characterData.current_stamina
	LustProgressBar.max_value = characterData.max_horniness
	LustProgressBar.value = characterData.current_horniness
	hornyJauge.self_modulate.a = (characterData.current_horniness * 2.0) / characterData.max_horniness

	# Synchronise la buff_bar avec characterData.buffs
	for child in buff_bar.get_children():
		buff_bar.remove_child(child)
		child.queue_free()
	# Filet de sécurité : une fois le personnage rattaché à son slot, la
	# barre locale de la scène ne sert plus. On la vide pour qu'un ancien
	# jeu d'icônes n'y reste pas affiché en double au-dessus de la tête.
	var local_bar := get_node_or_null("HBoxContainer")
	if local_bar != null and local_bar != buff_bar:
		for child in local_bar.get_children():
			local_bar.remove_child(child)
			child.queue_free()
	for buff in characterData.buffs:
		_add_buff_icon(buff)




## Affiche ou masque la flèche de sélection au-dessus de la tête.
func set_move_target(state: bool) -> void:
	arrow.visible = state

func add_buff(buff: Buff, isload:bool =false):

	var new_buff = buff.duplicate()
	_add_buff_icon(new_buff)
	# `load` est la fonction native de Godot, toujours vraie : la condition
	# n'était jamais prise et le buff n'atterrissait pas dans les données.
	if !isload:
		characterData.buffs.append(buff)
	#buff_icons.add_child(icon)
	print("add buff")

## Même icône qu'en combat (UI/buffUi.tscn) : même taille, même espacement
## dans la BuffBar, et l'infobulle stat / montant / tours au survol.
func _add_buff_icon(buff: Buff) -> void:
	if buff_bar == null:
		return
	var icon = BUFF_UI.instantiate()
	buff_bar.add_child(icon)
	icon.updatebuff(buff)


signal skill_animation_started
signal skill_animation_finished
func animate_heal(damage:int, _source:CharaExplo, color=null):
	emit_signal("skill_animation_started")
	var effect_instance = healEffectScene.instantiate()
	get_tree().current_scene.add_child(effect_instance)
	effect_instance.global_position = global_position + Vector2(0, -140)
	if effect_instance.has_method("setup"):
		effect_instance.setup(damage,color)

	var tween := create_tween() as Tween

	var normal_size = self.scale
	var big_size= Vector2(1.0,1.05)
	tween.tween_property(self, "scale", big_size, 0.2).set_delay(0.2)
	tween.tween_property(self, "scale", normal_size, 0.2)
	await tween.finished
	emit_signal("skill_animation_finished")

## Petit texte qui monte au-dessus de la tête (ex. « +15 Guilt »).
func float_text(text: String, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", preload("res://UI/stat_hover.gd").FONT)
	l.add_theme_font_size_override("font_size", 40)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 10)
	l.z_index = 100
	get_tree().current_scene.add_child(l)
	l.global_position = global_position + Vector2(-l.get_minimum_size().x * 0.5, -330)
	var tween := l.create_tween()
	tween.tween_property(l, "position:y", l.position.y - 50.0, 1.6)
	tween.parallel().tween_property(l, "modulate:a", 0.0, 0.5).set_delay(1.1)
	tween.tween_callback(l.queue_free)


func animate_selected():
	emit_signal("skill_animation_started")


	var tween := create_tween() as Tween
	var CharaScale = self.scale
	var normal_size = CharaScale
	var big_size= Vector2(1.0,1.1)
	tween.tween_property(self, "scale", big_size, 0.2).set_delay(0.2)
	tween.tween_property(self, "scale", normal_size, 0.2)
	await tween.finished
	emit_signal("skill_animation_finished")

func unselected():
	sprite.self_modulate.a =1.0
	(sprite.material as ShaderMaterial).set_shader_parameter("enabled", false)


# --------------------------------------------------------------------
# ANIMATIONS DE SKILL D'EXPLORATION
# --------------------------------------------------------------------

## Animation du LANCEUR : petit "casting" + VFX optionnel sur lui-même.
func animate_explo_skill_cast(skill: ExplorationSkill, target :CharaExplo) -> void:
	emit_signal("skill_animation_started")
	var restpos= self.position
	var tween1 := create_tween() as Tween
	z_index=target.z_index
	tween1.tween_property(self, "position",Vector2(target.position.x-200, target.position.y),0.1)
	await tween1.finished
	# VFX sur le lanceur
	if skill != null and skill.caster_effect_scene != null:
		var vfx = skill.caster_effect_scene.instantiate()
		get_tree().current_scene.add_child(vfx)
		vfx.global_position = global_position + Vector2(0, -140)
		vfx.z_index=self.z_index+1
	if skill.animTexture != null:
		sprite.texture=skill.animTexture
	var tween := create_tween() as Tween
	var normal_size : Vector2 = self.scale
	var cast_size : Vector2 = Vector2(normal_size.x * 0.93, normal_size.y * 1.07)
	# léger "préparation" avant d'agir
	tween.tween_property(self, "scale", cast_size, 0.25)
	tween.tween_property(self, "scale", normal_size, 0.2)
	emit_signal("skill_animation_finished")
	tween.tween_property(self, "position",restpos,0.2).set_delay(0.5)
	await tween.finished
	
	sprite.texture= characterData.portrait_texture
	


## Animation de la CIBLE : "impact" + VFX optionnel.
## Si la cible == le lanceur, c'est OK (auto-cast), on joue les deux séquentiellement.
func animate_explo_skill_target(skill: ExplorationSkill, _source: CharaExplo) -> void:
	emit_signal("skill_animation_started")

	# VFX sur la cible
	if skill != null and skill.target_effect_scene != null:
		var vfx = skill.target_effect_scene.instantiate()
		get_tree().current_scene.add_child(vfx)
		vfx.global_position = global_position + Vector2(0, -140)
		vfx.z_index=self.z_index+1
	var tween := create_tween() as Tween
	var normal_size : Vector2 = self.scale
	var impact_size : Vector2 = Vector2(normal_size.x * 1.08, normal_size.y * 1.08)
	tween.tween_property(self, "scale", impact_size, 0.15)
	tween.tween_property(self, "scale", normal_size, 0.25)
	await tween.finished
	emit_signal("skill_animation_finished")
