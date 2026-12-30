extends Control
## Tutoriel en bulles : une bulle à la fois, dont la flèche montre un élément
## de l'interface. Un clic n'importe où passe à la suivante ; après la
## dernière, le tutoriel se ferme. Textes : res://lvl/Tuto/tutorial_texts.gd.
## Mettre le nœud à visible = true (ou showTuto()) lance le tutoriel.

## Émis quand la dernière bulle est refermée.
signal closed

## Tutoriel à jouer : une clé de STEPS dans tutorial_texts.gd.
@export_enum("combat", "lust", "explo", "door", "peek", "camp") var tutorial: String = "combat"

## Temps minimum d'affichage d'une bulle (s) : un double-clic ne saute rien.
const MIN_PAGE_TIME := 0.25
const TEXTS := preload("res://lvl/Tuto/tutorial_texts.gd")
const FONT := preload("res://UI/Euphorigenic.otf")
const FONT_SIZE := 32
const TITLE_SIZE := 24
## Largeur max du texte avant retour à la ligne.
const MAX_TEXT_WIDTH := 460.0
const PAD := Vector2(24, 14)
const LINE := 3.0
## Distance entre la bulle et l'élément montré, demi-largeur de la flèche.
const GAP := 46.0
const TAIL := 15.0
## Hauteur entre le centre de la tête d'un personnage et la pointe.
const HEAD := 62.0
## Marge entre la bulle et les bords de l'écran.
const MARGIN := 20.0

@onready var ButtonShowTuto = get_node_or_null("../ShowTuto")
var gm : GameManager
## Déjà joué dans cette scène (cf. CombatManager).
var played := false
var _origin: Node = null
var _step := 0
var _step_msec := 0
var _bubble: Control
var _title: Label
var _count: Label
var _text: Label
var _style: DialogueBubbleStyle
var _tip := Vector2.ZERO
var _side := ""
var _pop: Tween

func _ready() -> void:
	_origin = get_parent()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_bubble()
	visibility_changed.connect(_on_visibility_changed)
	if ButtonShowTuto != null:
		ButtonShowTuto.connect("button_down",showTuto)
	gm = get_tree().root.get_node("GameManager") as GameManager
	if gm.current_room_Ressource.ennemikilled==true:
		self.visible= false
	call_deferred("_lift_above_hud")
	if visible:
		_on_visibility_changed()

var _list: Array = []

func _steps() -> Array:
	return _list

func _on_visibility_changed() -> void:
	if visible:
		played = true
		# Une bulle "optional" est sautée si son élément n'est pas à l'écran.
		_list = TEXTS.STEPS.get(tutorial, []).filter(func(s):
			return not s.get("optional", false) or _target_rect(s.get("at", "")).size.x >= 0.0)
		_show_step(0)

func _show_step(i: int) -> void:
	_step = i
	_step_msec = Time.get_ticks_msec()
	if i >= _steps().size():
		hideTuto.call_deferred()
		return
	_title.text = TEXTS.TITLES.get(tutorial, "")
	_count.text = "%d / %d" % [i + 1, _steps().size()]
	_text.text = _steps()[i].text
	_layout_bubble()
	_place_bubble()
	if _pop != null:
		_pop.kill()
	_bubble.modulate.a = 0.0
	_pop = create_tween()
	_pop.tween_property(_bubble, "modulate:a", 1.0, 0.15)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if Time.get_ticks_msec() - _step_msec < MIN_PAGE_TIME * 1000.0:
			return
		if _step + 1 < _steps().size():
			_show_step(_step + 1)
		else:
			hideTuto()

func hideTuto():
	if not visible:
		return
	self.visible= false
	GameState.Pause=false
	closed.emit()
func showTuto():
	self.visible= true

func _process(_delta):
	if self.visible:
		GameState.Pause=true
		# L'élément montré peut bouger (caméra, personnage qui respire…).
		_place_bubble()


# ── Bulle ──

func _build_bubble() -> void:
	_style = Bark.style_for("")
	_bubble = Control.new()
	_bubble.name = "Bubble"
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.draw.connect(_draw_bubble)
	add_child(_bubble)
	_title = _make_label(TITLE_SIZE, _style.border)
	_count = _make_label(TITLE_SIZE, _style.border)
	_text = _make_label(FONT_SIZE, _style.text_color)

