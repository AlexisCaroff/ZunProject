extends RefCounted
class_name StatHover

# ════════════════════════════════════════════════════════════════════
#  SURVOL D'UNE STAT : détail immédiat + petit grossissement
# ════════════════════════════════════════════════════════════════════
#  Une zone invisible couvre l'icône ET la valeur d'une stat. Dès que la
#  souris y entre (sans le délai des infobulles Godot), l'icône et la valeur
#  grossissent un peu et une bulle s'affiche au-dessus, avec le fond des
#  bulles de bark et de dialogue.
#
#  Usage :
#      var hover := StatHover.new(parent_control)
#      hover.attach(icon_sprite, value_label, func(): return "texte")

const BUBBLE_TEX := preload("res://UI/UI boxes/UI_camp_points.png")
const FONT := preload("res://UI/Euphorigenic.otf")
const GROW := 1.12
## Marge intérieure de la bulle (texte ↔ bord), proche de celle des barks.
const PAD := Vector2(14, 8)

var _parent: Node
var _bubble: Panel = null
var _text: RichTextLabel = null


func _init(parent: Node) -> void:
	_parent = parent


## `icon` : Sprite2D de la stat ; `label` : sa valeur ; `get_text` : renvoie
## le détail à afficher (appelé à chaque survol, donc toujours à jour).
func attach(icon: Sprite2D, label: Control, get_text: Callable) -> void:
	if icon == null or label == null or icon.texture == null:
		return
	var icon_size := icon.texture.get_size() * icon.scale
	var icon_rect := Rect2(icon.position - icon_size * 0.5, icon_size)
	var text_w := _text_width(label)
	var label_rect := Rect2(label.position, Vector2(text_w + 8.0, label.size.y))
	var area_rect := icon_rect.merge(label_rect)

	var area := Control.new()
	area.name = "StatHover_%s" % label.name
	area.mouse_filter = Control.MOUSE_FILTER_STOP
	area.set_anchors_preset(Control.PRESET_TOP_LEFT)
	area.position = area_rect.position
	area.size = area_rect.size
	area.z_index = 20
	_parent.add_child.call_deferred(area)

	var icon_scale := icon.scale
	# Pour pack_stat_row() : taille au repos et zone de survol à recaler.
	icon.set_meta("_rest_scale", icon_scale)
	icon.set_meta("_hover_area", area)
	label.pivot_offset = Vector2(0, label.size.y * 0.5)
	label.tooltip_text = ""
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.mouse_entered.connect(func():
		_tween(icon, "scale", icon_scale * GROW)
		_tween(label, "scale", Vector2.ONE * GROW)
		_show(get_text.call(), area))
	area.mouse_exited.connect(func():
		_tween(icon, "scale", icon_scale)
		_tween(label, "scale", Vector2.ONE)
		_hide())


