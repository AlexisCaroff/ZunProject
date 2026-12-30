extends Node2D
class_name Bark
@export var display_time := 1.8  # Durée avant disparition
## Largeur max du texte avant retour à la ligne.
@export var max_text_width := 260.0
@onready var label := $Label

# ════════════════════════════════════════════════════════════════════
#  RÉGLAGES DES BARKS (combat et camp)
#  En combat, tailles et distances sont agrandies avec le personnage.
#  Couleurs par personnage : res://UI dialog/dialogue_styles.tres.
#  Position de la tête : fiche du personnage, frenzy_offset (combat) et
#  camp_head (camp).
# ════════════════════════════════════════════════════════════════════
## Taille du texte.
const FONT_SIZE := 14
const CAMP_FONT_SIZE := 17
## Flèche : longueur, largeur à la base, épaisseur du contour.
const TAIL_LENGTH := 10.0
const TAIL_WIDTH := 6
const TAIL_LINE := 1.1
## Distance entre le bas de la bulle et le centre de la tête.
const HEAD_GAP := 56.0
const CAMP_HEAD_GAP := 86.0
## Bulle : contour, taille des coins biseautés, marge autour du texte.
const BORDER_W := 2
const RADIUS := 0
const BUBBLE_PAD := Vector2(14, 8)

var _speaker := ""
var _group: CanvasGroup = null

const STYLES_PATH := "res://UI dialog/dialogue_styles.tres"

static var _styles: DialogueStyleSet = null


static func style_for(speaker: String) -> DialogueBubbleStyle:
	if _styles == null and ResourceLoader.exists(STYLES_PATH):
		_styles = load(STYLES_PATH) as DialogueStyleSet
	if _styles == null:
		return DialogueBubbleStyle.new()
	return _styles.style_for(speaker)


## Fond de bulle : remplissage, bord et coins arrondis des dialogues.
static func bubble_box(st: DialogueBubbleStyle) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = st.fill
	sb.border_color = st.border
	sb.set_border_width_all(BORDER_W)
	sb.set_corner_radius_all(RADIUS)
	# Coins biseautés, comme les bulles de dialogue.
	sb.corner_detail = 1
	sb.content_margin_left = BUBBLE_PAD.x
	sb.content_margin_right = BUBBLE_PAD.x
	sb.content_margin_top = BUBBLE_PAD.y
	sb.content_margin_bottom = BUBBLE_PAD.y
	return sb


## Queue de la bulle `box` (rectangle), pointée vers `head` (centre de la
## tête, même repère) : sa base se place au plus près de la tête, sur le bord
## bas, et sa pointe la vise. À ajouter APRÈS la bulle : sa base ouvre le
## contour sans jamais remonter sur le texte.
static func make_tail(st: DialogueBubbleStyle, box: Rect2, head: Vector2) -> Node2D:
	var tail := Tail.new()
	tail.name = "BubbleTail"
	tail.fill = st.fill
	tail.border = st.border
	var side := minf(RADIUS + TAIL_WIDTH * 0.5, box.size.x * 0.5)
	tail.position = Vector2(clampf(head.x, box.position.x + side, box.end.x - side), box.end.y)
	var dir := head - tail.position
	# Toujours vers le bas, jamais couchée le long de la bulle.
	dir.y = maxf(dir.y, absf(dir.x))
	if dir == Vector2.ZERO:
		dir = Vector2.DOWN
	tail.tip = dir.normalized() * TAIL_LENGTH
	return tail


## Regroupe bulle + queue : le fondu se fait sur l'ensemble déjà dessiné
## (self_modulate du groupe). Fondues séparément, elles se voyaient l'une à
## travers l'autre. Les enfants doivent garder z_index = 0.
static func make_group() -> CanvasGroup:
	var g := CanvasGroup.new()
	g.name = "BubbleGroup"
	g.self_modulate.a = 0.0
	return g