func _make_label(font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	_bubble.add_child(l)
	return l

## Taille de la bulle selon son texte.
func _layout_bubble() -> void:
	var head_w := _title.get_minimum_size().x + _count.get_minimum_size().x + 40.0
	_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	var w := maxf(minf(_text.get_minimum_size().x + 2.0, MAX_TEXT_WIDTH), head_w)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size = Vector2(w, 0)
	var head_h := _title.get_minimum_size().y
	_title.position = PAD
	_title.size = _title.get_minimum_size()
	_count.size = _count.get_minimum_size()
	_count.position = Vector2(PAD.x + w - _count.size.x, PAD.y)
	_text.position = Vector2(PAD.x, PAD.y + head_h + 4.0)
	_text.size = Vector2(w, _text.get_minimum_size().y)
	_bubble.size = Vector2(w + PAD.x * 2.0, _text.position.y + _text.size.y + PAD.y)

func _place_bubble() -> void:
	if _step >= _steps().size():
		return
	var step: Dictionary = _steps()[_step]
	var screen := get_viewport_rect().size
	size = screen
	var target := _target_rect(step.get("at", ""))
	if target.size.x < 0.0:
		# Élément introuvable : bulle au centre, sans flèche.
		_side = ""
		_bubble.position = ((screen - _bubble.size) * 0.5).round()
		_bubble.queue_redraw()
		return
	_side = step.get("side", "up" if target.get_center().y > screen.y * 0.5 else "down")
	var spot := Vector2(0.5, 0.5)
	match _side:
		"up": spot.y = 0.0
		"down": spot.y = 1.0
		"left": spot.x = 0.0
		"right": spot.x = 1.0
	spot = step.get("spot", spot)
	_tip = (target.position + target.size * spot).clamp(Vector2(8, 8), screen - Vector2(8, 8))
	var b := _bubble.size
	var pos := _tip - b * 0.5
	match _side:
		"up": pos.y = _tip.y - GAP - b.y
		"down": pos.y = _tip.y + GAP
		"left": pos.x = _tip.x - GAP - b.x
		"right": pos.x = _tip.x + GAP
	_bubble.position = pos.clamp(Vector2(MARGIN, MARGIN), screen - b - Vector2(MARGIN, MARGIN)).round()
	_bubble.queue_redraw()

func _draw_bubble() -> void:
	var r := Rect2(Vector2.ZERO, _bubble.size)
	var sb := Bark.bubble_box(_style)
	sb.set_border_width_all(int(LINE))
	sb.set_corner_radius_all(10)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10
	_bubble.draw_style_box(sb, r)
	if _side == "":
		return
	# Flèche : base sur le bord tourné vers l'élément, pointe dessus.
	var tip := _tip - _bubble.position
	var out := {"up": Vector2.DOWN, "down": Vector2.UP, "left": Vector2.RIGHT, "right": Vector2.LEFT}[_side] as Vector2
	var along := Vector2(absf(out.y), absf(out.x))
	var room := TAIL + 14.0
	var base := Vector2(clampf(tip.x, room, r.size.x - room), clampf(tip.y, room, r.size.y - room))
	if out.y != 0.0:
		base.y = r.size.y if out.y > 0.0 else 0.0
	else:
		base.x = r.size.x if out.x > 0.0 else 0.0
	# La base entre dans la bulle de l'épaisseur du bord, pour l'ouvrir.
	var p1 := base - along * TAIL - out * LINE
	var p2 := base + along * TAIL - out * LINE
	_bubble.draw_colored_polygon(PackedVector2Array([p1, p2, tip]), _style.fill)
	_bubble.draw_polyline(PackedVector2Array([p1 + out * LINE * 0.5, tip, p2 + out * LINE * 0.5]), _style.border, LINE, true)


# ── Élément montré ──

const NOT_FOUND := Rect2(0, 0, -1, -1)

## Rectangle à l'écran de l'élément `at` (cf. tutorial_texts.gd).
func _target_rect(at) -> Rect2:
	if at is Array:
		for a in at:
			var found := _target_rect(a)
			if found.size.x >= 0.0:
				return found
		return NOT_FOUND
	var key := String(at)
	if key.begins_with("@"):
		var xy := key.substr(1).split_floats(",")
		return Rect2(xy[0], xy[1], 0, 0)
	if key == "enemy" or key == "hero" or key.begins_with("hero:"):
		return _chara_rect(key)
	if key == "object":
		# Objet à fouiller de la salle (coffre, autel…).
		var holder := _find("ExplorationManager/Interactable")
		if holder == null or holder.get_child_count() == 0:
			return NOT_FOUND
		return _node_rect(holder.get_child(0).get_node_or_null("Sprite2D"))
	if key == "mapdoor":
		return _map_door_rect()
	if key.begins_with("skill:"):
		var panel := _find("ActionPanel")
		for b in panel.get_children() if panel != null else []:
			# Actiontext : infobulle du bouton, nom entre balises BBCode.
			if not b.is_queued_for_deletion() and str(b.get("Actiontext")).contains("]" + key.substr(6) + "["):
				return _node_rect(b)
		return NOT_FOUND
	return _node_rect(_find(key))

## Cherche `path` depuis la scène d'origine, en remontant vers la racine.
func _find(path: String) -> Node:
	if path.begins_with("/"):
		return gm.get_node_or_null(path.substr(1))
	var from := _origin
	while is_instance_valid(from) and from != get_tree().root:
		for p in [path, "CombatInterface/" + path]:
			var n := from.get_node_or_null(p)
			if n != null:
				return n
		from = from.get_parent()
	return null

## Une porte de la mini-carte qu'on peut cliquer (vers une salle inexplorée).
func _map_door_rect() -> Rect2:
	var map := _find("SubViewportContainer/SubViewport/map")
	var box := _find("SubViewportContainer") as Control
	if map == null or box == null:
		return NOT_FOUND
	var frame := box.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, box.size)
	for d in map.Doors:
		if d.button.disabled or not d.is_reachable():
			continue
		for id in d.connectedRooms:
			var room := gm.get_room_by_id(id)
			if room != null and not room.explored:
				var r := _node_rect(d)
				if frame.encloses(r):
					return r
	return NOT_FOUND

