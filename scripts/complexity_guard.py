#!/usr/bin/env python3
"""Храповик сложности функций для любого стека. Одна команда на весь проект, у каждого стека свой счётчик:
  • JS/TS — ESLint (complexity_guard_eslint.mjs рядом), если в проекте есть eslint: он считает и `?.`, `??`, умолчания;
  • всё остальное (Python, Go, Swift, Kotlin, Java, C#, C/C++, Rust…) — lizard.
  Нет eslint в проекте — JS/TS тоже считает lizard (и вывод это пишет). --no-js — JS/TS не трогать вовсе
  (у проекта свой страж на JS/TS).

База — у каждого счётчика своя: scripts/complexity-baseline.json (lizard), scripts/complexity-baseline-js.json (ESLint).
По файлу убывающие списки значений выше порога, без имён и строк (переименование функции внутри файла ничего не ломает).
  • функция выше порога, которой нет в базе, или выросшая — отказ;
  • уменьшилось — заметка; с --strict — отказ, пока база не сжата --update;
  • --update пишет базу, только если ничего не выросло; --init — только при пустой базе;
  • --rename <старый> <новый> — перенос файла: запись переезжает без роста.

python3 scripts/complexity_guard.py [путь…]     проверка (без путей — весь проект; пути — файлы или папки)
python3 scripts/complexity_guard.py --strict    то же + отказ при несжатой базе
python3 scripts/complexity_guard.py --update    сжать базу (--init — создать, только если базы нет)
python3 scripts/complexity_guard.py --rename <старый путь> <новый путь>
python3 scripts/complexity_guard.py --report [N] N самых сложных функций по каждому стеку (по умолчанию 20)
"""
import csv, fnmatch, io, json, os, re, shutil, subprocess, sys

VERSION = "2026.12.07.2"  # ГГГГ.ММ.ДД[.N], N — правка за тот же день; копия в проекте старше — предупреждение
LIMITS = {"ccn": 15, "nesting": 4}
EXCLUDE = ["*/node_modules/*", "*/.git/*", "*/vendor/*", "*/dist/*", "*/dist-*/*", "*/build/*", "*/.next/*", "*/Pods/*",
           "*/.venv/*", "*/venv/*", "*/__pycache__/*", "*/DerivedData/*", "*/.build/*", "*.min.js", "*.d.ts",
           "*/test/*", "*/tests/*", "*/__tests__/*", "*_test.go", "*.test.*", "*.spec.*", "*/test_*.py", "*Tests/*",
           "*/.claude/worktrees/*"]  # копии репозитория других сессий Claude Code — не наш код
TS_EXT = (".ts", ".tsx", ".mts", ".cts")
JS_EXT = TS_EXT + (".js", ".jsx", ".mjs", ".cjs")
HERE = os.path.dirname(os.path.abspath(__file__))
# Копия в scripts/ проекта — корень над ней, откуда бы ни звали (CI может звать из backend/).
# Запуск из папки скилла (рядом SKILL.md; разбор без установки, где бы скилл ни лежал) — корень = текущая папка.
ROOT = os.getcwd() if os.path.exists(os.path.join(os.path.dirname(HERE), "SKILL.md")) else os.path.dirname(HERE)
BASELINE = os.path.join(ROOT, "scripts", "complexity-baseline.json")
ESLINT_GUARD = os.path.join(HERE, "complexity_guard_eslint.mjs")
TAG = "complexity [lizard"


def version_of(path):
    """VERSION из копии скрипта; копия без VERSION — старше любой версии (пустой кортеж)."""
    try:
        with open(path, encoding="utf-8") as fh:
            m = re.search(r'VERSION = "([0-9.]+)"', fh.read())
    except OSError:
        return None
    return tuple(int(x) for x in m.group(1).split(".")) if m else ()


def stale_copies(project_dir, skill, names):
    """Строки про копии в project_dir, которые старше скилла на этой машине. Скилла нет (CI) — пусто."""
    skill_dir = os.path.expanduser(f"~/.claude/skills/{skill}/scripts")
    out = []
    for n in names:
        mine, fresh = version_of(os.path.join(project_dir, n)), version_of(os.path.join(skill_dir, n))
        if mine is not None and fresh and mine < fresh and os.path.realpath(project_dir) != os.path.realpath(skill_dir):
            have = ".".join(f"{x:02}" for x in mine) or "без версии"
            out.append(f"копия scripts/{n} ({have}) старше скилла ({'.'.join(f'{x:02}' for x in fresh)}) — обнови: cp {skill_dir}/{n} scripts/")
    return out


