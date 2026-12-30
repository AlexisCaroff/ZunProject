extends Node2D
class_name CharaCamp
@export var portrait_texture: Texture2D
@export var dead_portrait_texture: Texture2D
@export var initiative_icon: Texture2D

var portrait_path: String = ""
var dead_portrait_path: String = ""
var initiative_icon_path: String = ""
@onready var name_label = $name
@onready var Selector =$pivot/Selector
#@onready var stress_label = $Stress
@onready var ui :CharaUi
@onready var sprite = $pivot/HerosTexture1
@onready var buff_bar
@onready var hp_Jauge 
@onready var horny_Jauge 
@onready var horny_Rect 
@onready var actionspoints : Array[TextureRect] 

@onready var Arrow = $Arrow
# --- Infos de base


@onready var buff_icons 
# --- Valeurs dynamiques

var campposition :CampPosition 
var targetable : bool = false 
var CharaScale : Vector2
var _foot := 0.0
var _arrow_shift := Vector2.ZERO
const healEffectScene := preload("res://actions/damageEffect/HealVFX.tscn")
const BUFF_UI := preload("res://UI/buffUi.tscn")
var characterData: CharacterData
var CharaCampPoints : int = 2
var camp : Campement
var camp_skills: Array[CampSkill] = []


func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://characters/character_outline.gdshader")
	sprite.material = mat
	(sprite.material as ShaderMaterial).set_shader_parameter("enabled", false)
	for p in actionspoints:
		p.visible =false
	CharaScale= self.scale
	# Taille des personnages (cf. CharaSize) : images et flèche de ciblage.
	_foot = CharaSize.foot_y(sprite.get_parent(), sprite)
	CharaSize.shrink_images(sprite.get_parent(), sprite)
	_arrow_shift = CharaSize.shrink_point(Arrow.position, _foot) - Arrow.position
	CharaSize.move_arrow(Arrow, _arrow_shift)
	print("chara ready")

func set_UI(theUI):
	print("set UI for "+characterData.Charaname)
	ui = theUI
	buff_bar    = ui.get_buff_bar()
	hp_Jauge    = ui.getHpbar()
	horny_Jauge = ui.getLustbar()
	horny_Rect  = ui.get_HornyBar()
	actionspoints = ui.getactionpoints()
	buff_icons  = ui.get_buff_bar()
	update_display()

# Appelée après instanciation, pour charger les données du GameStat
func load_camp_chara(charaData : CharacterData) -> void:
		characterData=charaData 
		portrait_texture = charaData.textureCamp
		_updateSkills(characterData.camp_skill_resources)
	
		
func set_targetable(targe : bool):
	targetable = targe 
	Arrow.visible= targe
func add_buff(buff: Buff):
	var new_buff: Buff = buff.duplicate()
	# Échelle de buffs (cf. Buff.gd), comme en combat : un buff de stat
	# monte l'échelle existante de cette stat, sinon en crée une.
	if new_buff.is_ladder():
		var key := new_buff.ladder_key()
		var dir := new_buff.direction()
		for cur: Buff in characterData.buffs:
			if cur != null and cur.is_ladder() and cur.ladder_key() == key:
				var lvl := Buff.next_level(cur.level, dir, new_buff.strength())
				if lvl == 0:
					characterData.buffs.erase(cur)
				else:
					if signi(lvl) == dir:
						cur.icon = new_buff.icon
						cur.name = new_buff.name
						cur.description = new_buff.description
					cur.set_level(lvl)
				update_display()
				if camp != null and camp.get("selected_chara") == self:
					camp.refresh_buffs(characterData)
				return
		new_buff.set_level(Buff.next_level(0, dir, new_buff.strength()))
	characterData.buffs.append(new_buff)
	_add_buff_icon(new_buff)
	if camp != null and camp.get("selected_chara") == self:
		camp.refresh_buffs(characterData)
	#buff_icons.add_child(icon)
	print("add buff")
	
func update_display() -> void:
	if not hp_Jauge or not horny_Jauge:
		push_warning("CharaCamp: UI non initialisée pour " + characterData.Charaname)
		return
	hp_Jauge.value=characterData.current_stamina
	horny_Jauge.value=characterData.current_horniness
	horny_Rect.modulate.a =characterData.current_horniness
	name_label.text = characterData.Name
	Selector.texture =portrait_texture
	
	sprite.texture = portrait_texture
	# La BuffBar du slot est reconstruite à partir des données : c'est la
	# seule source de vérité hors combat.
	if buff_bar != null:
		for child in buff_bar.get_children():
			buff_bar.remove_child(child)
			child.queue_free()
		for buff in characterData.buffs:
			_add_buff_icon(buff)


## Même icône qu'en combat (UI/buffUi.tscn) : même taille, même espacement
## dans la BuffBar, et l'infobulle stat / montant / tours au survol.
func _add_buff_icon(buff: Buff) -> void:
	if buff_bar == null:
		return
	var icon = BUFF_UI.instantiate()
	buff_bar.add_child(icon)
	icon.updatebuff(buff)

func gomasturbate():
	campposition.visible=false
	
signal skill_animation_started
signal skill_animation_finished
## Retours visuels d'un même personnage (chiffres, bulles) joués l'un après
## l'autre : une carte qui donne +5 lust et +10 stamina affiche les deux
## nombres à FX_GAP d'intervalle au lieu de les superposer.
const FX_GAP := 0.5
var _fx_ready_msec := 0


