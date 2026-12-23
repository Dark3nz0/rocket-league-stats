"""Translations. One catalog per language, keys used by state.py and commands.py through t(). Set BOT_LANG=es|en.

Commands are Spanish by default; with BOT_LANG=en the English names in ALIASES also work (Spanish ones always do).
To add a language: add a catalog to CATALOGS (copy "en") and, if you want, aliases for the command names."""
import os

_lang = "es"

ALIASES = {
    "en": {
        "new": "nuevo", "teams": "equipos", "blue": "azul", "orange": "naranja", "team": "equipo", "score": "marcador", "winner": "ganador",
        "mode": "modo", "overtime": "extra", "comeback": "mz", "note": "nota", "goals": "goles", "assists": "asist",
        "saves": "salv", "shots": "tiros", "points": "puntos", "owngoal": "autogol", "remove": "quitar",
        "finalmatch": "final", "champion": "campeon", "cancel": "cancelar", "undo": "deshacer", "delete": "borrar",
        "here": "aqui", "left": "seva", "guest": "invitado", "date": "fecha", "show": "ver", "who": "quienes",
        "matches": "partidos", "drafts": "borradores", "summary": "resumen", "preview": "previa", "finals": "finales",
        "history": "historial", "duel": "duelo", "help": "ayuda", "photo": "foto", "photos": "fotos", "try": "probar",
    },
}
SIDE_WORDS = {"azul": "BLUE", "naranja": "ORANGE", "blue": "BLUE", "orange": "ORANGE"}

HELP_ES = [
    ("Escribir (solo lista blanca)", [
        ("!nuevo", "Abre un partido vacio para capturarlo a mano."),
        ("!azul Hugo Pp Fabri", "Jugadores del lado azul (reemplaza la lista); avisa si ese equipo ya tiene nombre."),
        ("!azul +Hugo -Pp", "Agrega o quita jugadores de un lado sin reescribir los demas (sirve igual con !naranja)."),
        ("!naranja Krane Mayin", "Jugadores del lado naranja."),
        ("!equipo azul Los Betozz", "Pone un lado por nombre de equipo (toma su alineacion)."),
        ("!equipos azul Los Betozz vs naranja Krane Mayin", "Los dos lados en una linea: color y luego nombre de equipo o jugadores."),
        ("!marcador 3-2", "Goles, azul-naranja."),
        ("!ganador azul", "Atajo cuando solo se sabe quien gano."),
        ("!modo 3v3", "Fuerza el modo (2v2, 3v3, 4v4) cuando los lados son dispares."),
        ("!extra", "Tiempo extra."),
        ("!mz", "Mazapan: el que perdio iba ganando (se infiere del marcador; ponlo antes)."),
        ("!nota texto", "Nota libre del partido."),
        ("!stats Hugo 2 1 3 5 1200", "Goles, asistencias, salvadas, tiros y puntos, en ese orden."),
        ("!goles Hugo 2", "Goles de un jugador."),
        ("!asist Hugo 1", "Asistencias de un jugador."),
        ("!salv Hugo 3", "Salvadas de un jugador."),
        ("!tiros Hugo 5", "Tiros de un jugador."),
        ("!puntos Hugo 1200", "Puntos de un jugador."),
        ("!autogol Hugo 1", "Autogoles de un jugador."),
        ("!mvp Hugo", "Marca el MVP del partido."),
        ("!bot azul 1", "Completa un lugar vacio con un bot."),
        ("!quitar Hugo", "Saca a un jugador del partido abierto."),
        ("!final", "Marca el partido como LA FINAL de la noche (no tiene que ver con la foto final)."),
        ("!foto", "La siguiente foto cuenta como foto final. Tambien puedes escribirlo junto con la foto."),
        ("!foto inicio", "La siguiente foto es la de inicio del juego: solo se usan nombres y lados."),
        ("!foto quitar", "Quita la ultima foto del partido abierto (por ejemplo, una equivocada)."),
        ("!campeon \"Nombre\"", "Nombre con el que se corona al campeon."),
        ("!probar", "Prueba el guardado sin guardar nada: muestra como quedaria el partido."),
        ("!ok", "Confirma y guarda el partido."),
        ("!cancelar", "Descarta el partido abierto."),
        ("!deshacer", "Borra (con opcion de restaurar) el ultimo partido que guardaste hoy."),
        ("!borrar 123", "Borra un partido guardado por id (ver !partidos)."),
        ("!aqui Hugo Mayin", "Quienes estan jugando ahora."),
        ("!seva Hugo", "Ya se fue; no se precarga en el siguiente partido."),
        ("!invitado Rafa", "Juega solo esta noche."),
        ("!fecha 2026-12-10", "Fecha de la noche (para capturar despues)."),
    ]),
    ("Consultas (todos)", [
        ("!ver", "Partido abierto: lados, marcador, jugadores, MVP, rosca, super rosca, mazapan, lo que falta y las diferencias entre lo escrito y las fotos."),
        ("!fotos", "Lista las fotos del partido abierto (inicio o final, leida o solo guardada)."),
        ("!quienes", "Quienes estan aqui esta noche."),
        ("!partidos", "Ultimos partidos de la noche con su id."),
        ("!borradores", "Partidos abiertos (borradores) y su estado."),
        ("!resumen", "Resumen de la noche: partidos, roscas, campeon, mejor y peor."),
        ("!previa", "Antes del partido: los dos lados abiertos, solo con la sesion de hoy."),
        ("!previa Hugo Pp vs Krane Mayin", "Lo mismo para cualquier par de equipos, solo hoy."),
        ("!finales Los Betozz", "Todas las estadisticas de un equipo, solo finales."),
        ("!finales A vs B", "Finales jugadas entre esos dos equipos."),
        ("!historial A vs B", "Historial completo entre dos equipos, todos los partidos."),
        ("!duelo Hugo vs Krane", "Cara a cara de dos jugadores (lados opuestos)."),
        ("!ayuda", "Esta lista."),
    ]),
]

