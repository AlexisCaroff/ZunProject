extends RefCounted


#    text : le texte de la bulle.
#    at   : l'élément montré par la flèche. Chemin d'un nœud de la scène, ou :
#             "hero"            un héros debout (le plus avancé)
#             "hero:Priestess"  ce héros
#             "enemy"           un ennemi debout (le plus avancé)
#             "skill:Flirt"     le bouton de cette compétence de camp
#             "/SaveLayer/…"    un nœud du GameManager (journal)
#             "@1560,900"       un point de l'écran (1920 × 1080)
#           Une liste est essayée dans l'ordre : le premier visible est montré.
#    side : place de la bulle par rapport à l'élément : "up", "down",
#           "left" ou "right". Facultatif : au-dessus ou en dessous.
#    spot : point visé dans l'élément, de (0,0) coin haut-gauche à (1,1)
#           coin bas-droit. Facultatif : le bord tourné vers la bulle.

const TITLES := {
	"combat": "Combat",
	"lust": "Lust",
	"explo": "Exploration",
	"door": "Doors",
	"peek": "Peeking",
	"camp": "Camping",
}

const STEPS := {
	"combat": [
		{"text": "Combat revolves around two resources: stamina and cooldowns.",
			"at": "CanvasLayer/StaminaProgressBar", "side": "up"},
		{"text": "Character actions have a cooldown.\nEach character also has a refresh action which affects this resource.",
			"at": "CanvasLayer/ActionPanel", "side": "up"},
		{"text": "If a character's stamina falls to 0, they become vulnerable and will be bonked out if hit again.",
			"at": "enemy", "side": "up"},
		{"text": "If left alone, they can be revived, or stand up again on their own after a while.",
			"at": "enemy", "side": "up"},
		{"text": "Any enemy that has been bonked out has a chance to drop loot after the fight.",
			"at": "enemy", "side": "up"},
		{"text": "If a party member is bonked out, they will regain consciousness if you win the fight.",
			"at": "hero", "side": "up"},
		{"text": "This is the initiative list.",
			"at": "@1430,130", "side": "down"},
		{"text": "Map, inventory, enemy stats and cards can be found here.",
			"at": "@1735,790", "side": "up"},
		{"text": "Journal and menu.",
			"at": "@90,112", "side": "down"},
	],
	"lust": [
		{"text": "Some enemies and situations will excite your characters and cause them to gain lust.",
			"at": "CanvasLayer/LustProgressBar", "side": "right"},
		{"text": "If a character's lust meter maxes out, they will go into a frenzy, making you lose control of them.\nThey will cause trouble for your party until they calm down.",
			"at": "hero:Priestess", "side": "up"},
		{"text": "You can reduce an ally's lust by different means.\nFor example, the Priestess can whip her allies.",
			"at": "hero:Priestess", "side": "up"},
		{"text": "Lust can also be managed in exploration.",
			"at": "CanvasLayer/LustProgressBar", "side": "right"},
	],
	"explo": [
		{"text": "Once a room is cleared, you can explore.\nClick on a character or their portrait to select them.",
			"at": "charaPortraitFrame1", "side": "up"},
		{"text": "Some objects can be searched. Click on them to investigate.",
			"at": "object", "side": "up", "optional": true},
		{"text": "Select the Priestess to whip a party member: it lowers their lust, but adds guilt and costs them stamina.\nOnce per character in each room.",
			"at": "ExploSkillButton", "side": "left"},
		{"text": "Swap the places of two characters. They will start the next fight in these positions.",
			"at": "ExploSkillButtonMove", "side": "left"},
		{"text": "This is the map. The marker shows where your party is.",
			"at": "SubViewportContainer/SubViewport/map/Position", "side": "up"},
		{"text": "Hold left click and drag to move around the map.\nUse the mouse wheel to zoom in and out.",
			"at": "SubViewportContainer", "side": "up"},
		{"text": "Click on a door on the map to go straight to it.\nOnly doors leading to an unexplored room can be used. The ones you already went through are darker.",
			"at": ["mapdoor", "SubViewportContainer"], "side": "left"},
	],
	"door": [
		{"text": "Before going into the next room, you can try to peek through the door to see what waits beyond.",
			"at": ["peekButton", "Door"], "side": "left"},
		{"text": "If you can spot all enemies in the next room fast enough, you can ambush them.\nIf you fail, your party will be the ones ambushed!",
			"at": ["peekButton", "Door"], "side": "left"},
		{"text": "Characters can be selected by clicking on them or their portrait.\nThe selected character is the one peeking. Some kinks give advantages to peeking. ",
			"at": "charaPortraitFrame1", "side": "up"},
		{"text": "The map shows which room you are in and which door you are looking at.",
			"at": "@1563,850", "side": "up"},
	],
	"peek": [
		{"text": "Peek into the room by sliding the mouse left or right.",
			"at": "SubViewportContainer/SubViewport/peek/Crosshair", "side": "right"},
		{"text": "Enemies that have been identified will light up with an icon.",
			"at": "SubViewportContainer/SubViewport/peek/Crosshair", "side": "right"},
		{"text": "The timer indicates how long you have before being discovered.",
			"at": "SubViewportContainer/SubViewport/peek/ProgressBar", "side": "right"},
		{"text": "If you are not sure you'll succeed, you can enter before being discovered to avoid being ambushed.",
			"at": "Door/DoorText", "side": "up"},
	],
	"camp": [
		{"text": "In the camp, your characters can rest and interact.\nEach action costs points.",
			"at": "Box2", "side": "down"},
		{"text": "Masturbate: lowers lust a little.",
			"at": "skill:Masturbate", "side": "up"},
		{"text": "Chat: converse with another character, advance their storyline.",
			"at": "skill:Dialogue", "side": "up"},
		{"text": "Flirt: start a sex scene between two characters. Lowers lust a lot.",
			"at": "skill:Flirt", "side": "up"},
		{"text": "Some characters have specific camp skills. These will appear here.",
			"at": "@780,890", "side": "up"},
		{"text": "Sex scenes can only be unlocked with enough affinity between characters.",
			"at": "CharactersPanelAffinity", "side": "down"},
		{"text": "All sexual scenes happen in the tent.",
			"at": "Tente", "side": "right", "spot": Vector2(0.72, 0.45)},
		{"text": "Mousing over the tent will show an animation of the scene.\nClicking on the tent will show the scene and story.",
			"at": "Tente", "side": "right", "spot": Vector2(0.72, 0.45)},
		{"text": "During camp, you can use affinity cards to help characters grow closer.",
			"at": "@1470,840", "side": "up"},
		{"text": "Some are usable only by a specific character, others by any party member. They also cost points.",
			"at": "@1470,840", "side": "up"},
	],
}