func _tween(node: CanvasItem, prop: String, value) -> void:
	if is_instance_valid(node):
		node.create_tween().tween_property(node, prop, value, 0.12) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _text_width(label: Control) -> float:
	if label is RichTextLabel:
		var rtl := label as RichTextLabel
		var font := rtl.get_theme_font("normal_font")
		var fsize := rtl.get_theme_font_size("normal_font_size")
		if font != null:
			return font.get_string_size(rtl.get_parsed_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	return 60.0


func _ensure_bubble() -> void:
	if is_instance_valid(_bubble):
		return
	_bubble = Panel.new()
	_bubble.name = "StatBubble"
	_bubble.add_theme_stylebox_override("panel", bubble_style())
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.z_index = 60
	_bubble.z_as_relative = false
	_bubble.visible = false
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dress(_text, 20)
	_text.position = PAD
	_bubble.add_child(_text)
	_parent.add_child(_bubble)


# ── Apparence commune des infobulles : celle des barks et des dialogues ──

## Couleurs (fond, bord, texte) : style par défaut des dialogues, réglable
## dans res://UI dialog/dialogue_styles.tres.
static func look() -> DialogueBubbleStyle:
	return Bark.style_for("")


## Fond des infobulles : même bulle que les barks.
static func bubble_style() -> StyleBoxFlat:
	return Bark.bubble_box(look())


static func text_color() -> Color:
	return look().text_color


static var _italic: FontVariation = null

## Police et couleur des dialogues sur un texte d'infobulle.
static func dress(l: RichTextLabel, font_size: int) -> void:
	if _italic == null:
		# Penché comme l'italique des dialogues (dialogue_ui.tscn).
		_italic = FontVariation.new()
		_italic.base_font = FONT
		_italic.variation_transform = Transform2D(Vector2(1, 0.2), Vector2(0, 1), Vector2.ZERO)
	l.add_theme_font_override("normal_font", FONT)
	l.add_theme_font_override("bold_font", FONT)
	l.add_theme_font_override("italics_font", _italic)
	for k in ["normal", "bold", "italics"]:
		l.add_theme_font_size_override(k + "_font_size", font_size)
	l.add_theme_color_override("default_color", text_color())


static var _color_tag: RegEx = null

## Les textes (skills, buffs, objets…) sont colorés pour un fond sombre :
## ramène chaque [color] à un équivalent foncé, lisible sur la bulle beige.
## Sans effet si le style des dialogues devient sombre.
static func ink(bbcode: String) -> String:
	if look().fill.get_luminance() < 0.5:
		return bbcode
	if _color_tag == null:
		_color_tag = RegEx.new()
		_color_tag.compile("\\[color=([^\\]]+)\\]")
	var out := ""
	var from := 0
	for m in _color_tag.search_all(bbcode):
		out += bbcode.substr(from, m.get_start() - from)
		out += "[color=#%s]" % ink_color(Color(m.get_string(1))).to_html(false)
		from = m.get_end()
	return out + bbcode.substr(from)


static func ink_color(c: Color) -> Color:
	# Gris foncé = élément éteint (paliers non atteints) : reste en retrait.
	if c.v < 0.5:
		return look().border.lightened(0.15)
	if c.s < 0.15:
		return text_color() if c.v > 0.9 else look().italic_color
	var d := Color.from_hsv(c.h, maxf(c.s, 0.75), 0.75)
	while d.srgb_to_linear().get_luminance() > 0.085:
		d.v -= 0.03
	return d


## Icône de volonté du HUD : version avec contour bleu, imposée en jeu
## (la scène peut encore pointer l'ancienne image si l'éditeur l'a
## réenregistrée). Même taille d'icône : la marge du contour n'agrandit
## pas le dessin, on garde l'échelle.
const WILL_ICON := preload("res://UI/UI buffs/UI_buff_FOCUS_outline.png")

static func use_will_icon(node: Node) -> void:
	var s := node as Sprite2D
	if s == null or s.texture == WILL_ICON:
		return
	var old_h := float(s.texture.get_height()) if s.texture != null else 128.0
	# Hauteur du dessin seul (marge de 14 px exclue) = hauteur de l'ancienne.
	var k := old_h / (float(WILL_ICON.get_height()) - 28.0)
	s.texture = WILL_ICON
	s.scale *= k
	s.modulate = Color.WHITE


## Ligne Attaque / Défense / Volonté du HUD, tassée à gauche : chaque
## icône suit la valeur précédente, selon la largeur réelle de son texte.
## pairs = [[icône Sprite2D, valeur Label/RichTextLabel], ...]. Le bord
## gauche de la première icône ne bouge pas. À rappeler quand les valeurs
## changent. Largeur d'icône mémorisée au 1er appel (le survol la grossit).
static func pack_stat_row(pairs: Array, gap_label := 2.0, gap_next := 18.0) -> void:
	for p in pairs:
		if p[0] == null or p[1] == null or (p[0] as Sprite2D).texture == null:
			return
	var x := 0.0
	for i in pairs.size():
		var icon := pairs[i][0] as Sprite2D
		var lbl := pairs[i][1] as Control
		var w := _row_icon_width(icon)
		if i == 0:
			x = icon.position.x - w * 0.5
		icon.position.x = x + w * 0.5
		lbl.position.x = x + w + gap_label
		var tw := _row_text_width(lbl)
		x = lbl.position.x + tw + gap_next
		# La zone de survol (attach) suit l'icône et sa valeur.
		var area = icon.get_meta("_hover_area") if icon.has_meta("_hover_area") else null
		if area is Control and is_instance_valid(area):
			var sc: Vector2 = icon.get_meta("_rest_scale", icon.scale)
			var isz := icon.texture.get_size() * sc
			var r := Rect2(icon.position - isz * 0.5, isz).merge(
					Rect2(lbl.position, Vector2(tw + 8.0, lbl.size.y)))
			(area as Control).position = r.position
			(area as Control).size = r.size


## Largeur du dessin de l'icône, à sa taille de repos (le survol la grossit).
static func _row_icon_width(icon: Sprite2D) -> float:
	var sc: Vector2 = icon.get_meta("_rest_scale", icon.scale)
	var tw := float(icon.texture.get_width())
	if icon.texture == WILL_ICON:
		tw -= 28.0   # marge transparente du contour
	return tw * absf(sc.x)


static func _row_text_width(lbl: Control) -> float:
	var txt := ""
	var font: Font = null
	var fsize := 16
	if lbl is RichTextLabel:
		txt = (lbl as RichTextLabel).get_parsed_text()
		font = lbl.get_theme_font("normal_font")
		fsize = lbl.get_theme_font_size("normal_font_size")
	elif lbl is Label:
		txt = (lbl as Label).text
		font = lbl.get_theme_font("font")
		fsize = lbl.get_theme_font_size("font_size")
	if font == null or txt == "":
		return 0.0
	return font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x


## Largeur d'une infobulle = celle de son texte : une seule ligne si elle
## tient dans `max_w` (bords compris), sinon retour à la ligne puis resserrée
## sur la ligne la plus longue. La hauteur reste à régler par l'appelant.
static func hug_width(tip: RichTextLabel, max_w: float) -> void:
	var side := tip.get_theme_stylebox("normal").get_minimum_size().x
	tip.autowrap_mode = TextServer.AUTOWRAP_OFF
	tip.size.x = 4000.0
	var w := minf(tip.get_content_width() + 4.0 + side, max_w)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.size.x = w
	tip.size.x = minf(tip.get_content_width() + 4.0 + side, w)


## Apparition commune : la bulle grandit depuis son bas.
static func pop_in(bubble: Control) -> void:
	bubble.pivot_offset = Vector2(bubble.size.x * 0.5, bubble.size.y)
	bubble.scale = Vector2.ONE * 0.6
	bubble.modulate.a = 0.0
	bubble.visible = true
	var t := bubble.create_tween().set_parallel(true)
	t.tween_property(bubble, "scale", Vector2.ONE, 0.16) 			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(bubble, "modulate:a", 1.0, 0.1)


func _show(text: String, area: Control) -> void:
	_ensure_bubble()
	_text.text = ink(text)
	var font_h := 20.0 * 1.3
	var lines := text.count("\n") + 1
	var w := 0.0
	for line in text.split("\n"):
		w = max(w, FONT.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x)
	_text.size = Vector2(w + 4, lines * font_h)
	_bubble.size = Vector2(w + 4, lines * font_h) + PAD * 2.0
	# Au-dessus de la zone survolée, recalée dans l'écran.
	var view := _bubble.get_viewport_rect().size
	var pos := Vector2(area.position.x, area.position.y - _bubble.size.y - 8)
	pos.x = clampf(pos.x, 8.0, view.x - _bubble.size.x - 8.0)
	pos.y = max(8.0, pos.y)
	_bubble.position = pos
	pop_in(_bubble)


func _hide() -> void:
	if is_instance_valid(_bubble):
		_bubble.visible = false