CATALOGS = {
    "es": {
        "not_allowed": "Solo puedo contestar consultas a quien no esta en la lista. Usa !ayuda.",
        "no_open": "No hay partido abierto. Manda la foto o usa !nuevo.",
        "opened": "Partido abierto para {day}. Presentes: {present}.",
        "nobody_listed": "nadie anotado (!aqui)",
        "cancelled": "Partido descartado.",
        "dry_ok": "PRUEBA (no se guardo nada): {blue} {bs}-{os} {orange}. Jugadores: {players}. Usa !ok para guardarlo de verdad.",
        "dry_mode": "PRUEBA (no se guardo nada): {blue} {bs}-{os} {orange}. Jugadores: {players}. El bot esta en modo prueba y no guarda partidos; quien administra el bot debe apagar BOT_DRY_RUN.",
        "dry_crown": " Con este partido se coronaria a {label}.",
        "saved": "Guardado: partido {id}, {blue} {bs}-{os} {orange}{extra}",
        "extra_tag": " (extra)", "mz_of": " · mazapan de {side}", "rosca_of": " · rosca de {side}",
        "unknown_cmd": "No conozco ese comando. Usa !ayuda.",
        "bad_args": "No entendi los argumentos. Usa !ayuda.",
        "api_said": "La API dijo {status}: {detail}",
        "internal_error": "Algo fallo de mi lado (o la API no responde). Intenta de nuevo en un momento.",
        "photo_too_big": "Esa foto pesa demasiado (maximo 10 MB).",
        "undone": "Partido {id} borrado (se puede restaurar).",
        "nothing_to_undo": "No hay nada que deshacer.",
        "side_blue": "azul", "side_orange": "naranja", "Side_blue": "Azul", "Side_orange": "Naranja",
        "side_word": "El lado es 'azul' o 'naranja'.",
        "on_other_side": "{name} ya esta del otro lado.",
        "not_in_match": "{name} no esta en el partido. Usa !azul o !naranja primero.",
        "empty": "(vacio)",
        "problem_players": "faltan jugadores de un lado", "problem_score": "falta el marcador (!marcador 3-2)",
        "missing": "Falta: {what}.", "missing_inline": "\nFalta: {what}",
        "render_match": "Partido del {day}", "render_final": " (FINAL)", "render_extra": " (extra)",
        "render_score": "Marcador: {b}-{o}", "render_mode": " · modo {mode}",
        "render_mz": "Mazapan: {side} iba ganando y perdio", "render_mvp": "MVP: {names}", "render_rosca": "Rosca: {side}", "render_super": "Super rosca: {side}", "render_champion": "Campeon: {name}", "render_note": "Nota: {note}",
        "side_set": "{side}: {names}.{extra}", "team_named": " Es {name}.", "team_unnamed": " Ese equipo no tiene nombre.",
        "team_new_player": " Jugador nuevo, se creara al guardar.", "team_never": " Nunca han jugado juntos.",
        "team_line": "{name}: {players}",
        "score_set": "Marcador {b}-{o}.", "winner_set": "Gana {side}.", "winner_mismatch": "El marcador no coincide con ese ganador; usa !marcador.",
        "mode_set": "Modo {mode}.", "overtime_set": "Tiempo extra.",
        "mz_need_score": "Para !mz primero pon el marcador (!marcador 3-2); el mazapan es del que perdio.",
        "teams_line": "{side}: {label}.{extra}",
        "mz_set": "Mazapan: {side} iba ganando y perdio.",
        "note_saved": "Nota guardada.",
        "stat_line": "{name}: {stats}", "stat_one": "{name}: {key} {v}",
        "stat_names": "goles asist salv tiros puntos",
        "mvp_set": "MVP: {name}.", "bots_added": "{n} bot(s) en {side}.", "removed": "{name} fuera del partido.",
        "final_set": "Es la final de la noche. Usa !campeon \"Nombre\" si el campeon cambia de nombre.",
        "champion_set": "Campeon: {name}.",
        "champion_line": "Campeon: {label}{todo}", "champion_todo": " (falta {what})",
        "todo_name": "nombre", "todo_logo": "logo", "todo_scene": "escena",
        "here": "Aqui: {list}", "nobody": "nadie", "nobody_noted": "nadie anotado",
        "night_is": "La noche es {day}.",
        "photo_roster": "Foto de inicio leida (solo equipos; sus numeros no cuentan). Cuando acabe, manda la foto final.",
        "photo_final": "Foto final leida y unida al partido abierto. Revisa y usa !ok para guardar.",
        "photo_next": "Listo: la siguiente foto cuenta como {kind}.", "kind_roster": "foto de inicio", "kind_final": "foto final",
        "photo_removed": "Quite la ultima foto ({kind}). Quedan {n}.", "photo_none": "El partido abierto no tiene fotos.", "open_other_day": "Hay un partido abierto de otro dia ({day}). Usa !fecha {day} para continuarlo o !cancelar para descartarlo.",
        "photo_relabelled": "Esa foto ya estaba; ahora cuenta como {kind}.", "photo_quitar_alone": "Para quitar una foto escribe !foto quitar sin adjuntar imagen.", "side_emptied": "{side}: sin jugadores (los bots se quedan).",
        "photos_list": "Fotos del partido abierto:\n{list}", "photo_line": "{n}. {kind}{read}", "photo_read_yes": " (leida)", "photo_read_no": " (guardada, sin leer)",
        "sources_line": "Datos de: {src}.{conf}", "src_typed": "lo que escribieron", "src_scoreboard": "la foto final", "src_roster": "la foto de inicio",
        "src_conflicts": " Diferencias detectadas: {n}.",
        "photo_again": "Esa foto ya estaba en el partido abierto; no hice nada.",
        "photo_conflicts": "Revisa estas diferencias (gana lo que escribiste, luego la foto final, luego la de inicio):\n{list}",
        "photo_opened": "Partido abierto con la foto. {note} Usa !ver.",
        "photo_read": "Lei algo de la foto.", "photo_stored": "Foto guardada; no hay lector configurado, captura los datos a mano.",
        "no_matches_day": "Sin partidos el {day}.", "no_drafts": "No hay borradores abiertos.",
        "summary": "Noche {date}: {matches} partidos, {roscas} roscas, {finals} final(es).",
        "summary_champion": "\nCampeon: {name} ({titles} titulos)",
        "summary_best": "\nMejor: {name} {w}G-{l}P, {mvps} MVP", "summary_worst": "\nPeor: {name} {w}G-{l}P",
        "need_players": "Faltan jugadores en el partido abierto (!azul, !naranja).",
        "never_together": "Uno de los equipos nunca ha jugado junto, no hay historial.",
        "team_never_together": "Ese equipo nunca ha jugado junto.",
        "player_not_found": "No encontre a uno de los jugadores.",
        "duel": "{a} vs {b}: {matches} partidos, {w1}-{w2} ({draws} empates), goles {g1}-{g2}, roscas {r1}-{r2}, marcador mas comun {score}",
        "mu_none": "{a} vs {b}: sin partidos en ese rango.",
        "mu_title": "**{a} vs {b}** ({n} partidos)",
        "mu_record": "Record: {w1}-{w2}", "mu_draws": " ({d} empates)", "mu_goals": " · goles {g1}-{g2}",
        "mu_score": " · marcador mas comun {s}", "mu_last": " · ultimo {d}",
        "mu_chance": "Probabilidad de ganar: {a} {pa} / {b} {pb} (base {n} partidos)",
        "mu_rates": "Rosca {r} · super rosca {s} · mazapan {m}",
        "mu_colors": "{n}: azul {b} (gana {bw}), naranja {o} (gana {ow})",
        "mu_streak": "{n}: racha {type} x{len} · ultimos {last}",
        "result_WIN": "gana", "result_LOSS": "pierde", "result_DRAW": "empata",
        "pf_none": "{name}: sin finales.",
        "pf_head": "**{name}, solo finales**: {m} jugadas, {w} ganadas, {l} perdidas, {d} empates",
        "pf_body": "Goles {gf}-{ga} · roscas dadas {rg} / sufridas {rs} · super rosca {sr} · mazapan {mz} · remontadas {cb}",
        "pf_colors": "Azul {b} (gana {bw}), naranja {o} (gana {ow})",
        "pf_dates": "Primera {first} · ultima {last} · ultimos {form}",
        "help": """**Escribir (lista blanca)**
`!nuevo` `!azul Hugo Pp Fabri` `!azul +Hugo -Pp` (agregar o quitar sin reescribir) `!naranja Krane Mayin` `!equipo azul Los Betozz` `!marcador 3-2` `!ganador azul` `!modo 3v3` `!extra` `!mz` `!nota texto`
`!stats Hugo 2 1 3 5 1200` (goles asist salv tiros puntos) `!goles` `!asist` `!salv` `!tiros` `!puntos` `!autogol Hugo 1` `!mvp Hugo` `!bot azul 1` `!quitar Hugo`
`!final` (esta es LA FINAL de la noche, no la foto) `!campeon "Nombre"` `!probar` (prueba sin guardar) `!ok` `!cancelar` `!deshacer` `!borrar <id>`
`!foto` (la siguiente foto es la foto final) `!foto inicio` (la siguiente es la de inicio) `!foto quitar` (quita la ultima foto) `!fotos` (lista las fotos)
`!aqui Hugo Mayin` `!seva Hugo` `!invitado Rafa` `!fecha 2026-12-10`
**Consultas (todos)**
`!ver` `!fotos` `!quienes` `!partidos` `!borradores` `!resumen` `!previa` `!previa A vs B` `!finales equipo` `!finales A vs B` `!historial A vs B` `!duelo Hugo vs Krane`
Fotos: manda la imagen en el canal y se agrega al partido abierto; el bot responde con lo que leyo. Gana lo que escribes, luego la foto final, luego la de inicio. Revisa con `!ver` y guarda con `!ok`.
Equipos: nombre (`Los Betozz`) o jugadores (`Hugo Pp Fabri`).""",
    },
    "en": {
        "not_allowed": "I can only answer queries for people who are not on the list. Use !help.",
        "no_open": "No open match. Send the photo or use !new.",
        "opened": "Match open for {day}. Here: {present}.",
        "nobody_listed": "nobody listed (!here)",
        "cancelled": "Match discarded.",
        "dry_ok": "TRIAL (nothing was saved): {blue} {bs}-{os} {orange}. Players: {players}. Use !ok to really save it.",
        "dry_mode": "TRIAL (nothing was saved): {blue} {bs}-{os} {orange}. Players: {players}. The bot is in dry-run mode and does not save matches; whoever runs the bot must turn BOT_DRY_RUN off.",
        "dry_crown": " This match would crown {label}.",
        "saved": "Saved: match {id}, {blue} {bs}-{os} {orange}{extra}",
        "extra_tag": " (overtime)", "mz_of": " · mazapan for {side}", "rosca_of": " · rosca for {side}",
        "unknown_cmd": "I don't know that command. Use !help.",
        "bad_args": "I did not understand the arguments. Use !help.",
        "api_said": "The API said {status}: {detail}",
        "internal_error": "Something failed on my side (or the API is not answering). Try again in a moment.",
        "photo_too_big": "That photo is too big (10 MB max).",
        "undone": "Match {id} deleted (it can be restored).",
        "nothing_to_undo": "Nothing to undo.",
        "side_blue": "blue", "side_orange": "orange", "Side_blue": "Blue", "Side_orange": "Orange",
        "side_word": "The side is 'blue' or 'orange'.",
        "on_other_side": "{name} is already on the other side.",
        "not_in_match": "{name} is not in the match. Use !blue or !orange first.",
        "empty": "(empty)",
        "problem_players": "a side has no players", "problem_score": "the score is missing (!score 3-2)",
        "missing": "Missing: {what}.", "missing_inline": "\nMissing: {what}",
        "render_match": "Match of {day}", "render_final": " (FINAL)", "render_extra": " (overtime)",
        "render_score": "Score: {b}-{o}", "render_mode": " · mode {mode}",
        "render_mz": "Mazapan: {side} was ahead and lost", "render_mvp": "MVP: {names}", "render_rosca": "Rosca: {side}", "render_super": "Super rosca: {side}", "render_champion": "Champion: {name}", "render_note": "Note: {note}",
        "side_set": "{side}: {names}.{extra}", "team_named": " That is {name}.", "team_unnamed": " That team has no name.",
        "team_new_player": " New player, created when saved.", "team_never": " They never played together.",
        "team_line": "{name}: {players}",
        "score_set": "Score {b}-{o}.", "winner_set": "{side} wins.", "winner_mismatch": "The score does not match that winner; use !score.",
        "mode_set": "Mode {mode}.", "overtime_set": "Overtime.",
        "mz_need_score": "For !comeback set the score first (!score 3-2); the mazapan belongs to the loser.",
        "teams_line": "{side}: {label}.{extra}",
        "mz_set": "Mazapan: {side} was ahead and lost.",
        "note_saved": "Note saved.",
        "stat_line": "{name}: {stats}", "stat_one": "{name}: {key} {v}",
        "stat_names": "goals assists saves shots points",
        "mvp_set": "MVP: {name}.", "bots_added": "{n} bot(s) on {side}.", "removed": "{name} removed from the match.",
        "final_set": "This is the final of the night. Use !champion \"Name\" if the champion changes its name.",
        "champion_set": "Champion: {name}.",
        "champion_line": "Champion: {label}{todo}", "champion_todo": " (missing {what})",
        "todo_name": "name", "todo_logo": "logo", "todo_scene": "scene",
        "here": "Here: {list}", "nobody": "nobody", "nobody_noted": "nobody listed",
        "night_is": "The night is {day}.",
        "photo_roster": "Start screenshot read (teams only; its numbers do not count). Send the final screenshot when it ends.",
        "photo_final": "Final screenshot read and merged into the open match. Check it and use !ok to save.",
        "photo_next": "Done: the next photo counts as the {kind}.", "kind_roster": "start screenshot", "kind_final": "final screenshot",
        "photo_removed": "Removed the last photo ({kind}). {n} left.", "photo_none": "The open match has no photos.", "open_other_day": "There is an open match from another day ({day}). Use !date {day} to continue it or !cancel to discard it.",
        "photo_relabelled": "That photo was already there; it now counts as the {kind}.", "photo_quitar_alone": "To remove a photo type !photo remove without attaching an image.", "side_emptied": "{side}: no players (bots stay).",
        "photos_list": "Photos of the open match:\n{list}", "photo_line": "{n}. {kind}{read}", "photo_read_yes": " (read)", "photo_read_no": " (stored, not read)",
        "sources_line": "Data from: {src}.{conf}", "src_typed": "what you typed", "src_scoreboard": "the final screenshot", "src_roster": "the start screenshot",
        "src_conflicts": " Differences found: {n}.",
        "photo_again": "That photo was already in the open match; nothing done.",
        "photo_conflicts": "Check these differences (what you typed wins, then the final screenshot, then the start one):\n{list}",
        "photo_opened": "Match opened with the photo. {note} Use !show.",
        "photo_read": "I read something from the photo.", "photo_stored": "Photo stored; no reader is configured, type the data in.",
        "no_matches_day": "No matches on {day}.", "no_drafts": "No open drafts.",
        "summary": "Night {date}: {matches} matches, {roscas} roscas, {finals} final(s).",
        "summary_champion": "\nChampion: {name} ({titles} titles)",
        "summary_best": "\nBest: {name} {w}W-{l}L, {mvps} MVP", "summary_worst": "\nWorst: {name} {w}W-{l}L",
        "need_players": "The open match needs players (!blue, !orange).",
        "never_together": "One of the teams never played together, there is no history.",
        "team_never_together": "That team never played together.",
        "player_not_found": "I could not find one of the players.",
        "duel": "{a} vs {b}: {matches} matches, {w1}-{w2} ({draws} draws), goals {g1}-{g2}, roscas {r1}-{r2}, most common score {score}",
        "mu_none": "{a} vs {b}: no matches in that range.",
        "mu_title": "**{a} vs {b}** ({n} matches)",
        "mu_record": "Record: {w1}-{w2}", "mu_draws": " ({d} draws)", "mu_goals": " · goals {g1}-{g2}",
        "mu_score": " · most common score {s}", "mu_last": " · last {d}",
        "mu_chance": "Win chance: {a} {pa} / {b} {pb} (based on {n} matches)",
        "mu_rates": "Rosca {r} · super rosca {s} · mazapan {m}",
        "mu_colors": "{n}: blue {b} (wins {bw}), orange {o} (wins {ow})",
        "mu_streak": "{n}: streak {type} x{len} · last {last}",
        "result_WIN": "win", "result_LOSS": "loss", "result_DRAW": "draw",
        "pf_none": "{name}: no finals.",
        "pf_head": "**{name}, finals only**: {m} played, {w} won, {l} lost, {d} drawn",
        "pf_body": "Goals {gf}-{ga} · roscas given {rg} / suffered {rs} · super rosca {sr} · mazapan {mz} · comebacks {cb}",
        "pf_colors": "Blue {b} (wins {bw}), orange {o} (wins {ow})",
        "pf_dates": "First {first} · last {last} · form {form}",
        "help": """**Write (allow-list)**
`!new` `!blue Hugo Pp Fabri` `!blue +Hugo -Pp` (add or remove without retyping) `!orange Krane Mayin` `!team blue Los Betozz` `!score 3-2` `!winner blue` `!mode 3v3` `!overtime` `!comeback` `!note text`
`!stats Hugo 2 1 3 5 1200` (goals assists saves shots points) `!goals` `!assists` `!saves` `!shots` `!points` `!owngoal Hugo 1` `!mvp Hugo` `!bot blue 1` `!remove Hugo`
`!finalmatch` (THE final of the night, not the photo) `!champion "Name"` `!try` (dry run, saves nothing) `!ok` `!cancel` `!undo` `!delete <id>`
`!photo` (the next photo is the final screenshot) `!photo start` (the next one is the start screenshot) `!photo remove` (removes the last photo) `!photos` (lists the photos)
`!here Hugo Mayin` `!left Hugo` `!guest Rafa` `!date 2026-12-10`
**Queries (everyone)**
`!show` `!photos` `!who` `!matches` `!drafts` `!summary` `!preview` `!preview A vs B` `!finals team` `!finals A vs B` `!history A vs B` `!duel Hugo vs Krane`
Photos: send the image in the channel and it is added to the open match; the bot replies with what it read. What you type wins, then the final screenshot, then the start one. Check with `!show`, save with `!ok`.
Teams: name (`Los Betozz`) or players (`Hugo Pp Fabri`).""",
    },
}


