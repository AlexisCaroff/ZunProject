extends RefCounted
class_name ItemIdentity
# ════════════════════════════════════════════════════════════════════
#  ÉTAT D'IDENTIFICATION D'UN OBJET — habillage des cases d'inventaire
# ════════════════════════════════════════════════════════════════════
#  Un objet ramassé est « inconnu » tant que la Mystique ne l'a pas examiné
#  au camp (compétence Assessment, GameManager.identify_all_items) :
#    UNKNOWN : point d'interrogation sur la case ; l'infobulle ne montre que
#              les avantages (la tentation), pas les défauts ni la corruption.
#    GOOD    : case dorée, description complète.
#    CURSED  : case rose, description + corruption.
#  Les effets s'appliquent normalement dans tous les cas : seul l'affichage
#  change. Potions et bourses ne sont jamais inconnues (NONE : case normale).
#
#  decorate() ajoute à la case, une seule fois, un fond teinté (« IdTint »,
#  à placer sous l'icône) et un « ? » (« IdUnknown ») ; scan = surbrillance
#  des objets que l'Assessment va examiner.
# ════════════════════════════════════════════════════════════════════

enum State { NONE, UNKNOWN, GOOD, CURSED }

const GOLD := Color(1.0, 0.78, 0.3)
const PINK := Color(1.0, 0.38, 0.78)
const SCAN := Color(0.55, 0.85, 1.0)


static func state_of(item: Equipment) -> State:
	if item == null or item is Potion or item is MoneyPouch:
		return State.NONE
	var gm := Engine.get_main_loop().root.get_node_or_null("GameManager") as GameManager
	if gm != null and not gm.is_identified(item):
		return State.UNKNOWN
	return State.CURSED if item.isCursed else State.GOOD


# ── Texte d'infobulle (menu personnage, sac, cases du HUD) ──────────
const POSITIVE := "8FD694"
const NEGATIVE := "FF7A7A"

## Bonus affichés : propriété de l'objet → nom à l'écran.
const STAT_NAMES := {
	"attack_bonus": "Attack",
	"defense_bonus": "Defense",
	"willpower_bonus": "Willpower",
	"evasion_bonus": "Evasion",
	"initiative_bonus": "Speed",
	"Max_stamina_bonus": "Max stamina",
	"Max_lust_bonus": "Max lust",
	"Max_Guilt_bonus": "Max guilt",
}


## Effets réels de l'objet, une ligne chacun : vert = avantage, rouge =
## inconvénient. `good_only` : seulement les avantages (objet inconnu).
static func effect_lines(item: Equipment, good_only := false) -> Array[String]:
	var lines: Array[String] = []
	for prop in STAT_NAMES:
		var v := int(item.get(prop))
		if v != 0 and (v > 0 or not good_only):
			lines.append(_effect("%s %+d" % [STAT_NAMES[prop], v], v > 0))
	if item.global_cooldown_reduction != 0 and (item.global_cooldown_reduction > 0 or not good_only):
		lines.append(_cooldown_line("All skills", item.global_cooldown_reduction))
	for skill_name in item.skill_specific_cooldown:
		var red: int = item.skill_specific_cooldown[skill_name]
		if red > 0 or not good_only:
			lines.append(_cooldown_line(str(skill_name).strip_edges(), red))
	for fx in item.special_effects():
		if fx[1] or not good_only:
			lines.append(_effect(fx[0], fx[1]))
	return lines


static func _effect(text: String, good: bool) -> String:
	return "[color=%s]%s[/color]" % [POSITIVE if good else NEGATIVE, text]


## `reduction` positif = recharge plus courte.
static func _cooldown_line(what: String, reduction: int) -> String:
	return _effect("%s: cooldown %+d turn%s" % [what, -reduction,
			"" if absi(reduction) == 1 else "s"], reduction > 0)


