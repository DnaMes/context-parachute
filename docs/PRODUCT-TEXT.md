# Product text / Produkttext

Copy for listings, websites, release notes and posts. English first, German
below. Facts only; every claim here is backed by the README.

## English

**Name:** context-parachute

**Tagline (≤ 80 chars):**
Your agent writes its own handoff before the context window runs out.

**Short (one sentence, ~160 chars):**
context-parachute makes an AI coding agent write HANDOFF.md and ready-to-paste
continue prompts at 80 % context, so any agent can pick up the work.

**Medium (listing, ~60 words):**
Long agent sessions lose the details that matter when the context window fills
up: the approach that failed, the reason behind a decision, the next step.
context-parachute watches the context level and, at 80 % by default, has the
model write a `HANDOFF.md` and continue prompts into your project. A fresh
session, Codex, Cursor or Gemini CLI can continue from there. Bash and jq,
fail-open hooks, MIT.

**Long (product page):**
Automatic compaction keeps a session going, but it summarises after the fact and
drops the details you need most. context-parachute acts earlier. A small hook
measures how full the context window is. At 50, 70 and 85 % it gives the agent a
short advisory; at the threshold (80 % by default) it asks the agent once to
write its handoff while it still remembers everything.

The handoff is plain Markdown in your project: `HANDOFF.md` with goal, progress,
what worked, what did not, decisions and next steps; `.parachute/continue.md`
for any tool; `.parachute/continue-claude.md` for a fresh Claude Code session;
and a marked block in `AGENTS.md` that Codex and OpenCode read at startup.
Before every automatic compaction a second hook saves a git snapshot, and after
compaction a short resume card brings the handoff back into the session.

It installs as a Claude Code plugin or with a script, and has hooks for Codex,
Pi, Gemini CLI, Cursor and agy. It needs only bash and jq, runs no daemon,
makes no network calls, and every hook is fail-open. MIT licence.

**Keywords:** Claude Code plugin, session handoff, context window, compaction,
AGENTS.md, Codex, Cursor, Gemini CLI, HANDOFF.md

## Deutsch

**Name:** context-parachute

**Slogan (≤ 80 Zeichen):**
Dein Agent schreibt seine Übergabe, bevor das Kontextfenster voll ist.

**Kurz (ein Satz):**
context-parachute lässt einen KI-Coding-Agenten bei 80 % Kontext eine
HANDOFF.md und fertige Fortsetzungs-Prompts schreiben, damit jeder Agent
weitermachen kann.

**Mittel (Listing, ~60 Wörter):**
In langen Agenten-Sitzungen gehen genau die Details verloren, auf die es
ankommt, wenn das Kontextfenster voll wird: der Ansatz, der nicht funktioniert
hat, der Grund für eine Entscheidung, der nächste Schritt. context-parachute
beobachtet den Füllstand und lässt das Modell bei 80 % eine `HANDOFF.md` und
Fortsetzungs-Prompts ins Projekt schreiben. Eine neue Sitzung, Codex, Cursor
oder Gemini CLI machen dort weiter. Bash und jq, fail-open, MIT.

**Lang (Produktseite):**
Die automatische Komprimierung hält eine Sitzung am Laufen, fasst aber erst
hinterher zusammen und verliert dabei die Details, die man am dringendsten
braucht. context-parachute greift früher ein. Ein kleiner Hook misst, wie voll
das Kontextfenster ist. Bei 50, 70 und 85 % bekommt der Agent einen kurzen
Hinweis; an der Schwelle (standardmäßig 80 %) wird er einmal gebeten, seine
Übergabe zu schreiben, solange er noch alles weiß.

Die Übergabe ist normales Markdown im Projekt: `HANDOFF.md` mit Ziel, Stand,
was funktioniert hat, was nicht, Entscheidungen und nächsten Schritten;
`.parachute/continue.md` für jedes Werkzeug; `.parachute/continue-claude.md`
für eine neue Claude-Code-Sitzung; und ein markierter Block in `AGENTS.md`, den
Codex und OpenCode beim Start lesen. Vor jeder automatischen Komprimierung
sichert ein zweiter Hook einen Git-Schnappschuss, danach holt eine kurze
Fortsetzungskarte die Übergabe zurück in die Sitzung.

Installation als Claude-Code-Plugin oder per Skript, dazu Hooks für Codex, Pi,
Gemini CLI, Cursor und agy. Braucht nur bash und jq, keinen Hintergrunddienst,
keine Netzwerkzugriffe, und jeder Hook ist fail-open. MIT-Lizenz.

**Schlagworte:** Claude-Code-Plugin, Sitzungsübergabe, Kontextfenster,
Komprimierung, AGENTS.md, Codex, Cursor, Gemini CLI, HANDOFF.md