def set_lang(lang):
    global _lang
    _lang = lang if lang in CATALOGS else "es"


def lang():
    return _lang


def t(key, /, **kw):
    s = CATALOGS[_lang].get(key) or CATALOGS["es"][key]
    return s.format(**kw) if kw else s


def command(name):
    """Canonical (Spanish) command for what was typed; English aliases only when the language has them."""
    return ALIASES.get(_lang, {}).get(name, name)


def side(word):
    return SIDE_WORDS.get(word.lower())


def help_messages():
    """Spanish help: one command per line, split into messages under Discord's 2000 character limit."""
    if _lang != "es":
        return [t("help")]
    out = []
    for title, rows in HELP_ES:
        cur = f"**{title}**"
        for cmd, desc in rows:
            line = f"`{cmd}` - {desc}"
            if len(cur) + len(line) + 1 > 1800:
                out.append(cur)
                cur = ""
            cur = (cur + "\n" + line) if cur else line
        out.append(cur)
    out.append("Equipos: nombre (`Los Betozz`) o jugadores (`Hugo Pp Fabri`). Fotos: manda la imagen en el canal y se agrega al partido abierto; el bot responde con lo que leyo. Gana lo que escribes, luego la foto final, luego la de inicio. Revisa con `!ver` y guarda con `!ok`.")
    return out