## Corps de l'infobulle : état (inconnu / béni / corrompu), description puis
## effets. Un objet inconnu ne révèle rien, ni effets ni description.
static func describe_bbcode(item: Equipment) -> String:
	if item == null:
		return ""
	var out: Array[String] = []
	match state_of(item):
		State.UNKNOWN:
			out.append("[color=#%s]Unknown[/color]" % SCAN.to_html(false))
			# Les avantages se voient, pas les défauts : la tentation de
			# l'équiper avant examen, au risque d'une corruption cachée.
			out.append_array(effect_lines(item, true))
			out.append("[color=AAAAAA][i]It may hide drawbacks or a corruption. The Mystic can examine it at camp (Assessment).[/i][/color]")
			return "\n".join(out)
		State.NONE:
			if item.description != "":
				out.append("[color=BBBBBB][i]%s[/i][/color]" % item.description)
			if item is Potion:
				out.append((item as Potion).effects_bbcode())
			return "\n".join(out)

	var effects := effect_lines(item)
	if item.isCursed:
		out.append("[color=#%s]Corrupted[/color]" % PINK.to_html(false))
	elif not effects.is_empty():
		out.append("[color=#%s]Blessed[/color]" % GOLD.to_html(false))
	if item.description != "":
		out.append("[color=BBBBBB][i]%s[/i][/color]" % item.description)
	out.append_array(effects)
	if item.isCursed and item.curse_description != "":
		out.append("[color=%s]%s[/color]" % [NEGATIVE, item.curse_description])
	if effects.is_empty() and item.description == "" \
			and not (item.isCursed and item.curse_description != ""):
		out.append("[color=AAAAAA][i]No special effect.[/i][/color]")
	return "\n".join(out)


## Habille la case `cell` (taille `rect`, en coordonnées de la case) selon
## l'état de `item`. `under` : nœud au-dessus duquel placer le fond teinté
## (le cadre vide de la case), null = tout au fond.
static func decorate(cell: Control, item: Equipment, rect: Rect2,
		under: Node = null, scan: bool = false) -> void:
	var st := state_of(item)
	var tint := cell.get_node_or_null("IdTint") as Panel
	if tint == null:
		tint = Panel.new()
		tint.name = "IdTint"
		tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(tint)
		cell.move_child(tint, under.get_index() + 1 if under != null else 0)
	tint.position = rect.position + rect.size * 0.08
	tint.size = rect.size * 0.84
	var q := cell.get_node_or_null("IdUnknown") as Label
	if q == null:
		q = Label.new()
		q.name = "IdUnknown"
		q.text = "?"
		q.mouse_filter = Control.MOUSE_FILTER_IGNORE
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		q.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		q.add_theme_font_override("font", CardView.TITLE_FONT)
		q.add_theme_color_override("font_color", Color(1, 0.95, 0.8))
		q.add_theme_color_override("font_outline_color", Color.BLACK)
		q.add_theme_constant_override("outline_size", 8)
		cell.add_child(q)
	q.add_theme_font_size_override("font_size", int(rect.size.y * 0.45))
	q.position = rect.position + rect.size * Vector2(0.12, 0.04)
	q.size = rect.size * 0.5
	q.visible = st == State.UNKNOWN

	var color := Color.TRANSPARENT
	match st:
		State.GOOD:
			color = GOLD
		State.CURSED:
			color = PINK
		State.UNKNOWN:
			color = SCAN if scan else Color.TRANSPARENT
	tint.visible = color.a > 0.0
	if tint.visible:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(color, 0.28 if not scan else 0.4)
		sb.border_color = color
		sb.set_border_width_all(maxi(2, int(rect.size.x * 0.04)))
		sb.set_corner_radius_all(int(rect.size.x * 0.12))
		tint.add_theme_stylebox_override("panel", sb)

	# Surbrillance « à examiner » : le fond et le « ? » pulsent doucement.
	var pulsing: bool = scan and st == State.UNKNOWN
	var tw = tint.get_meta("id_tween") if tint.has_meta("id_tween") else null
	if pulsing and not (tw is Tween and tw.is_valid()):
		var t := tint.create_tween().set_loops()
		t.tween_property(tint, "modulate:a", 0.45, 0.6).set_trans(Tween.TRANS_SINE)
		t.tween_property(tint, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
		tint.set_meta("id_tween", t)
	elif not pulsing:
		if tw is Tween and tw.is_valid():
			tw.kill()
		if tint.has_meta("id_tween"):
			tint.remove_meta("id_tween")
		tint.modulate.a = 1.0


## Nombre d'objets (sac + objets portés) que l'Assessment examinerait.
static func unknown_count() -> int:
	var gm := Engine.get_main_loop().root.get_node_or_null("GameManager") as GameManager
	if gm == null:
		return 0
	var n := 0
	var all: Array = []
	all.append_array(gm.inventory)
	for cd in gm.characters:
		if cd != null:
			all.append_array(cd.equipped_items)
	for it in all:
		if state_of(it) == State.UNKNOWN:
			n += 1
	return n