## Attend son tour dans la file des retours visuels de ce personnage.
func _wait_fx_turn() -> void:
	var now := Time.get_ticks_msec()
	var start := maxi(now, _fx_ready_msec)
	_fx_ready_msec = start + int(FX_GAP * 1000.0)
	if start > now:
		await get_tree().create_timer((start - now) / 1000.0).timeout


## Une carte à plusieurs effets ne fait rebondir chaque personnage qu'une
## fois : le campement pose un numéro de « groupe » pendant qu'il applique
## les effets (bounce_group) ; un rebond déjà joué pour ce groupe est sauté.
## Le groupe est lu à l'appel, avant toute attente : 0 = pas de groupe.
var bounce_group := 0
var _bounced_group := 0


func animate_heal(damage:int, source:CharaCamp, color=null):
	var g := bounce_group
	await _wait_fx_turn()
	if not is_inside_tree():
		return
	emit_signal("skill_animation_started")
	var effect_instance = healEffectScene.instantiate()
	get_tree().current_scene.add_child(effect_instance)
	effect_instance.global_position = global_position + Vector2(0, -140)
	if effect_instance.has_method("setup"):
		effect_instance.setup(damage,color)
		
	await _bounce(Vector2(1.0, 1.05), g)
	emit_signal("skill_animation_finished")


func animate_selected():
	emit_signal("skill_animation_started")
	
	await _bounce(Vector2(1.0, 1.1), bounce_group)
	emit_signal("skill_animation_finished")


var _bounce_tween: Tween = null

## Petit étirement puis retour à la taille de REPOS (CharaScale, prise au
## _ready) — et non à la taille du moment : des clics rapprochés repartaient
## d'une taille déjà étirée et le personnage restait bloqué ainsi. Un nouveau
## clic coupe l'animation en cours au lieu de s'empiler dessus.
func _bounce(stretch: Vector2, group := 0) -> void:
	if group != 0:
		if group == _bounced_group:
			return
		_bounced_group = group
	if _bounce_tween and _bounce_tween.is_valid():
		_bounce_tween.kill()
	scale = CharaScale
	_bounce_tween = create_tween()
	_bounce_tween.tween_property(self, "scale", CharaScale * stretch, 0.2).set_delay(0.2)
	_bounce_tween.tween_property(self, "scale", CharaScale, 0.2)
	await _bounce_tween.finished


# ════════════════════════════════════════════════════════════════════
#  BULLE DE TEXTE AU-DESSUS DE LA TÊTE
# ════════════════════════════════════════════════════════════════════

const BUBBLE_FONT := preload("res://UI/Euphorigenic.otf")
var _bubble: CanvasGroup = null

## Petite bulle au-dessus de la tête ; disparaît seule.
func say(text: String, duration: float = 2.5) -> void:
	await _wait_fx_turn()
	if not is_inside_tree():
		return
	if is_instance_valid(_bubble):
		_bubble.queue_free()
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Même apparence que les bulles de dialogue (cf. Bark).
	var st := Bark.style_for(characterData.Charaname if characterData != null else "")
	panel.add_theme_stylebox_override("panel", Bark.bubble_box(st))
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", BUBBLE_FONT)
	label.add_theme_font_size_override("font_size", Bark.CAMP_FONT_SIZE)
	label.add_theme_color_override("font_color", st.text_color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(label)
	# Posée dans le camp et non sur le personnage : son étirement ne la
	# déforme pas, et elle passe au-dessus des autres personnages.
	var host: Node = camp if camp != null else get_parent()
	var group := Bark.make_group()
	host.add_child(group)
	group.add_child(panel)
	group.z_index = 50
	group.z_as_relative = false
	_bubble = group
	await get_tree().process_frame
	if not is_instance_valid(group):
		return
	# Bulle un peu plus haut : la queue descend vers la tête.
	var head := _head_center()
	panel.global_position = head - Vector2(panel.size.x * 0.5, panel.size.y + Bark.CAMP_HEAD_GAP)
	panel.add_child(Bark.make_tail(st, Rect2(Vector2.ZERO, panel.size),
			head - panel.global_position))
	var tween := group.create_tween()
	tween.tween_property(group, "self_modulate:a", 1.0, 0.15)
	tween.tween_interval(duration)
	tween.tween_property(group, "self_modulate:a", 0.0, 0.3)
	tween.tween_callback(group.queue_free)


## Centre de la tête, en coordonnées globales : réglé par personnage
## (camp_head), sinon déduit de la flèche de ciblage (nœud Arrow), placée
## dans la scène au-dessus du personnage assis.
func _head_center() -> Vector2:
	if characterData != null and characterData.camp_head != Vector2.ZERO:
		return global_position + CharaSize.shrink_point(characterData.camp_head, _foot)
	return (Arrow.global_position + _arrow_shift if Arrow != null
			else global_position + Vector2(0, -250)) + Vector2(0, 50)


func _updateSkills(updated_skills: Array[CampSkill] ):
	camp_skills.clear()
	for s in updated_skills:
		if s == null:
			push_error("Une ressource de compétence est nulle dans %s" % name)
			continue
		var inst= s.duplicate()
		
		camp_skills.append(inst)
