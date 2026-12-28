extends CanvasLayer
class_name ItemTooltip
# ════════════════════════════════════════════════════════════════════
#  INFOBULLE D'OBJET — cases du HUD, sac d'équipe, butin de victoire
# ════════════════════════════════════════════════════════════════════
#  Nom, état (inconnu / béni / corrompu) et effets de l'objet survolé. Le
#  texte vient d'ItemIdentity, comme celui du menu personnage.
#
#  Dans son propre CanvasLayer : jamais sous une autre case, toujours
#  entière à l'écran. Se referme seule dès que la case n'est plus survolée.
# ════════════════════════════════════════════════════════════════════

const MAX_WIDTH := 340.0
const PAD := Vector2(16, 12)

var _panel: Panel
var _text: RichTextLabel
var _button: BaseButton = null


func _init() -> void:
	layer = 60
	_panel = Panel.new()
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", StatHover.bubble_style())
	add_child(_panel)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.scroll_active = false
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.position = PAD
	StatHover.dress(_text, 21)
	_text.add_theme_font_size_override("bold_font_size", 27)
	_panel.add_child(_text)


## `button` : bouton de la case survolée. `area` : sa zone à l'écran.
## `above` : infobulle au-dessus de la case (sac), sinon à sa droite (HUD).
## `hint` : actions possibles, en petit sous les effets.
func show_item(item: Equipment, button: BaseButton, area: Rect2,
		above: bool, hint: String = "") -> void:
	if item == null:
		hide_tip()
		return
	_button = button
	var title := item.name if item.number <= 1 or item is MoneyPouch else "%s x%d" % [item.name, item.number]
	var body := "[b]%s[/b]\n%s" % [title, ItemIdentity.describe_bbcode(item)]
	if hint != "":
		body += "\n[color=888888][i]%s[/i][/color]" % hint
	_text.text = StatHover.ink(body)

	# Largeur naturelle bornée, puis hauteur selon les retours à la ligne.
	_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_text.size = Vector2(2000, 10)
	var w := minf(_text.get_content_width() + 4.0, MAX_WIDTH)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size = Vector2(w, 10)
	_text.size = Vector2(w, _text.get_content_height())
	_panel.size = _text.size + PAD * 2.0

	var view := _panel.get_viewport_rect().size
	var pos := Vector2(area.end.x + 8.0, area.position.y)
	if above:
		pos = Vector2(area.get_center().x - _panel.size.x * 0.5,
				area.position.y - _panel.size.y - 8.0)
	pos.x = clampf(pos.x, 8.0, maxf(8.0, view.x - _panel.size.x - 8.0))
	pos.y = clampf(pos.y, 8.0, maxf(8.0, view.y - _panel.size.y - 8.0))
	_panel.position = pos.round()
	_panel.visible = true


func hide_tip() -> void:
	_button = null
	_panel.visible = false


func is_shown() -> bool:
	return _panel.visible


func _process(_delta: float) -> void:
	if not _panel.visible:
		return
	if not is_instance_valid(_button) or not _button.is_visible_in_tree() \
			or not _button.is_hovered():
		hide_tip()
