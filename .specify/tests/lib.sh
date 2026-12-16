# Shared helpers for run.sh. Sourced; bash 3.2 compatible.

section() { SECTION="$1"; echo; echo "-- $1: $2"; }

ok()   { echo "$SECTION|PASS|$1" >> "$RESULTS"; echo "  PASS  $1"; }
bad()  { echo "$SECTION|FAIL|$1" >> "$RESULTS"; echo "  FAIL  $1${2:+ ($2)}"; }

# expect_rc <name> <want> <got> [detail]
expect_rc() {
    if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "want rc=$2 got rc=$3 ${4:-}"; fi
}

# expect_in <name> <needle> <haystack>
expect_in() {
    case "$3" in *"$2"*) ok "$1" ;; *) bad "$1" "output lacks: $2" ;; esac
}

# write a file, creating parent dirs: wfile <path> <content with printf %b escapes>
wfile() { mkdir -p "$(dirname "$1")"; printf '%b' "$2" > "$1"; }

# Build a temp repo holding a copy of the gate, the real extensions.yml, a flat skills root
# and an empty feature dir specs/f. Sets T (repo) and SK (skills root).
mkrepo() {
    T="$(mktemp -d "$WORK/repo.XXXXXX")"
    SK="$T/skills"
    mkdir -p "$T/.specify/scripts/bash" "$T/specs/f"
    cp "$GATE_SRC" "$T/.specify/scripts/bash/thinking-gate.sh"
    cp "$REPO/.specify/extensions.yml" "$T/.specify/extensions.yml"
    mkskill "$SK/invert" invert
    mkskill "$SK/latticework" latticework
    ( cd "$T" && git init -q . >/dev/null 2>&1 )
}

# mkskill <dir> <frontmatter name>
mkskill() { mkdir -p "$1"; printf -- '---\nname: %s\ndescription: stub\n---\nbody\n' "$2" > "$1/SKILL.md"; }

# gate <args...>: run the temp repo's gate; sets OUT and RC. Skill roots default to the fixture root.
gate() {
    OUT="$(THINKING_GATE_SKILL_ROOTS="${ROOTS:-$SK}" bash "$T/.specify/scripts/bash/thinking-gate.sh" "$@" 2>&1)"
    RC=$?
}

# A feature whose plan stage would pass: spec.md and premortem.md with the given verdict body.
# mkplanready <verdict text inside the bold span>
mkplanready() {
    wfile "$T/specs/f/spec.md" '# spec\n'
    wfile "$T/specs/f/premortem.md" "# pre-mortem\n\n**Verdict: $1** reason follows\n"
    touch -t 202601020000 "$T/specs/f/spec.md" "$T/specs/f/premortem.md"
}

# A feature whose tasks stage would pass.
mktasksready() {
    wfile "$T/specs/f/plan.md" '# plan\n'
    wfile "$T/specs/f/lattice.md" '# lattice\n'
    touch -t 202601020000 "$T/specs/f/plan.md" "$T/specs/f/lattice.md"
}