def lizard_cmd():
    if shutil.which("lizard"):
        return ["lizard"]
    if shutil.which("uvx"):
        return ["uvx", "lizard"]
    sys.exit("✗ complexity: нет lizard — pipx install lizard (или uv: uvx lizard)")


def has_eslint(d):
    return os.path.exists(os.path.join(d, "node_modules", "eslint", "package.json"))


def project_dirs():
    """Корень и подпапки первого уровня — там ищется eslint."""
    return [ROOT] + sorted(os.path.join(ROOT, d) for d in os.listdir(ROOT) if os.path.isdir(os.path.join(ROOT, d)))


def eslint_dir():
    """Папка, где лежит node_modules/eslint: COMPLEXITY_ESLINT_FROM, корень или подпапка первого уровня."""
    env = os.environ.get("COMPLEXITY_ESLINT_FROM")
    found = next((d for d in ([env] if env else []) + project_dirs() if has_eslint(d)), None)
    return found if found and os.path.exists(ESLINT_GUARD) else None


def eslint_missing_hint():
    """eslint записан в package.json, но не установлен (свежий клон, ворктри) — что выполнить; иначе None."""
    for d in project_dirs():
        try:
            with open(os.path.join(d, "package.json"), encoding="utf-8") as fh:
                declared = '"eslint"' in fh.read()
        except OSError:
            continue
        if declared and not has_eslint(d):
            rel = os.path.relpath(d, ROOT)
            cmd = "npm ci" if rel == "." else f"npm ci --prefix {rel}"
            return f"⚠ complexity: eslint есть в {rel}/package.json, но не установлен — JS/TS пока считает lizard (занижает). Поставь: {cmd}"
    return None


def eslint_has_ts(d):
    """Есть ли @typescript-eslint/parser там же, откуда complexity_guard_eslint.mjs его загрузит (резолв Node, как у pnpm)."""
    js = "require('module').createRequire(process.argv[1] + '/package.json').resolve('@typescript-eslint/parser')"
    return subprocess.run(["node", "-e", js, d], capture_output=True).returncode == 0


def eslint_ext(args):
    """Расширения, которые считает ESLint: все JS/TS; без TS-парсера — только JS (TS уходит lizard); нет ESLint — ничего."""
    if "--no-js" in args:
        return ()
    d = eslint_dir()
    if d is None:
        hint = os.path.exists(ESLINT_GUARD) and eslint_missing_hint()
        if hint:
            print(hint, file=sys.stderr)
        return ()
    return JS_EXT if eslint_has_ts(d) else tuple(e for e in JS_EXT if e not in TS_EXT)


def measure(paths, skip_ext):
    cmd = lizard_cmd() + ["-Ens", "--csv", "--working_threads=4"]
    for pattern in EXCLUDE + ["*" + e for e in skip_ext]:
        cmd += ["-x", pattern]
    out = subprocess.run(cmd + (paths or ["."]), capture_output=True, text=True, cwd=ROOT)
    if out.returncode not in (0, 1):
        sys.exit(f"✗ complexity: lizard упал: {out.stderr.strip()[:500]}")
    cur, funcs = {}, []
    for row in csv.reader(io.StringIO(out.stdout)):
        if len(row) < 12 or not row[1].isdigit():
            continue
        f = os.path.relpath(os.path.join(ROOT, row[6]), ROOT).replace(os.sep, "/")
        vals = {"ccn": int(row[1]), "nesting": int(row[11])}
        cur.setdefault(f, {r: [] for r in LIMITS})
        funcs.append((vals["ccn"], vals["nesting"], f, row[9], row[7]))
        for r, lim in LIMITS.items():
            if vals[r] > lim:
                cur[f][r].append((vals[r], row[7], int(row[9])))
    return cur, funcs


ANON = {"(anonymous)", "(anon)", "<lambda>", ""}


def pair_by_name(cur, base, present):
    """Запись базы [значение, имя] ↔ функция с тем же именем. Имя есть в файле, но ниже порога — упростилась.
    Остаток базы (старый формат без имён, анонимные, исчезнувшие имена) — пул для сопоставления по позиции."""
    used, pairs, pool, shrunk = set(), [], [], False
    for b in sorted(base, key=lambda e: -(e[0] if isinstance(e, list) else e)):
        bv, bn = (b[0], b[1]) if isinstance(b, list) else (b, None)
        i = next((k for k, e in enumerate(cur) if k not in used and bn not in ANON and bn and e[1] == bn), None)
        if i is not None:
            used.add(i)
            pairs.append((cur[i], bv))
        elif bn and bn not in ANON and bn in present:
            shrunk = True
        else:
            pool.append(bv)
    return [e for k, e in enumerate(cur) if k not in used], pairs, pool, shrunk


