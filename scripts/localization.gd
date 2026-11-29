extends Node
## Lightweight localisation table. Falls back to English for missing keys.

const STRINGS := {
	"en": {
		"title": "MARBLE MAZE 3D", "subtitle": "TILT · ROLL · CONQUER",
		"play": "PLAY", "single": "SINGLE MAZE", "dual": "DUAL MAZE",
		"levels": "LEVEL SELECT", "settings": "SETTINGS", "how": "HOW TO PLAY",
		"exit": "EXIT", "back": "BACK", "resume": "RESUME", "restart": "RESTART",
		"main_menu": "MAIN MENU", "pause": "PAUSED", "victory": "LEVEL COMPLETE",
		"next": "NEXT LEVEL", "replay": "REPLAY", "best": "BEST",
		"time": "TIME", "stars": "STARS", "level": "LEVEL", "calibrate": "CALIBRATE",
		"beginner": "BEGINNER", "easy": "EASY", "medium": "MEDIUM", "hard": "HARD",
		"expert": "EXPERT", "extreme": "EXTREME", "locked": "LOCKED",
		"sensor": "GYRO", "touch": "TOUCH", "both_marbles": "BOTH MARBLES HOME",
		"instructions": "Tilt your phone to roll the steel marble. Guide it through the wooden labyrinth and drop it into the glowing centre hole. Avoid the dark penalty holes. In DUAL MAZE, control two marbles at once — both must reach their own goal."
	},
	"es": {
		"title": "MARBLE MAZE 3D", "subtitle": "INCLINA · RUEDA · VENCE",
		"play": "JUGAR", "single": "LABERINTO SIMPLE", "dual": "DOBLE LABERINTO",
		"levels": "ELEGIR NIVEL", "settings": "AJUSTES", "how": "CÓMO JUGAR",
		"exit": "SALIR", "back": "ATRÁS", "resume": "CONTINUAR", "restart": "REINICIAR",
		"main_menu": "MENÚ PRINCIPAL", "pause": "PAUSA", "victory": "NIVEL COMPLETADO",
		"next": "SIGUIENTE", "replay": "REPETIR", "best": "MEJOR",
		"time": "TIEMPO", "stars": "ESTRELLAS", "level": "NIVEL", "calibrate": "CALIBRAR",
		"beginner": "PRINCIPIANTE", "easy": "FÁCIL", "medium": "MEDIO", "hard": "DIFÍCIL",
		"expert": "EXPERTO", "extreme": "EXTREMO", "locked": "BLOQUEADO",
		"sensor": "GIROSCOPIO", "touch": "TÁCTIL", "both_marbles": "DOS BOLAS EN META",
		"instructions": "Inclina el teléfono para rodar la bola de acero. Evita los agujeros oscuros. En DOBLE LABERINTO controla dos bolas a la vez: ambas deben llegar a su meta."
	},
	"fr": {
		"title": "MARBLE MAZE 3D", "subtitle": "INCLINEZ · ROULEZ · GAGNEZ",
		"play": "JOUER", "single": "LABYRINTHE SIMPLE", "dual": "DOUBLE LABYRINTHE",
		"levels": "CHOIX DU NIVEAU", "settings": "PARAMÈTRES", "how": "COMMENT JOUER",
		"exit": "QUITTER", "back": "RETOUR", "resume": "REPRENDRE", "restart": "RECOMMENCER",
		"main_menu": "MENU PRINCIPAL", "pause": "PAUSE", "victory": "NIVEAU TERMINÉ",
		"next": "SUIVANT", "replay": "REJOUER", "best": "MEILLEUR",
		"time": "TEMPS", "stars": "ÉTOILES", "level": "NIVEAU", "calibrate": "CALIBRER",
		"beginner": "DÉBUTANT", "easy": "FACILE", "medium": "MOYEN", "hard": "DIFFICILE",
		"expert": "EXPERT", "extreme": "EXTRÊME", "locked": "VERROUILLÉ",
		"sensor": "GYROSCOPE", "touch": "TACTILE", "both_marbles": "DEUX BILLES ARRIVÉES",
		"instructions": "Inclinez le téléphone pour rouler la bille d'acier. Évitez les trous sombres. En DOUBLE LABYRINTHE, gérez deux billes en même temps."
	},
	"de": {
		"title": "MARBLE MAZE 3D", "subtitle": "NEIGEN · ROLLEN · GEWINNEN",
		"play": "SPIELEN", "single": "EINFACHES LABYRINTH", "dual": "DOPPELTES LABYRINTH",
		"levels": "LEVEL AUSWAHL", "settings": "EINSTELLUNGEN", "how": "SPIELANLEITUNG",
		"exit": "BEENDEN", "back": "ZURÜCK", "resume": "WEITER", "restart": "NEUSTART",
		"main_menu": "HAUPTMENÜ", "pause": "PAUSE", "victory": "LEVEL ABGESCHLOSSEN",
		"next": "NÄCHSTES LEVEL", "replay": "ERNEUT", "best": "BESTZEIT",
		"time": "ZEIT", "stars": "STERNE", "level": "LEVEL", "calibrate": "KALIBRIEREN",
		"beginner": "ANFÄNGER", "easy": "LEICHT", "medium": "MITTEL", "hard": "SCHWER",
		"expert": "EXPERTE", "extreme": "EXTREM", "locked": "GESPERRT",
		"sensor": "GYROSKOP", "touch": "TOUCH", "both_marbles": "BEIDE KUGELN IM ZIEL",
		"instructions": "Neige das Handy, um die Stahlkugel zu rollen. Vermeide die dunklen Löcher. Im DOPPELTEN LABYRINTH steuerst du zwei Kugeln gleichzeitig."
	},
}

var language := "en"

func _ready() -> void:
	language = String(SaveManager.get_setting("language", "en"))

func set_language(code: String) -> void:
	language = code
	SaveManager.set_setting("language", code)

func t(key: String) -> String:
	var table: Dictionary = STRINGS.get(language, STRINGS["en"])
	return String(table.get(key, (STRINGS["en"] as Dictionary).get(key, key)))

func difficulty_name(index: int) -> String:
	return [t("beginner"), t("easy"), t("medium"), t("hard"), t("expert"), t("extreme")][clampi(index, 0, 5)]
