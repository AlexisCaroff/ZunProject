class_name RoomResource
extends Resource

@export var room_id: String = ""   # identifiant unique de la salle
@export var position_on_map: int
## Salle de la mini-carte sur laquelle afficher celle-ci, quand elle n'y a pas
## son propre dessin (ex. le combat du tuto, qui se passe dans le jardin
## d'arrivée, « Salle0 »). Vide = room_id.
@export var map_room_id: String = ""
@export var door_scene: PackedScene
@export var Blocked_door_scene: PackedScene
@export var door_scene_History: HistoryScene
@export var before_combat_Animatic_scene: Animatic
@export var before_combat_scene_History: HistoryScene
@export var combat_scene: PackedScene
@export var Post_combat_scene_History: HistoryScene
@export var exploration_scene: PackedScene
@export var exploration_scene_history: HistoryScene
@export var encounter: Resource  # Encounter.tres
@export var CanCamp: bool = false
## On entre dans la salle sans passer par sa porte (combat ou exploration
## directement). Hall1 : le premier contact suit l'entrée dans le donjon.
@export var skip_door: bool = false
## Après la victoire, on va à la porte de cette salle au lieu de
## l'exploration (salle de combat du tutoriel, sans exploration propre).
@export var after_combat_room_id: String = ""
## Combat du tutoriel : jauges de lust masquées jusqu'au premier gain de lust
## d'un héros, qui met le combat en pause et lance ce dialogue (une fois).
@export var combat_lust_tutorial: HistoryScene
## Charaname de l'ennemi dont la première action lance ce dialogue.
@export var lust_tutorial_after: String = ""
## Pendant ce combat, cet ennemi utilise toujours cette compétence sur ce
## héros (Charaname) quand il le peut.
@export var lust_tutorial_skill: String = ""
@export var lust_tutorial_target: String = ""
@export var connected_room_ids: Array[String] = []
@export var blocked_room_ids: Array[String] = []
@export var explored: bool = false
@export var ennemikilled: bool = false
@export var CampDone: bool = false
@export var interactable: InteractableObjectResource
@export var keyName: String = ""
@export var locked: bool = false
var connected_rooms: Array[String]

# ════════════════════════════════════════════════════════════════════
#  ÉTAT PERSISTANT DE LA SALLE
#  Ces flags survivent au queue_free() de la scène et sont restaurés
#  au prochain chargement. Ne pas les exposer comme @export sauf si
#  tu veux pouvoir pré-régler une salle déjà "vue" dans l'inspecteur.
# ════════════════════════════════════════════════════════════════════

## True une fois que l'historyScene de l'exploration a été lue.
var exploration_history_played: bool = false
## Idem pour les autres histories (ajoute selon tes besoins).
var door_history_played: bool = false
## Salle vue par un peek depuis sa porte : la mini-carte la montre à demi
## (opacité 50 %) tant qu'elle n'est pas explorée.
var peeked: bool = false
## Coffre piégé de la salle : -1 pas encore tiré, 0 sûr, 1 piégé (le slime
## attend), 2 piège déjà déclenché. Cf. GameManager.roll_chest_traps().
var chest_trap_state: int = -1
var before_combat_history_played: bool = false
var post_combat_history_played: bool = false

## True quand le joueur a déjà interagi avec l'objet de la salle
## (coffre fouillé, etc.) → bouton disabled au prochain chargement.
var interactable_used: bool = false
## True si l'interaction a fait passer le sprite à l'état "ouvert".
var interactable_opened: bool = false
## Le dialogue de l'objet interactif a déjà été joué : on passe directement
## aux choix les fois suivantes (après un « leave »).
var interactable_dialogue_seen: bool = false


## Reset complet de l'état runtime — à appeler au début d'une nouvelle
## partie (sinon les flags persistent entre runs en éditeur car les
## Resources restent en mémoire).
func reset_runtime_state() -> void:
	explored = false
	ennemikilled = false
	CampDone = false
	exploration_history_played = false
	door_history_played = false
	peeked = false
	chest_trap_state = -1
	before_combat_history_played = false
	post_combat_history_played = false
	interactable_used = false
	interactable_opened = false
	interactable_dialogue_seen = false