class Tail extends Node2D:
	var fill: Color
	var border: Color
	var tip: Vector2

	func _draw() -> void:
		var l := Vector2(-TAIL_WIDTH * 0.5, 0.0)
		var r := Vector2(TAIL_WIDTH * 0.5, 0.0)
		draw_colored_polygon(PackedVector2Array([l, r, tip]), border)
		draw_polyline(PackedVector2Array([l, tip, r]), border, 1.0, true)
		# Intérieur : mêmes côtés, rentrés de l'épaisseur du contour, et
		# prolongés à travers le bord de la bulle jusqu'à son fond.
		var dl := (tip - l).normalized()
		var dr := (tip - r).normalized()
		var pl := l + Vector2(dl.y, -dl.x) * TAIL_LINE
		var pr := r + Vector2(-dr.y, dr.x) * TAIL_LINE
		var apex = Geometry2D.line_intersects_line(pl, dl, pr, dr)
		if apex == null:
			return
		var up := -float(BORDER_W) - 0.5
		draw_colored_polygon(PackedVector2Array([
				pl + dl * ((up - pl.y) / dl.y), pr + dr * ((up - pr.y) / dr.y), apex]), fill)


## `head` : centre de la tête de celui qui parle, dans le repère du parent.
func set_text(text: String, speaker: String, head: Vector2):
	_speaker = speaker
	label.text = text
	# Le Label est masqué dans bark.tscn (pour l'éditeur) : on l'affiche ici,
	# sinon aucune bulle n'apparaît en jeu.
	label.visible = true
	# Au-dessus des sprites des autres personnages et des slots.
	z_as_relative = false
	z_index = 100
	# Texte et queue dans un même groupe, qui porte le fondu.
	_group = Bark.make_group()
	add_child(_group)
	label.z_index = 0
	label.reparent(_group, false)
	_apply_bubble_style(text, head)

	# Le personnage est réduit (CharaSize), pas le texte de sa bulle.
	var full := 1.0 / CharaSize.FACTOR
	scale = Vector2(0.8, 0.8) * full

	var tween = create_tween()

	tween.tween_property(_group, "self_modulate:a", 1.0, 0.15)
	tween.tween_property(self, "scale", Vector2(full, full), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(display_time)
	tween.tween_property(_group, "self_modulate:a", 0.0, 0.4)
	tween.finished.connect(queue_free)


## Même fond que les bulles de survol (skills, bonus) : rectangle noir aux
## coins arrondis, taillé sur le texte. L'ancien cadre image est masqué.
func _apply_bubble_style(text: String, head: Vector2) -> void:
	var box := label.get_node_or_null("DialogueBox") as CanvasItem
	if box:
		box.visible = false

	var font: Font = label.get_theme_font("font")
	var one_line := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var w: float = min(one_line + 4.0, max_text_width)
	var h := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, w, FONT_SIZE).y

	var st := Bark.style_for(_speaker)
	label.add_theme_stylebox_override("normal", Bark.bubble_box(st))
	label.add_theme_color_override("font_color", st.text_color)
	label.add_theme_font_size_override("font_size", FONT_SIZE)

	var full := Vector2(w + BUBBLE_PAD.x * 2.0, h + BUBBLE_PAD.y * 2.0)
	# Hauteur réelle mesurée par le Label lui-même une fois sa largeur fixée
	# (l'estimation de la police compte parfois une ligne de trop).
	label.size = Vector2(full.x, 0)
	full.y = label.get_minimum_size().y
	label.size = full
	# Bulle au-dessus de la tête. L'origine du bark est le milieu de son bord
	# bas : il grossit depuis là.
	position = head - Vector2(0.0, HEAD_GAP)
	label.position = Vector2(-full.x * 0.5, -full.y)
	# Une longue réplique près du bord reste dans l'écran : la bulle glisse,
	# la flèche continue de viser la tête.
	var xf := (get_parent() as CanvasItem).get_global_transform_with_canvas()
	var k := 1.0 / CharaSize.FACTOR   # échelle finale de la bulle (set_text)
	var sx := absf(xf.get_scale().x) * k
	if sx > 0.0:
		var left: float = (xf * position).x - full.x * 0.5 * sx
		var room: float = get_viewport_rect().size.x - full.x * sx - 12.0
		label.position.x += (clampf(left, 12.0, maxf(room, 12.0)) - left) / sx * signf(xf.x.x)

	# Petite queue vers le personnage, sous la bulle.
	_group.add_child(Bark.make_tail(st, Rect2(label.position, full), (head - position) / k))
