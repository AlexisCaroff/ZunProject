extends CampEffect
class_name CraftPotionCampEffect

# Make potion (Chasseur) : fabrique `count` exemplaires d'une potion et les
# range dans le sac (GameManager.add_to_inventory, qui empile avec les
# potions identiques).
# Au clic sur la compétence, le camp ouvre un cadre au-dessus du bouton pour
# choisir parmi `potions` (Campement._open_potion_picker) ; le choix est mis
# dans `chosen` juste avant que la compétence s'applique.
# La compétence vise toute l'équipe pour se lancer sans choisir de cible :
# l'effet n'agit qu'une fois, sur le lanceur.

## Potions que le personnage sait fabriquer.
@export var potions: Array[Potion] = []
@export var count: int = 1

## Potion choisie dans le cadre de sélection.
var chosen: Potion


func apply(user: CharaCamp, target: CharaCamp):
	if user == null or target != user:
		return
	var p := chosen if chosen != null else (potions[0] if not potions.is_empty() else null)
	if p == null:
		return
	var gm := user.get_tree().root.get_node_or_null("GameManager") as GameManager
	if gm == null:
		return
	gm.add_to_inventory(Potion.make(p, max(1, count)))
	chosen = null
