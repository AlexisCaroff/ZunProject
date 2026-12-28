extends Control
class_name DialogueShield

# ════════════════════════════════════════════════════════════════════
#  ÉCRAN INVISIBLE PENDANT LES DIALOGUES
# ════════════════════════════════════════════════════════════════════
#  Tant qu'un dialogue (ou son choix) est affiché, un Control transparent
#  couvre tout l'écran : plus rien n'est survolé derrière, donc aucune
#  infobulle. Les dialogues avancent dans _input(), avant l'interface : ils
#  ne sont pas gênés.
#  Laisse passer la souris sur les boutons du dialogue (choix, passer,
#  fermer) et sur le journal (Save / Quit).
#  Créé et tenu à jour par ButtonJournal, qui suit déjà les dialogues.

## Boutons hors des interfaces de dialogue mais utiles pendant (croix de
## fermeture des scènes d'histoire).
const BUTTON_GROUP := "dialogue_button"

## Pour les infobulles qui lisent la position de la souris (buffUi.gd).
static var active := false

var _journal: ButtonJournal = null


static func install(journal: ButtonJournal) -> DialogueShield:
	var layer := CanvasLayer.new()
	layer.name = "DialogueShield"
	layer.layer = 127
	var shield := DialogueShield.new()
	shield._journal = journal
	shield.set_anchors_preset(Control.PRESET_FULL_RECT)
	shield.mouse_filter = Control.MOUSE_FILTER_STOP
	shield.visible = false
	layer.add_child(shield)
	journal.add_child(layer)
	return shield


func set_active(on: bool) -> void:
	if on == active and on == visible:
		return
	active = on
	visible = on
	# Survol recalculé tout de suite : l'infobulle déjà ouverte se ferme sans
	# attendre que la souris bouge.
	get_viewport().update_mouse_cursor_state()


func _exit_tree() -> void:
	active = false


func _has_point(point: Vector2) -> bool:
	if _journal != null and _journal.catches_click(point):
		return false
	for n in get_tree().get_nodes_in_group(BUTTON_GROUP):
		if _over_button(n, point):
			return false
	for n in get_tree().get_nodes_in_group(ButtonJournal.DIALOGUE_GROUP):
		if n is CanvasItem and (n as CanvasItem).is_visible_in_tree():
			for b in n.find_children("*", "BaseButton", true, false):
				if _over_button(b, point):
					return false
	return true


func _over_button(n: Node, point: Vector2) -> bool:
	var b := n as Control
	if b == null or not b.is_visible_in_tree():
		return false
	var local := b.get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, b.size).has_point(local)
