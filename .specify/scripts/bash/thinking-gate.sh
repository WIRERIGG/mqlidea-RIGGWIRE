#!/usr/bin/env bash
# thinking-gate.sh: the one authoritative check that the thinking passes ran.
#
#   thinking-gate.sh plan  [feature-dir]   needs premortem.md (verdict GO, or SHRINK, then go),
#                                          not older than spec.md
#   thinking-gate.sh tasks [feature-dir]   needs plan.md and lattice.md, lattice.md not older
#                                          than plan.md
#   thinking-gate.sh --hook                Claude Code UserPromptExpansion hook: reads the hook
#                                          JSON on stdin, maps command_name speckit-plan or
#                                          speckit-tasks to a stage, resolves the feature dir
#
# Exit 0: proceed. Exit 2: refused (also the Claude Code "block" exit code); the reason is on
# stderr. Every failure is a refusal: the gate fails closed.
#
# Both stages also check, always:
#   - .specify/extensions.yml parses in the fixed hook shape (anything else is refused) and no
#     mandatory hook (optional: false) carries a non-empty condition (R1, R2);
#   - the thinking skills (invert, latticework) and every mandatory hook command are installed
#     as skills, found by recursive search for SKILL.md with that frontmatter name (R4).
#
# Environment (tests and unusual installs):
#   THINKING_GATE_SKILL_ROOTS   colon-separated list that replaces the default search roots
#                               (<repo>/.claude/skills, ~/.claude/skills, ~/.claude/plugins)
#   .specify/thinking-skills.txt  one path per line (directory searched recursively, or a
#                               SKILL.md); added to the roots
#   SPECIFY_FEATURE_DIRECTORY, .specify/feature.json
#                               feature resolution, same order as common.sh (hook mode and
#                               calls without a feature-dir argument). SPECIFY_FEATURE is a label
#                               only: if set and it names a different directory, the gate refuses.
#   THINKING_GATE_FAULT=1       test only: forces an internal error (must exit 2)
#
# Bash 3.2 compatible. Python is standard library only and always run as python3 -I.

set -u

script_dir="$(CDPATH="" cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(CDPATH="" cd -- "$script_dir/../../.." && pwd)"

refuse() {
    echo "thinking-gate: REFUSED: $*" >&2
    exit 2
}

if ! command -v python3 >/dev/null 2>&1; then
    refuse "python3 is not available, so the gate cannot decide (fail closed)"
fi

PYCODE=''
read -r -d '' PYCODE <<'PYEOF' || true
import json, os, re, subprocess, sys, time

REPO = sys.argv[1]
MODE = sys.argv[2]            # plan | tasks | hook
FEATURE_ARG = sys.argv[3] if len(sys.argv) > 3 else ""

failures = []
notes = []


def fail(msg):
    failures.append(msg)


def done(stage, feature_label):
    if failures:
        sys.stderr.write("thinking-gate: REFUSED (stage %s, %s):\n" % (stage, feature_label))
        for f in failures:
            sys.stderr.write("  - %s\n" % f)
        sys.exit(2)
    sys.stdout.write("thinking-gate: PASS (stage %s, %s)\n" % (stage, feature_label))
    for n in notes:
        sys.stdout.write("  - %s\n" % n)
    sys.exit(0)


def refuse_now(msg):
    sys.stderr.write("thinking-gate: REFUSED: %s\n" % msg)
    sys.exit(2)


# ---------------------------------------------------------------- feature resolution
def read_feature_json():
    fj = os.path.join(REPO, ".specify", "feature.json")
    if not os.path.isfile(fj):
        return ""
    try:
        with open(fj, encoding="utf-8") as fh:
            v = json.load(fh).get("feature_directory")
        return v if isinstance(v, str) else ""
    except Exception:
        return ""


