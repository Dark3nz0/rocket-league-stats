"""Every sentence the bot says, in one place (the group writes in Spanish). Edit here to change wording or language."""
NOT_ALLOWED = "Solo puedo contestar consultas a quien no esta en la lista. Usa !ayuda."
NO_OPEN = "No hay partido abierto. Manda la foto o usa !nuevo."
OPENED = "Partido abierto para {day}. Presentes: {present}."
CANCELLED = "Partido descartado."
SAVED = "Guardado: partido {id}, {blue} {bs}-{os} {orange}{extra}"
UNKNOWN_CMD = "No conozco ese comando. Usa !ayuda."
UNDONE = "Partido {id} borrado (se puede restaurar)."
NOTHING_TO_UNDO = "No hay nada que deshacer."
HELP = """**Escribir (lista blanca)**
`!nuevo` `!azul Hugo Pp Fabri` `!naranja Krane Mayin` `!equipo azul Los Betozz` `!marcador 3-2` `!ganador azul` `!modo 3v3` `!extra` `!mz azul` `!nota texto`
`!stats Hugo 2 1 3 5 1200` (goles asist salv tiros puntos) `!goles` `!asist` `!salv` `!tiros` `!puntos` `!autogol Hugo 1` `!mvp Hugo` `!bot azul 1` `!quitar Hugo`
`!final` `!campeon "Nombre"` `!ok` `!cancelar` `!deshacer` `!borrar <id>`
`!aqui Hugo Mayin` `!seva Hugo` `!invitado Rafa` `!fecha 2026-12-10`
**Consultas (todos)**
`!ver` `!quienes` `!partidos` `!borradores` `!resumen` `!previa` `!previa A vs B` `!finales equipo` `!finales A vs B` `!historial A vs B` `!duelo Hugo vs Krane`
Equipos: nombre (`Los Betozz`) o jugadores (`Hugo Pp Fabri`). La foto va en el canal; se agrega al partido abierto."""
