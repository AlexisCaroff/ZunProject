@tool
extends Control
class_name CardView

# ════════════════════════════════════════════════════════════════════
#  CARTE D'AFFINITÉ — scène res://UI/cards/card_view.tscn
# ════════════════════════════════════════════════════════════════════
#  La carte est composée des pièces de res://cards/card pieces/, toutes
#  dessinées sur le même canevas 2048×2048 et déjà calées entre elles :
#
#      Canvas (Control réduit par scale)
#        Illustration   card_illu_*      (fenêtre du milieu)
#        IconArt        icône de la carte, si elle n'a pas d'illustration
#        Base           card_base        (cadre, bandeau, pastille, parchemin)
#        Portrait       card_portrait_*  (qui peut jouer la carte)
#        Targets        card_target_*    (silhouettes des cibles)
#        Cost / Title / Desc             (textes)
#
#  Les positions des textes et des cibles sont en pixels du canevas 2048 :
#  tout se règle dans la scène. Le script ne fait que remplir les nœuds.
#  Aperçu dans l'éditeur : mets une carte (.tres) dans `card`.

const SCENE_PATH := "res://UI/cards/card_view.tscn"
## Taille de la carte à l'échelle 1 (canevas recadré sur la carte, réduit).
const SIZE := Vector2(240, 334)
const TITLE_FONT := preload("res://UI/Euphorigenic.otf")
const BODY_FONT := preload("res://font/MarcellusSC-Regular.ttf")
const GOLD := Color(0.721569, 0.647059, 0.45098, 1)
const GOLD_BRIGHT := Color(1.0, 0.88, 0.55, 1)

## Carte affichée (aussi pour l'aperçu dans l'éditeur).
@export var card: AffinityCard:
	set(value):
		card = value
		if is_node_ready():
			refresh()

@export_group("Portraits")
## Portrait du bandeau selon `user_name` de la carte ("All" = tout le monde).
@export var portraits: Dictionary[String, Texture2D] = {}

@export_group("Cibles")
## Le joueur de la carte lui-même.
@export var target_self: Texture2D
## Un autre membre du groupe.
@export var target_other: Texture2D
## N'importe quel personnage, joueur compris.
@export var target_any: Texture2D
## Symbole des cartes non consommées (sous les silhouettes).
@export var reusable_icon: Texture2D

@export_group("Titre")
## Taille mini de la police du titre (réduite si le titre est long).
@export var title_font_min := 50

@onready var _illustration: TextureRect = $Canvas/Illustration
@onready var _icon_art: TextureRect = $Canvas/IconArt
@onready var _portrait: TextureRect = $Canvas/Portrait
@onready var _targets: HBoxContainer = $Canvas/Targets
@onready var _reusable: TextureRect = $Canvas/Reusable
@onready var _cost_label: Label = $Canvas/Cost
@onready var _title: RichTextLabel = $Canvas/Title
@onready var _desc: RichTextLabel = $Canvas/Desc
@onready var _select_frame: Panel = $SelectFrame

var _title_size := 100


static func make(the_card: AffinityCard, card_scale: float = 1.0) -> CardView:
	var v: CardView = (load(SCENE_PATH) as PackedScene).instantiate()
	v.card = the_card
	v.scale = Vector2.ONE * card_scale
	return v


func _ready() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	_title_size = _title.get_theme_font_size("font_size")
	# Un RichTextLabel arrête la souris par défaut : survoler le titre
	# faisait « sortir » la souris de la carte (fin du survol).
	for c in find_children("*", "Control", true, false):
		if c is Label or c is RichTextLabel or c is TextureRect:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	refresh()


## Remplit la carte. Sans carte (scène ouverte seule), garde les textes
## d'exemple de la scène.
func refresh() -> void:
	if card == null:
		return
	_title.text = card.title
	_fit_title()
	_desc.text = "[center]%s[/center]" % card.description
	_cost_label.text = str(card.cost)
	_illustration.texture = card.illustration
	_icon_art.texture = card.icon if card.illustration == null else null
	_portrait.texture = portraits.get(card.user_name, portraits.get(AffinityCard.ANYONE))
	_fill_targets()
	_reusable.texture = reusable_icon
	_reusable.visible = card.reusable


## Carte sélectionnée : liseré doré autour.
func set_selected(on: bool) -> void:
	if _select_frame != null:
		_select_frame.visible = on


## Carte grisée : pas jouable maintenant (mauvais personnage, trop chère…).
func set_dimmed(on: bool) -> void:
	modulate = Color(0.55, 0.55, 0.55, 1) if on else Color.WHITE


# ── Bandeau ─────────────────────────────────────────────────────────

## Silhouettes des cibles, de gauche à droite. La silhouette blanche du
## joueur de la carte (target_self) est toujours la plus à gauche, et
## seulement si la carte lui fait autre chose qu'un gain d'affinité.
func target_icons() -> Array[Texture2D]:
	var o := target_other
	var icons: Array[Texture2D] = []
	if card.affects_user():
		icons.append(target_self)
	match card.target:
		AffinityCard.Target.SELF:
			if icons.is_empty():
				icons.append(target_self)
		AffinityCard.Target.OTHER_ALLY:
			icons.append(o)
		AffinityCard.Target.ANY_ALLY:
			icons.append(target_any)
		_:   # OTHERS et ALL : le reste du groupe
			icons.append_array([o, o, o])
	return icons


func _fill_targets() -> void:
	var icons := target_icons()
	var slots := _targets.get_children()
	for i in slots.size():
		var slot := slots[i] as TextureRect
		if slot == null:
			continue
		slot.visible = i < icons.size()
		if slot.visible:
			slot.texture = icons[i]


## Réduit la police du titre jusqu'à ce qu'il tienne sur une ligne.
func _fit_title() -> void:
	var font := _title.get_theme_font("font")
	var fs := _title_size
	while fs > title_font_min and font.get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > _title.size.x - 20.0:
		fs -= 2
	_title.add_theme_font_size_override("font_size", fs)