def resolve_feature(arg):
    """Same order as Spec Kit's common.sh get_feature_paths: SPECIFY_FEATURE_DIRECTORY, then
    .specify/feature.json. SPECIFY_FEATURE is only a branch label there, so it never selects the
    directory; if it is set and names a different directory, refuse (returns the string 'MISMATCH:...')."""
    if arg:
        d = arg
    elif os.environ.get("SPECIFY_FEATURE_DIRECTORY"):
        d = os.environ["SPECIFY_FEATURE_DIRECTORY"]
    else:
        d = read_feature_json()
    if not d:
        return None
    if not os.path.isabs(d):
        d = os.path.join(REPO, d)
    d = os.path.normpath(d)
    label = os.environ.get("SPECIFY_FEATURE", "")
    if label:
        named = os.path.normpath(os.path.join(REPO, "specs", label))
        if named != d and os.path.basename(d) != label:
            return "MISMATCH:SPECIFY_FEATURE=%s names %s but the feature resolved as common.sh does is %s" % (
                label, label_of(named), label_of(d))
    return d


def label_of(path):
    try:
        rel = os.path.relpath(path, REPO)
        return rel if not rel.startswith("..") else path
    except Exception:
        return path


# ---------------------------------------------------------------- extensions.yml (fixed shape)
ALLOWED_KEYS = ("extension", "command", "enabled", "optional", "description", "prompt", "condition")
KV = re.compile(r"^(\s*)(- )?([A-Za-z_][A-Za-z0-9_]*):(?:\s+(.*))?$")
BARE = re.compile(r"^[A-Za-z0-9_.\-]+$")


def parse_value(raw, lineno):
    if raw is None:
        return ""
    raw = raw.rstrip()
    if raw.startswith('"'):
        if len(raw) < 2 or not raw.endswith('"'):
            raise ValueError("line %d: unterminated or trailing text after a quoted value" % lineno)
        body = raw[1:-1]
        out = []
        i = 0
        while i < len(body):
            c = body[i]
            if c == "\\":
                if i + 1 >= len(body):
                    raise ValueError("line %d: dangling backslash" % lineno)
                n = body[i + 1]
                out.append({"n": "\n", "t": "\t", '"': '"', "\\": "\\"}.get(n, None) or n)
                i += 2
                continue
            if c == '"':
                raise ValueError("line %d: unescaped quote inside a quoted value" % lineno)
            out.append(c)
            i += 1
        return "".join(out)
    if raw == "":
        return ""
    if not BARE.match(raw):
        raise ValueError("line %d: value %r is not in the fixed shape (quote text values)" % (lineno, raw))
    return raw


def parse_extensions(path):
    """Return {hook_name: [ {key: value} ]} or raise ValueError."""
    with open(path, encoding="utf-8") as fh:
        lines = fh.read().split("\n")
    hooks = {}
    state = "top"
    cur_hook = None
    cur_item = None
    seen_hooks_key = False
    for idx, line in enumerate(lines, 1):
        if line.strip() == "" or line.lstrip().startswith("#"):
            continue
        if "\t" in line:
            raise ValueError("line %d: tab character" % idx)
        m = KV.match(line)
        if not m:
            raise ValueError("line %d: not a key: value line in the fixed shape: %r" % (idx, line.strip()))
        indent, dash, key, rest = len(m.group(1)), m.group(2), m.group(3), m.group(4)
        if indent == 0 and not dash:
            if key == "hooks":
                if rest not in (None, ""):
                    raise ValueError("line %d: 'hooks:' must be a block (inline values are not the fixed shape)" % idx)
                if seen_hooks_key:
                    raise ValueError("line %d: duplicate 'hooks:'" % idx)
                seen_hooks_key = True
                state = "hooks"
                cur_hook = None
                cur_item = None
            elif key == "schema_version":
                parse_value(rest, idx)
                state = "top"
                cur_hook = None
                cur_item = None
            else:
                raise ValueError("line %d: unknown top-level key %r" % (idx, key))
            continue
        if state != "hooks":
            raise ValueError("line %d: indented line outside 'hooks:'" % idx)
        if indent == 2 and not dash:
            if rest not in (None, ""):
                raise ValueError("line %d: hook point %r must be a block" % (idx, key))
            if key in hooks:
                raise ValueError("line %d: duplicate hook point %r" % (idx, key))
            hooks[key] = []
            cur_hook = key
            cur_item = None
            continue
        if cur_hook is None:
            raise ValueError("line %d: entry before any hook point" % idx)
        if indent == 4 and dash:
            cur_item = {}
            hooks[cur_hook].append(cur_item)
        elif indent == 6 and not dash:
            if cur_item is None:
                raise ValueError("line %d: key before a '- ' entry" % idx)
        else:
            raise ValueError("line %d: wrong indentation for the fixed shape" % idx)
        if key not in ALLOWED_KEYS:
            raise ValueError("line %d: unknown hook key %r" % (idx, key))
        if key in cur_item:
            raise ValueError("line %d: duplicate key %r in one hook" % (idx, key))
        cur_item[key] = parse_value(rest, idx)
    if not seen_hooks_key:
        raise ValueError("no 'hooks:' block")
    for name, items in hooks.items():
        if not items:
            raise ValueError("hook point %r has no entries" % name)
        for it in items:
            for req in ("extension", "command", "enabled", "optional"):
                if req not in it or it[req] == "":
                    raise ValueError("hook point %r: an entry lacks %r" % (name, req))
            for b in ("enabled", "optional"):
                if it[b] not in ("true", "false"):
                    raise ValueError("hook point %r: %r must be true or false" % (name, b))
    return hooks