def match(cur, base, present):
    """→ (пары (функция, значение в базе или None), уменьшилось ли). Новая сложная функция при упрощённой старой — рост:
    имя старой ещё в файле, её запись не уходит в пул. Переименование — старого имени в файле нет, пара по позиции."""
    cur = sorted(cur, key=lambda e: -e[0])
    rest, pairs, pool, shrunk = pair_by_name(cur, base, present)
    pairs += [(e, pool[k] if k < len(pool) else None) for k, e in enumerate(rest)]
    shrunk = shrunk or len(pool) > len(rest) or any(bv is not None and e[0] < bv for e, bv in pairs)
    return pairs, shrunk


def compare(base, cur, present):
    grown, shrunk = [], []
    for f, rules in cur.items():
        for r, lim in LIMITS.items():
            pairs, sh = match(rules[r], base.get(f, {}).get(r, []), present.get(f, set()))
            for (v, name, line), bv in pairs:
                if bv is None or v > bv:
                    grown.append(f"{f}:{line} {r} {name}: {v} (в базе {bv if bv is not None else f'нет, порог ≤{lim}'})")
            if sh:
                shrunk.append(f"{f} {r}")
    return grown, shrunk


def write_base(base, cur, full):
    for f, rules in cur.items():
        e = {r: [[v, n] for v, n, _ in sorted(rules[r], reverse=True)] for r in LIMITS if rules[r]}
        if e:
            base[f] = e
        else:
            base.pop(f, None)
    if full:
        base = {f: e for f, e in base.items() if f in cur}
    os.makedirs(os.path.dirname(BASELINE), exist_ok=True)
    keys = sorted(base)
    body = ",\n".join(f"{json.dumps(k, ensure_ascii=False)}: {json.dumps(base[k])}" for k in keys)
    with open(BASELINE, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("{\n" + body + "\n}\n" if keys else "{}\n")
    print(f"{TAG}]: база обновлена, файлов в ней {len(keys)}")


def rename(old, new):
    """Перенос записи без роста — для обеих баз (ESLint и lizard)."""
    done = 0
    for path in (BASELINE, os.path.join(ROOT, "scripts", "complexity-baseline-js.json")):
        if not os.path.exists(path):
            continue
        base = json.load(open(path, encoding="utf-8-sig"))
        if old in base:
            base[new] = base.pop(old)
            keys = sorted(base)
            body = ",\n".join(f"{json.dumps(k, ensure_ascii=False)}: {json.dumps(base[k])}" for k in keys)
            with open(path, "w", encoding="utf-8", newline="\n") as fh:
                fh.write("{\n" + body + "\n}\n")
            done += 1
    print(f"complexity: {old} → {new}" if done else f"complexity: {old} в базах нет — переносить нечего")
    return 0


def resolve_path(a):
    """Путь из аргумента → «./путь от корня»: от текущей папки или от корня (git diff отдаёт пути от корня).
    Вид «./…» — чтобы шаблоны EXCLUDE (*/tests/*) срабатывали так же, как при полном прогоне, и не задевали путь к проекту.
    Путь вне корня (разбор чужой папки из папки скилла) остаётся абсолютным."""
    for p in (os.path.abspath(a), os.path.join(ROOT, a)):
        if os.path.exists(p):
            rel = os.path.relpath(p, ROOT)
            return p if rel.startswith("..") else "./" + rel.replace(os.sep, "/")
    return None


def is_dir(p):
    return os.path.isdir(os.path.join(ROOT, p))


def excluded(p):
    """lizard применяет -x только при обходе папок, к явно переданному файлу — нет: фильтруем сами, как при полном прогоне."""
    return not is_dir(p) and any(fnmatch.fnmatch(p, pat) for pat in EXCLUDE)


def split_paths(args, es_ext):
    """Пути из аргументов → (все, для lizard, для ESLint). Папка идёт обоим, файл — своему счётчику."""
    raw = [a for a in args if not a.startswith("--") and not a.isdigit()]
    paths = [p for p in map(resolve_path, raw) if p and not excluded(p)]
    lz = [p for p in paths if is_dir(p) or not p.endswith(es_ext or (" ",))]
    js = [p for p in paths if es_ext and (is_dir(p) or p.endswith(es_ext))]
    return paths, lz, js


def tracked_js(es_ext):
    """Без путей ESLint берёт только файлы под git: сборка, .venv и прочее из .gitignore не попадают."""
    out = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                         capture_output=True, text=True, cwd=ROOT)
    if out.returncode != 0:
        return []
    return [f for f in out.stdout.split("\0") if f.endswith(es_ext) and os.path.isfile(os.path.join(ROOT, f))]


