extends CampEffect
class_name IdentifyCampEffect

# Assessment (Mystique) : identifie tout l'équipement du groupe, sac et
# objets portés. Les objets corrompus révèlent leur corruption, leur effet
# maudit et leurs bonus négatifs dans l'infobulle (cf. GameManager.
# identify_all_items, InventoryUI.show_tooltip).
# La compétence vise toute l'équipe pour se lancer sans choisir de cible :
# l'effet n'agit qu'une fois, sur le lanceur.

func apply(user: CharaCamp, target: CharaCamp):
	if user == null or target != user:
		return
	var gm := user.get_tree().root.get_node_or_null("GameManager") as GameManager
	if gm == null:
		return
	var before := gm.identified_items.size()
	var cursed := gm.identify_all_items()
	if not cursed.is_empty():
		var names: Array[String] = []
		for it in cursed:
			if not names.has(it.name):
				names.append(it.name)
		user.say("Corrupted: %s." % ", ".join(names), 4.0)
	elif gm.identified_items.size() == before:
		user.say("I have nothing new to examine.")
	else:
		user.say("Nothing here is corrupted.")