func _chara_rect(key: String) -> Rect2:
	var cm := get_tree().get_first_node_in_group("combat_manager")
	if cm == null:
		return NOT_FOUND
	var best = null
	for c in (cm.enemies if key == "enemy" else cm.heroes):
		if not is_instance_valid(c) or c.dead:
			continue
		if key.contains(":"):
			if c.characterData.Charaname == key.get_slice(":", 1):
				best = c
		# Le plus avancé : le plus proche du milieu de l'écran.
		elif best == null or absf(c.global_position.x - 960.0) < absf(best.global_position.x - 960.0):
			best = c
	if best == null:
		return NOT_FOUND
	# Juste au-dessus de la tête, comme les barks.
	return Rect2(best.get_global_transform_with_canvas() * best.head_center() - Vector2(0, HEAD), Vector2.ZERO)

func _node_rect(n: Node) -> Rect2:
	var item := n as CanvasItem
	if item == null or not item.is_visible_in_tree():
		return NOT_FOUND
	var r := Rect2()
	if item is Control:
		r.size = (item as Control).size
	elif item is Sprite2D:
		r = _opaque_rect(item as Sprite2D)
	r = item.get_global_transform_with_canvas() * r
	# Élément dans une sous-vue (peek) : place de cette vue à l'écran.
	var box := item.get_viewport().get_parent() as SubViewportContainer
	if box != null:
		r = box.get_global_transform_with_canvas() * r
	return r

var _opaque := {}

## Partie dessinée d'une image, sans ses marges transparentes.
func _opaque_rect(s: Sprite2D) -> Rect2:
	var full := s.get_rect()
	if s.texture == null or s.region_enabled or s.hframes * s.vframes > 1:
		return full
	if not _opaque.has(s.texture):
		var img := s.texture.get_image()
		if img != null and img.is_compressed() and img.decompress() != OK:
			img = null
		_opaque[s.texture] = Rect2(img.get_used_rect()) if img != null else Rect2(Vector2.ZERO, full.size)
	var used: Rect2 = _opaque[s.texture]
	if s.flip_h:
		used.position.x = full.size.x - used.end.x
	return Rect2(full.position + used.position, used.size)


## Le HUD du GameManager (bouton journal…) vit dans un CanvasLayer (couche
## 11) dessiné par-dessus toute la scène. Le tutoriel passe dans sa propre
## couche, juste au-dessus de celle-là (même numéro, rangée après), et sous
## le fondu de SceneTransition (couche 12). La couche est libérée avec la
## scène d'origine.
func _lift_above_hud() -> void:
	var gm_node := get_tree().root.get_node_or_null("GameManager")
	var origin := get_parent()
	if gm_node == null or origin == null:
		return
	var save_layer := gm_node.get_node_or_null("SaveLayer") as CanvasLayer
	var layer := CanvasLayer.new()
	layer.name = "TutoLayer"
	layer.layer = save_layer.layer if save_layer != null else 11
	gm_node.add_child(layer)
	if save_layer != null:
		gm_node.move_child(layer, save_layer.get_index() + 1)
	reparent(layer, false)
	scale = Vector2.ONE
	position = Vector2.ZERO
	origin.tree_exiting.connect(layer.queue_free)