# ---------------------------------------------------------------- skills (R4)
def frontmatter_name(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            first = fh.readline().strip()
            if first != "---":
                return None
            for _ in range(60):
                line = fh.readline()
                if not line:
                    return None
                s = line.strip()
                if s == "---":
                    return None
                m = re.match(r"^name:\s*(.*)$", s)
                if m:
                    v = m.group(1).strip()
                    if len(v) >= 2 and v[0] == v[-1] and v[0] in "\"'":
                        v = v[1:-1]
                    return v
    except OSError:
        return None
    return None


def skill_roots():
    env = os.environ.get("THINKING_GATE_SKILL_ROOTS")
    if env is not None:
        roots = [p for p in env.split(":") if p]
    else:
        home = os.path.expanduser("~")
        roots = [os.path.join(REPO, ".claude", "skills"),
                 os.path.join(home, ".claude", "skills"),
                 os.path.join(home, ".claude", "plugins")]
    lst = os.path.join(REPO, ".specify", "thinking-skills.txt")
    if os.path.isfile(lst):
        with open(lst, encoding="utf-8") as fh:
            for raw in fh:
                s = raw.strip()
                if s and not s.startswith("#"):
                    roots.append(s if os.path.isabs(s) else os.path.join(REPO, s))
    return roots


def scan_skills(roots, max_depth=10):
    """Map frontmatter name -> first SKILL.md path found."""
    found = {}
    for root in roots:
        if os.path.isfile(root):
            n = frontmatter_name(root)
            if n and n not in found:
                found[n] = root
            continue
        if not os.path.isdir(root):
            continue
        base_depth = root.rstrip(os.sep).count(os.sep)
        for dirpath, dirnames, filenames in os.walk(root, followlinks=True):
            if dirpath.count(os.sep) - base_depth >= max_depth:
                dirnames[:] = []
            dirnames.sort()
            if "SKILL.md" in filenames:
                p = os.path.join(dirpath, "SKILL.md")
                n = frontmatter_name(p)
                if n and n not in found:
                    found[n] = p
    return found


def find_skill(found, name):
    for cand in (name, "anthropic-skills:" + name):
        if cand in found:
            return found[cand]
    return None


# ---------------------------------------------------------------- verdict grammar (R3, D3, D13)
VERDICT_LINE = re.compile(r"^\s*(?:[-*>]\s*)?\*\*\s*Verdict\s*:\s*(.+?)\*\*", re.IGNORECASE)
VERDICT_WORD = re.compile(r"^(GO|SHRINK|DIRECT\s+PATH|DROP)(?![A-Za-z0-9_\-])(.*)$", re.IGNORECASE | re.DOTALL)
THEN_GO = re.compile(r"^\s*,\s*then\s+go(?![A-Za-z0-9_\-])", re.IGNORECASE)


def judge_verdict(path):
    """Return (ok, message)."""
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            lines = fh.read().split("\n")
    except OSError as e:
        return False, "cannot read %s (%s)" % (label_of(path), e)
    for line in lines:
        m = VERDICT_LINE.match(line)
        if not m:
            continue
        body = m.group(1).strip()
        w = VERDICT_WORD.match(body)
        if not w:
            continue            # not in the grammar: keep looking for the first line that is
        word = re.sub(r"\s+", " ", w.group(1).upper())
        rest = w.group(2)
        shown = line.strip()
        if word == "GO":
            return True, "verdict GO: %s" % shown[:100]
        if word == "SHRINK":
            if THEN_GO.match(rest):
                return True, "verdict SHRINK, then go: %s" % shown[:100]
            return False, ("verdict is SHRINK without ', then go' (%s): shrink the spec, then record "
                           "'**Verdict: SHRINK, then go.**' in premortem.md" % shown[:100])
        if word == "DIRECT PATH":
            return False, ("verdict is DIRECT PATH (%s): leave Spec Kit, use the direct path for this "
                           "change; it cannot be planned with /speckit-plan" % shown[:100])
        return False, "verdict is DROP (%s): the feature was dropped; it cannot be planned" % shown[:100]
    return False, ("no line of the form '**Verdict: GO|SHRINK|DIRECT PATH|DROP[, then go][, note]**' "
                   "in %s" % label_of(path))


# ---------------------------------------------------------------- freshness (R3, D4)
def git_clean_commit_time(path):
    rel = os.path.relpath(path, REPO)
    try:
        tracked = subprocess.run(["git", "-C", REPO, "ls-files", "--error-unmatch", "--", rel],
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20)
        if tracked.returncode != 0:
            return None
        st = subprocess.run(["git", "-C", REPO, "status", "--porcelain", "--", rel],
                            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=20)
        if st.returncode != 0 or st.stdout.strip():
            return None
        lg = subprocess.run(["git", "-C", REPO, "log", "-1", "--format=%ct", "--", rel],
                            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=20)
        if lg.returncode != 0:
            return None
        txt = lg.stdout.decode().strip()
        return int(txt) if txt else None
    except Exception:
        return None


def file_time(path):
    ct = git_clean_commit_time(path)
    if ct is not None:
        return ct, "commit"
    return int(os.path.getmtime(path)), "mtime"


def check_not_older(newer_path, older_path):
    """newer_path must be not older than older_path."""
    tn, bn = file_time(newer_path)
    to, bo = file_time(older_path)
    stamp = "%s %s=%d (%s) vs %s %s=%d (%s)" % (
        os.path.basename(newer_path), "t", tn, bn, os.path.basename(older_path), "t", to, bo)
    if tn < to:
        return False, ("%s is older than %s (%s); re-run the pass after the latest edit"
                       % (label_of(newer_path), label_of(older_path), stamp))
    return True, "fresh: %s" % stamp


# ---------------------------------------------------------------- main
def main():
    if os.environ.get("THINKING_GATE_FAULT") == "1":     # test-only: exercises the internal-error path
        raise RuntimeError("forced fault")
    stage = MODE
    if MODE == "hook":
        raw = sys.stdin.read()
        try:
            data = json.loads(raw)
            if not isinstance(data, dict):
                raise ValueError("not an object")
        except Exception as e:
            refuse_now("hook input is not valid JSON (%s); blocking (fail closed)" % e)
        name = data.get("command_name")
        if not isinstance(name, str) or not name.strip():
            prompt = data.get("prompt")
            words = prompt.split() if isinstance(prompt, str) else []
            name = words[0] if words else ""
        base = name.strip().lstrip("/").split(":")[-1]
        if not base:
            refuse_now("hook input names no command (no command_name, no prompt); the hook schema may "
                       "have changed; blocking (fail closed)")
        if base == "speckit-plan":
            stage = "plan"
        elif base == "speckit-tasks":
            stage = "tasks"
        else:
            sys.exit(0)         # a present name that is not a gated command
    if stage not in ("plan", "tasks"):
        refuse_now("unknown stage %r (use plan or tasks)" % stage)

    feature = resolve_feature(FEATURE_ARG)
    if feature is None:
        refuse_now("no feature directory: pass one, or set SPECIFY_FEATURE_DIRECTORY, "
                   "or write .specify/feature.json (stage %s)" % stage)
    if feature.startswith("MISMATCH:"):
        refuse_now(feature[len("MISMATCH:"):] + " (stage %s); refusing rather than guess" % stage)
    flabel = label_of(feature)
    if not os.path.isdir(feature):
        fail("feature directory %s does not exist" % flabel)
        done(stage, flabel)

    # R1, R2: hooks
    ext = os.path.join(REPO, ".specify", "extensions.yml")
    hooks = None
    if not os.path.isfile(ext):
        fail(".specify/extensions.yml is missing: the mandatory thinking hooks are not registered")
    else:
        try:
            hooks = parse_extensions(ext)
        except (ValueError, OSError, UnicodeDecodeError) as e:
            fail(".specify/extensions.yml is not in the fixed hook shape the gate understands: %s" % e)
    required = ["invert", "latticework"]
    if hooks is not None:
        for point, items in hooks.items():
            for it in items:
                if it["enabled"] == "true" and it["optional"] == "false":
                    if it.get("condition", "").strip() != "":
                        fail("mandatory hook %s (%s) carries a condition; a mandatory hook may not "
                             "(HookExecutor could skip it silently). Remove the condition or make "
                             "the hook optional" % (it["command"], point))
                    cmd = it["command"].replace(".", "-")
                    if cmd not in required:
                        required.append(cmd)

    # R4: skills available
    found = scan_skills(skill_roots())
    for cmd in required:
        p = find_skill(found, cmd)
        if p is None:
            fail("skill %r is not installed (no SKILL.md with frontmatter name %r or "
                 "'anthropic-skills:%s' under the search roots). Install it under .claude/skills "
                 "or ~/.claude/skills, or list its folder in .specify/thinking-skills.txt"
                 % (cmd, cmd, cmd))
        else:
            notes.append("skill %s found at %s" % (cmd, p))

    # R3: evidence
    spec = os.path.join(feature, "spec.md")
    plan = os.path.join(feature, "plan.md")
    if stage == "plan":
        pm = os.path.join(feature, "premortem.md")
        if not os.path.isfile(pm):
            fail("%s is missing: run /invert on the spec first (after_specify hook)" % label_of(pm))
        else:
            ok, msg = judge_verdict(pm)
            (notes if ok else failures).append(msg)
            if not os.path.isfile(spec):
                fail("%s is missing, so premortem.md cannot be checked for freshness" % label_of(spec))
            else:
                ok, msg = check_not_older(pm, spec)
                (notes if ok else failures).append(msg)
    else:
        lat = os.path.join(feature, "lattice.md")
        if not os.path.isfile(plan):
            fail("%s is missing: run /speckit-plan first" % label_of(plan))
        if not os.path.isfile(lat):
            fail("%s is missing: run /latticework on plan.md first (after_plan hook)" % label_of(lat))
        if os.path.isfile(plan) and os.path.isfile(lat):
            ok, msg = check_not_older(lat, plan)
            (notes if ok else failures).append(msg)
    done(stage, flabel)


try:
    main()
except SystemExit:
    raise
except Exception as exc:                       # fail closed on any bug
    sys.stderr.write("thinking-gate: REFUSED: internal error (%s: %s); blocking (fail closed)\n"
                     % (type(exc).__name__, exc))
    sys.exit(2)
PYEOF

case "${1:-}" in
    --hook)
        mode=hook
        feature_arg=""
        ;;
    plan|tasks)
        mode="$1"
        feature_arg="${2:-}"
        ;;
    *)
        refuse "usage: thinking-gate.sh plan|tasks [feature-dir]   or   thinking-gate.sh --hook"
        ;;
esac

python3 -I -c "$PYCODE" "$repo_root" "$mode" "$feature_arg"
rc=$?
if [ "$rc" -ne 0 ] && [ "$rc" -ne 2 ]; then
    echo "thinking-gate: REFUSED: gate program exited with status $rc (fail closed)" >&2
    exit 2
fi
exit "$rc"
