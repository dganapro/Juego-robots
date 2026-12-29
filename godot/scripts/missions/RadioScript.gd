class_name RadioScript
extends RefCounted
## Textos de la radio del escuadrón: quién habla y qué dice. Para cambiar la historia, solo se
## toca este archivo. Frases cortas: se leen en plena pelea.

const RIVAS := {"name": "COMANDANTE RIVAS", "color": Color(1.0, 0.72, 0.35)}
const LUMA := {"name": "LUMA · INGENIERÍA", "color": Color(0.5, 0.91, 1.0)}
const COLOSO := {"name": "SEÑAL DESCONOCIDA", "color": Color(1.0, 0.35, 0.28)}

const LINES: Dictionary = {
	"intro": [[RIVAS, "Escuadrón Gaviota, el Sector 7 cayó esta madrugada. Somos los únicos que quedan en pie."],
		[LUMA, "Esos cuerpos llevan piezas de nuestros propios mechas. Alguien los está armando."]],
	"sweep_start": [[RIVAS, "Limpia el centro primero. Después te marco el siguiente sector."]],
	"sweep_far": [[RIVAS, "La horda se repartió por los distritos. Sigue el marcador y despeja uno por uno."]],
	"sweep_next": [[RIVAS, "Sector limpio. Transfórmate y ve al siguiente."]],
	"relay_start": [[LUMA, "Hay un repetidor flotando sobre el sector: desde ahí los guían. ¡Derríbalo!"]],
	"relay_low": [[LUMA, "El repetidor pierde altura. Ahora lo alcanza cualquiera."]],
	"sweep_done": [[RIVAS, "Sectores despejados. Buen trabajo, Gaviota."]],
	"defend_start": [[LUMA, "¡Van por el reactor de la planta norte! Si cae, la ciudad se queda sin escudo."],
		[RIVAS, "Sigue el marcador y mantén el reactor en pie."]],
	"defend_active": [[LUMA, "Estás en posición. Ya vienen por todos lados."]],
	"defend_half": [[LUMA, "El reactor está a la mitad. ¡Sácalos de ahí!"]],
	"defend_low": [[LUMA, "¡Un golpe más y perdemos el reactor!"]],
	"defend_lost": [[RIVAS, "Perdimos el reactor. Reagrúpense: lo intentamos otra vez."]],
	"defend_done": [[RIVAS, "Reactor a salvo. Buen trabajo, Gaviota."],
		[LUMA, "Hay algo raro: en la pelea se llevaron un núcleo."]],
	"chase_start": [[LUMA, "Ese transporte lleva el núcleo robado. Va por la ronda y no piensa parar."],
		[RIVAS, "A pie no lo alcanzas. ¡Transfórmate!"]],
	"chase_half": [[RIVAS, "Ya echa humo. ¡No lo sueltes!"]],
	"chase_tire": [[LUMA, "Reventó una rueda. Es tu oportunidad."]],
	"chase_done": [[RIVAS, "Transporte destruido."],
		[LUMA, "Recuperé el registro del núcleo: tres balizas llaman a la horda desde las azoteas."]],
	"beacons_start": [[LUMA, "Cada baliza tiene una cúpula que frena los disparos. Entra en ella y rómpela de cerca."]],
	"beacons_shield": [[LUMA, "Desde fuera casi no le haces daño. ¡Métete en la cúpula!"]],
	"beacons_open": [[LUMA, "Las cúpulas se agotaron. Aléjate y dispárales desde donde las veas."]],
	"beacons_one": [[RIVAS, "Una menos."]],
	"beacons_two": [[RIVAS, "Queda una sola baliza."]],
	"beacons_done": [[LUMA, "Señal cortada... Espera. Algo enorme respondió antes de apagarse."]],
	"boss_start": [[COLOSO, "GA-VIO-TA. UN-ID-AD CE-RO. DE-VUEL-VE EL CUER-PO."],
		[LUMA, "Es el prototipo que perdimos hace un año. Rompe sus partes, una por una."]],
	"boss_2": [[LUMA, "¡Está derramando ácido! Sal del suelo o muévete."]],
	"boss_3": [[RIVAS, "¡Ya casi! Todo lo que tengas, ahora."]],
	"boss_done": [[RIVAS, "El Coloso cayó. El Sector 7 vuelve a ser nuestro."],
		[LUMA, "Su núcleo sigue transmitiendo... y alguien le está contestando."]],
	"low_health": [[LUMA, "Tu blindaje no aguanta más. Busca núcleos verdes."]],
}

static func lines(id: String) -> Array:
	return LINES.get(id, [])

## Lo que tarda en leerse (s): unos 17 caracteres por segundo, con un mínimo.
static func reading_time(text: String) -> float:
	return clampf(1.6 + text.length() / 17.0, 2.8, 7.5)