def run_eslint(args, js, es_ext):
    flags = [a for a in args if a.startswith("--") or a.isdigit()]
    if not js:  # весь проект: список файлов под git, --all — чтобы база считалась полной
        js, flags = tracked_js(es_ext), flags + ["--all"]
    env = dict(os.environ, COMPLEXITY_ESLINT_FROM=eslint_dir() or ROOT)
    return subprocess.run(["node", ESLINT_GUARD] + flags + js, cwd=ROOT, env=env).returncode


def report(label, funcs, n):
    print(f"— {label}: {n} худших —\n{'ccn':>4} {'влож':>4}  место")
    for ccn, ns, f, line, name in sorted(funcs, reverse=True)[:n]:
        print(f"{ccn:>4} {ns:>4}  {f}:{line} {name}")
    return 0


def lizard_label(args, es_ext):
    if "--no-js" in args:
        return f"{TAG} · без JS/TS]"
    if es_ext == JS_EXT:
        return f"{TAG} · без JS/TS — их считает ESLint]"
    if es_ext:
        return f"{TAG} · TS тоже — нет @typescript-eslint/parser; lizard не считает ?. и ?? — занижает]"
    return f"{TAG} · все языки, включая JS/TS — нет eslint; lizard не считает ?. и ?? — занижает]"


def present_names(funcs):
    """{файл: имена всех функций в нём} — чтобы знать, упростилась ли функция из базы или исчезла."""
    present = {}
    for _, _, f, _, name in funcs:
        present.setdefault(f, set()).add(name)
    return present


def run_lizard(args, lz, es_ext):
    flag = lambda n: n in args
    label = lizard_label(args, es_ext)
    skip_ext = JS_EXT if "--no-js" in args else es_ext
    base = json.load(open(BASELINE, encoding="utf-8-sig")) if os.path.exists(BASELINE) else {}
    cur, funcs = measure(lz, skip_ext)
    present = present_names(funcs)
    if flag("--report"):
        return report(label, funcs, next((int(a) for a in args if a.isdigit()), 20))
    grown, shrunk = compare(base, cur, present)
    if flag("--update"):
        if flag("--init") and base:
            print(f"✗ {label}: --init только для пустой базы. Перенёс файл — --rename <старый> <новый>.", file=sys.stderr)
            return 1
        if grown and not flag("--init"):
            print(f"✗ {label}: базу можно только уменьшать, выросло:\n" + "\n".join(grown), file=sys.stderr)
            return 1
        write_base(base, cur, not lz)
        return 0
    if grown:
        print(f"✗ {label}: сложность выросла (ветвлений ≤{LIMITS['ccn']}, вложенность ≤{LIMITS['nesting']}).",
              file=sys.stderr)
        print("\n".join(grown), file=sys.stderr)
        print("Раздели функцию, а не поднимай базу. Уменьшение закрепляется: --update", file=sys.stderr)
        return 1
    if shrunk and flag("--strict"):
        print(f"✗ {label}: уменьшилось, а база нет — --update:\n" + "\n".join(shrunk), file=sys.stderr)
        return 1
    print(f"✓ {label}: не выросла" + (f"; освободилось мест: {len(shrunk)} (--update)" if shrunk else ""))
    return 0


def warn_stale():
    for line in stale_copies(HERE, "complexity-guard", ["complexity_guard.py", "complexity_guard_eslint.mjs"]):
        print(f"⚠ complexity: {line}", file=sys.stderr)


def main():
    args = sys.argv[1:]
    if "--version" in args:
        return print(VERSION) or 0
    warn_stale()
    if "--rename" in args:
        i = args.index("--rename")
        return rename(*args[i + 1:i + 3]) if len(args) >= i + 3 else sys.exit("--rename <старый> <новый>")
    es_ext = eslint_ext(args)
    paths, lz, js = split_paths(args, es_ext)
    if any(not a.startswith("--") and not a.isdigit() for a in args) and not paths:
        print("✓ complexity: изменённых файлов с кодом нет")
        return 0
    codes = []
    if es_ext and (js or not paths):
        codes.append(run_eslint(args, js, es_ext))
    if lz or not paths:
        codes.append(run_lizard(args, lz, es_ext))
    return max(codes or [0])


if __name__ == "__main__":
    sys.exit(main())
