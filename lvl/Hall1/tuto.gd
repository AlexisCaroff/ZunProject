extends Sprite2D
## Image de tutoriel plein écran : un clic passe à la page suivante, puis ferme.

## Émis quand la dernière page est refermée.
signal closed

## Pages affichées après l'image de départ (texture du nœud).
@export var next_pages: Array[Texture2D] = []
## Temps minimum d'affichage d'une page (s) : un double-clic ne saute rien.
const MIN_PAGE_TIME := 0.35

@onready var button =$HideTuto
@onready var ButtonShowTuto = get_node_or_null("../ShowTuto")
var _first_page: Texture2D
var _page := 0
var _page_msec := 0
var gm : GameManager
func _ready() -> void:
	_first_page = texture
	_page_msec = Time.get_ticks_msec()
	visibility_changed.connect(_on_visibility_changed)
	button.connect("button_down", _on_click)
	if ButtonShowTuto != null:
		ButtonShowTuto.connect("button_down",showTuto)
	gm = get_tree().root.get_node("GameManager") as GameManager
	if gm.current_room_Ressource.ennemikilled==true:
		self.visible= false
	call_deferred("_lift_above_hud")
func _on_visibility_changed() -> void:
	if visible:
		_page = 0
		texture = _first_page
		_page_msec = Time.get_ticks_msec()

func _on_click() -> void:
	if Time.get_ticks_msec() - _page_msec < MIN_PAGE_TIME * 1000.0:
		return
	if _page < next_pages.size():
		texture = next_pages[_page]
		_page += 1
		_page_msec = Time.get_ticks_msec()
		return
	hideTuto()

func hideTuto():
	self.visible= false
	GameState.Pause=false
	closed.emit()
func showTuto():
	self.visible= true

func _process(_delta):
	if self.visible:
		GameState.Pause=true


## Le HUD du GameManager (bouton journal…) vit dans un CanvasLayer (couche
## 11) dessiné par-dessus toute la scène. L'image de tutoriel passe dans sa
## propre couche, juste au-dessus de celle-là (même numéro, rangée après),
## et sous le fondu de SceneTransition (couche 12). La couche est libérée
## avec la scène d'origine.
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
	# Position et échelle à l'écran conservées (caméra et parents compris).
	var screen_xform := get_global_transform_with_canvas()
	reparent(layer, false)
	transform = screen_xform
	origin.tree_exiting.connect(layer.queue_free)
