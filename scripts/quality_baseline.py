#!/usr/bin/env python3
"""Храповик качества: число находок каждого инструмента на файл может только уменьшаться.

Какие инструменты гонять — scripts/quality-tools.json проекта:
  {"tools": {"eslint": {}, "tsc": {"cwd": "web"}, "detekt": {"cmd": [...], "pattern": "^(?P<file>[^:]+):\\d+"}}}
  {} — готовые настройки из BUILTIN; поля cmd, cwd, env, pattern, parser, report, ok_codes перекрывают их; свой инструмент — cmd + pattern.
  report — шаблон XML-отчёта от cwd (** — любые подпапки): Checkstyle, PMD, SpotBugs пишут находки в файл, а не в вывод.
    Старые отчёты удаляются до запуска: упавшая сборка не оставит вчерашний «чистый» отчёт.
  env — переменные окружения для команды ({"ИМЯ": "значение"}), поверх окружения запуска.
  ok_codes — коды выхода штатной работы (с находками и без); любой другой код = инструмент упал, даже если находки есть.
  У готовых настроек свои ok_codes; у своего инструмента по умолчанию [0] (grep — [0, 1]).
База — scripts/quality-baseline.json: {инструмент: {файл: {находка: сколько раз}}}. Находка — правило и сообщение
  без номера строки (сдвиг кода её не меняет: убираются и «12:5», и «line 16» в тексте сообщения); для grep-инструментов —
  группа (?P<msg>…) шаблона, без неё — текст строки после «файл:строка:».
  • новая находка (её нет в базе файла или её стало больше) — отказ, даже если другие в файле ушли;
  • старая база {файл: число} читается как раньше (сравнение по числу) и переписывается в новый вид при --update;
  • уменьшилось — заметка; с --strict — отказ, пока база не сжата --update;
  • --update пишет базу, только если ничего не выросло; --init — заводит базу инструментам, у которых её нет.

python3 scripts/quality_baseline.py               проверка всех инструментов из конфига
python3 scripts/quality_baseline.py --only knip   один инструмент (через запятую — несколько)
python3 scripts/quality_baseline.py --strict      + отказ при несжатой базе
python3 scripts/quality_baseline.py --update [--init]
python3 scripts/quality_baseline.py --report [N]  N файлов с наибольшим числом находок по каждому инструменту
python3 scripts/quality_baseline.py --rename <старый> <новый>   перенос файла: его записи во всех базах переезжают без роста
python3 scripts/quality_baseline.py --reinit --only <инструмент>   база инструмента заново (обновили линтер или его команду)
python3 scripts/quality_baseline.py --audit       что есть в проекте по стекам: конфиг, CI, хук (только чтение)
"""
import glob, json, os, re, subprocess, sys, tempfile
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
# Копия в scripts/ проекта — корень над ней; запуск из папки скилла (рядом SKILL.md) — корень = текущая папка.
ROOT = os.getcwd() if os.path.exists(os.path.join(os.path.dirname(HERE), "SKILL.md")) else os.path.dirname(HERE)
CONFIG = os.path.join(ROOT, "scripts", "quality-tools.json")
BASELINE = os.path.join(ROOT, "scripts", "quality-baseline.json")
VERSION = "2026.12.27.1"  # ГГГГ.ММ.ДД[.N], N — правка за тот же день; копия в проекте старше — отказ
NPX = ["npx", "--no-install"]  # только то, что стоит в проекте: ничего не скачивать
JSCPD_OUT = "{tmp}"           # в cmd jscpd подставляется временная папка отчёта

# Отключения проверок прячут находку комментарием — считаем их, чтобы новое отключение тоже было ростом.
SUPPRESS = (r"eslint-disable|@ts-ignore|@ts-expect-error|@ts-nocheck|oxlint-disable|biome-ignore|type: *ignore|noqa|"
            r"pyright: *ignore|nolint|swiftlint:disable|@Suppress|NOSONAR|# *nosec|NOPMD|CHECKSTYLE[:.]OFF")
# Находка отключения — маркер и правило («noqa: F401», «eslint-disable-next-line no-undef»), а не вся строка: правка кода
# на той же строке (переименование, формат) иначе давала «новое» + «ушло», а --update при росте базу не пишет — тупик.
SUPPRESS_MSG = (r"(?:eslint|oxlint)-disable(?:-next-line|-line)?(?:\s+[\w@/,\s-]*?)?(?=\s*(?:--|\*/|$))"
                r"|biome-ignore\S*(?:\s+[\w/]+)?|@ts-(?:ignore|expect-error|nocheck)|type:\s*ignore(?:\[[^\]]*\])?"
                r"|noqa(?::\s*[A-Z0-9, ]*[A-Z0-9])?|pyright:\s*ignore(?:\[[^\]]*\])?|nolint(?::[\w,]+)?"
                r"|swiftlint:disable(?::\S+)?(?:\s+\w+)*|@Suppress(?:Warnings|FBWarnings)?(?:\([^)]*\))?|NOSONAR|#\s*nosec"
                r"|NOPMD|CHECKSTYLE[:.]OFF(?::\s*\w+)?")
# Отключение с причиной на той же строке — намеренное, не долг: «// eslint-disable-next-line x -- причина»,
# «# noqa: F401 -- причина» (или «— причина», «  # причина»); Java — «@SuppressWarnings("x") // причина»,
# «// NOPMD - причина» (так пишет причину сам PMD). «- » — только с пробелом: «nolint:foo-bar» причиной не станет.
# Атомарная группа (?>…) не даёт регэкспу укоротить правило («F40» вместо «F401»), чтобы обойти проверку причины.
SUPPRESS_REASON = r"\s*(?:--|—|#|//|-\s)\s*\S"
SUPPRESS_LINE = r"^(?P<file>[^:]+):\d+:.*?(?P<msg>(?>" + SUPPRESS_MSG + "))"
BUILTIN = {
    "eslint": {"cmd": NPX + ["eslint", "-f", "json", "."], "parser": "eslint", "ok_codes": [0, 1]},
    # проект с references (корневой tsconfig с "files": []) — cmd: NPX + ["tsc", "-b", "--pretty", "false"]
    "tsc": {"cmd": NPX + ["tsc", "--noEmit", "--pretty", "false"], "pattern": r"^(?P<file>.+?)\(\d+,\d+\): error",
            "ok_codes": [0, 1, 2]},
    # Node 26: «сырая передача» oxc-parser роняет knip в parseSync (пустой вывод — «не разобрать»); обычный разбор тот же.
    "knip": {"cmd": NPX + ["knip", "--reporter", "json"], "parser": "knip", "ok_codes": [0, 1],
             "env": {"KNIP_DISABLE_RAW_TRANSFER": "1"}},
    "jscpd": {"cmd": NPX + ["jscpd", "--reporters", "json", "--output", JSCPD_OUT, "--silent",
                            "--ignore", "**/node_modules/**,**/dist/**,**/build/**,**/.venv/**,**/target/**,**/.gradle/**",
                            "."], "parser": "jscpd",
              "ok_codes": [0, 1]},
    "ruff": {"cmd": ["ruff", "check", "--output-format", "json", "."], "parser": "ruff", "ok_codes": [0, 1]},
    "mypy": {"cmd": ["mypy", ".", "--no-error-summary"], "pattern": r"^(?P<file>[^:\s]+\.pyi?):\d+: error", "ok_codes": [0, 1]},
    "pyright": {"cmd": ["pyright", "--outputjson"], "parser": "pyright", "ok_codes": [0, 1]},
    "vulture": {"cmd": ["vulture", "."], "pattern": r"^(?P<file>[^:\s]+\.py):\d+: ", "ok_codes": [0, 1, 3]},
    "golangci-lint": {"cmd": ["golangci-lint", "run", "./..."], "pattern": r"^(?P<file>[^:\s]+\.go):\d+(:\d+)?: ",
                      "ok_codes": [0, 1]},
    "staticcheck": {"cmd": ["staticcheck", "./..."], "pattern": r"^(?P<file>[^:\s]+\.go):\d+:\d+: ", "ok_codes": [0, 1]},
    "swiftlint": {"cmd": ["swiftlint", "lint", "--quiet"], "pattern": r"^(?P<file>.+?\.swift):\d+(:\d+)?: (warning|error)",
                  "ok_codes": [0, 2]},
    # Java — через Gradle (--continue: находки одного модуля не останавливают другие); код 1 — находки при ignoreFailures
    # false. Упавшая сборка тоже даёт 1, но отчёта тогда нет — отказ. Maven — свои cmd и report (SKILL.md, режим 2).
    "checkstyle": {"cmd": ["./gradlew", "checkstyleMain", "--continue", "-q"], "parser": "checkstyle",
                   "report": "**/build/reports/checkstyle/main.xml", "ok_codes": [0, 1]},
    "pmd": {"cmd": ["./gradlew", "pmdMain", "--continue", "-q"], "parser": "pmd",
            "report": "**/build/reports/pmd/main.xml", "ok_codes": [0, 1]},
    "spotbugs": {"cmd": ["./gradlew", "spotbugsMain", "--continue", "-q"], "parser": "spotbugs",
                 "report": "**/build/reports/spotbugs/main.xml", "ok_codes": [0, 1]},
    # База и конфиг храповика сами содержат тексты отключений — без исключения они находились бы после первого коммита.
    "suppressions": {"cmd": ["git", "grep", "-nIE", SUPPRESS, "--", ".", ":!scripts/quality_baseline.py",
                             ":!scripts/quality-baseline.json", ":!scripts/quality-tools.json",
                             ":!scripts/complexity_guard*", ":!*.md"],
                     "pattern": SUPPRESS_LINE + "(?!" + SUPPRESS_REASON + ")",
                     "explained": SUPPRESS_LINE + "(?=" + SUPPRESS_REASON + ")", "ok_codes": [0, 1]},
}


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


# ---------- разбор вывода: каждый парсер возвращает список (путь, находка), по одному на находку ----------

def parse_eslint(out, _tmp):
    return [(f["filePath"], f"{m.get('ruleId')}: {m.get('message')}") for f in json.loads(out) for m in f.get("messages", [])]


def parse_knip(out, _tmp):
    found = []
    for issue in json.loads(out).get("issues", []):
        for kind, items in issue.items():
            if isinstance(items, list) and kind != "owners":
                found += [(issue["file"], f"{kind}: {it.get('name') if isinstance(it, dict) else it}") for it in items]
    return found


def parse_jscpd(_out, tmp):
    with open(os.path.join(tmp, "jscpd-report.json"), encoding="utf-8") as fh:
        dups = json.load(fh).get("duplicates", [])
    pairs = [(d["firstFile"]["name"], d["secondFile"]["name"]) for d in dups]
    return [(a, f"копия с {b}") for a, b in pairs] + [(b, f"копия с {a}") for a, b in pairs]


def parse_ruff(out, _tmp):
    return [(m["filename"], f"{m.get('code')}: {m.get('message')}") for m in json.loads(out)]


def parse_pyright(out, _tmp):
    diags = json.loads(out).get("generalDiagnostics", [])
    return [(d["file"], f"{d.get('rule', '')}: {d.get('message')}") for d in diags if d.get("severity") == "error"]


# XML-отчёты (Java): вместо вывода парсер получает список файлов отчёта (поле report).

def xml_items(reports, file_tag, item_tag):
    """(файл, элемент находки) из XML-отчётов; теги без пространства имён (у PMD оно есть)."""
    tag = lambda el: el.tag.rsplit("}", 1)[-1]
    return [(f, e) for r in reports for f in ET.parse(r).getroot().iter() if tag(f) == file_tag
            for e in f if tag(e) == item_tag]


def parse_checkstyle(reports, _tmp):
    """Формат Checkstyle — его же пишут detekt (--report xml) и ktlint (--reporter=checkstyle). Правило — хвост source."""
    found = [(f.get("name"), f"{e.get('source', '').rsplit('.', 1)[-1]}: {e.get('message')}")
             for f, e in xml_items(reports, "file", "error")]
    # Checkstyle пишет на языке системы: база с русскими сообщениями в CI (английская локаль) — вся «новая».
    if any(re.search("[а-яА-Я]", msg) for _, msg in found):
        raise ValueError('сообщения на языке системы — в CI они будут другими; добавь в модуль Checker конфига '
                         '<property name="localeLanguage" value="en"/>')
    return found


def parse_pmd(reports, _tmp):
    return [(f.get("name"), f"{v.get('rule')}: {(v.text or '').strip()}") for f, v in xml_items(reports, "file", "violation")]


def spotbugs_file(bug, src_dirs):
    """SpotBugs пишет путь от корня исходников (com/x/Foo.java) — ищем его в папках <SrcDir> отчёта.
    Главная строка — прямой потомок BugInstance; нет её — первая из вложенных (Class, Method)."""
    line = bug.find("SourceLine")
    line = line if line is not None else bug.find(".//SourceLine")
    rel = line.get("sourcepath", "") if line is not None else ""
    return next((os.path.join(d, rel) for d in src_dirs if os.path.exists(os.path.join(d, rel))), rel)


def spotbugs_where(bug):
    """Класс.метод находки (и поле, если есть): текстов сообщений в XML нет без xml:withMessages, а место есть всегда."""
    parts = [(bug.find(t).get("name") if t != "Class" else bug.find(t).get("classname"))
             for t in ("Class", "Method", "Field") if bug.find(t) is not None]
    return ".".join(p for p in parts if p)


def parse_spotbugs(reports, _tmp):
    found = []
    for r in reports:
        root = ET.parse(r).getroot()
        src_dirs = [d.text for d in root.iter("SrcDir") if d.text]
        found += [(spotbugs_file(b, src_dirs), f"{b.get('type')}: {spotbugs_where(b)}") for b in root.iter("BugInstance")]
    return found


PARSERS = {"eslint": parse_eslint, "knip": parse_knip, "jscpd": parse_jscpd, "ruff": parse_ruff, "pyright": parse_pyright,
           "checkstyle": parse_checkstyle, "pmd": parse_pmd, "spotbugs": parse_spotbugs}


def parse_pattern(pattern):
    """Находка — группа (?P<msg>…), если есть, иначе остаток строки после совпадения (сообщение без «файл:строка»)."""
    rx = re.compile(pattern, re.M)

    def rest(m, out):
        if "msg" in rx.groupindex:
            return m.group("msg") or ""
        end = out.find("\n", m.end())
        return out[m.end():end if end >= 0 else len(out)].strip() or m.group(0)
    return lambda out, _tmp: [(m.group("file"), rest(m, out)) for m in rx.finditer(out)]


def finding_key(text):
    """Находка без номеров строк и колонок, пути к проекту и лишних пробелов — чтобы сдвиг кода и другая машина (CI)
    её не меняли."""
    text = re.sub(r"\b\d+:\d+\b|\(\d+,\d+\)", "", str(text).replace(ROOT + os.sep, ""))
    text = re.sub(r"\bline \d+\b", "line N", text)  # «from line 16», «defined on line 40» — ruff F402/F811, mypy
    text = re.sub(r"\((?:can|cannot) be auto-corrected\)", "", text)  # хвост ktlint: есть не во всех версиях
    return re.sub(r"\s+", " ", text).strip()[:300]


# ---------- запуск ----------

def load_tools():
    if not os.path.exists(CONFIG):
        sys.exit(f"✗ quality: нет {os.path.relpath(CONFIG, ROOT)} — сначала --audit, затем конфиг (SKILL.md, режим 2)")
    with open(CONFIG, encoding="utf-8") as fh:
        tools = json.load(fh)["tools"]
    merged = {}
    for name, over in tools.items():
        spec = {**BUILTIN.get(name, {}), **over}
        if "cmd" not in spec or not ("parser" in spec or "pattern" in spec):
            sys.exit(f"✗ quality: у «{name}» нет готовых настроек — укажи cmd и pattern с группой (?P<file>…)")
        merged[name] = spec
    return merged


def to_root(path, cwd):
    full = path if os.path.isabs(path) else os.path.join(cwd, path)
    return os.path.relpath(os.path.normpath(full), ROOT).replace(os.sep, "/")


EXPLAINED = {}  # инструмент → сколько намеренных находок (поле "explained" в настройке)


def install_hint(cwd, missing):
    """Команда установки, если инструмент ждали в node_modules (свежий клон или ворктри без npm ci)."""
    path = os.path.join(cwd, str(missing or ""))
    if "node_modules" not in path.split(os.sep):
        return ""
    pkg = os.path.relpath(path.split(os.sep + "node_modules")[0], ROOT)
    return ": выполни npm ci" + ("" if pkg == "." else f" --prefix {pkg}")


def clear_reports(spec, cwd):
    """Старые XML-отчёты (поле report) — удалить до запуска: упавшая сборка не оставит вчерашний «чистый» отчёт."""
    for old in glob.glob(os.path.join(cwd, spec["report"]), recursive=True) if "report" in spec else []:
        os.remove(old)


def parser_input(name, spec, cwd, res):
    """Что отдать парсеру: вывод команды или список свежих XML-отчётов; отчёта нет — отказ."""
    if "report" not in spec:
        return res.stdout
    found = sorted(glob.glob(os.path.join(cwd, spec["report"]), recursive=True))
    if not found:
        sys.exit(f"✗ quality [{name}]: отчёта {spec['report']} нет (код выхода {res.returncode}) — сборка упала "
                 f"или отчёт XML не включён: {(res.stderr or res.stdout).strip()[-500:]}")
    return found


def run_tool(name, spec):
    """{файл: {находка: сколько раз}}. Отказ, если инструмент упал или его вывод не разобрать."""
    cwd = os.path.join(ROOT, spec.get("cwd", "."))
    parser = PARSERS[spec["parser"]] if "parser" in spec else parse_pattern(spec["pattern"])
    clear_reports(spec, cwd)
    with tempfile.TemporaryDirectory() as tmp:
        cmd = [a.replace(JSCPD_OUT, tmp) for a in spec["cmd"]]
        try:
            res = subprocess.run(cmd, capture_output=True, text=True, cwd=cwd, env={**os.environ, **spec.get("env", {})})
        except FileNotFoundError as e:
            sys.exit(f"✗ quality [{name}]: не найдено {e.filename} — инструмент не установлен{install_hint(cwd, e.filename)}")
        try:
            files = parser(parser_input(name, spec, cwd, res), tmp)
        except (ValueError, KeyError, OSError, ET.ParseError) as e:
            sys.exit(f"✗ quality [{name}]: вывод не разобрать ({e}); stderr: {res.stderr.strip()[-500:]}")
    if res.returncode not in spec.get("ok_codes", [0]):
        sys.exit(f"✗ quality [{name}]: код выхода {res.returncode} — инструмент упал (находок разобрано: {len(files)}): "
                 f"{res.stderr.strip()[-500:]}")
    if "explained" in spec:  # намеренные (с причиной) — не находки, только число для отчёта
        EXPLAINED[name] = len(re.findall(spec["explained"], res.stdout, re.M))
    counts = {}
    for f, text in files:
        per_file = counts.setdefault(to_root(f, cwd), {})
        key = finding_key(text)
        per_file[key] = per_file.get(key, 0) + 1
    return counts


# ---------- база ----------

def read_base():
    if not os.path.exists(BASELINE):
        return {}
    with open(BASELINE, encoding="utf-8") as fh:
        return json.load(fh)


def total(entry):
    return entry if isinstance(entry, int) else sum(entry.values())


def compare_file(name, f, b, c):
    """Одна запись базы против текущих находок файла → (рост, уменьшение). Старая запись-число — по сумме."""
    if isinstance(b, int):
        return ([f"{name}: {f} — {b} → {total(c)}"] if total(c) > b else []), ([f"{name}: {f}"] if total(c) < b else [])
    grown = [f"{name}: {f} — новое{f' ×{n - b.get(k, 0)}' if n - b.get(k, 0) > 1 else ''}: {k}"
             for k, n in sorted(c.items()) if n > b.get(k, 0)]
    shrunk = [f"{name}: {f} — ушло: {k}" for k, n in sorted(b.items()) if c.get(k, 0) < n]
    return grown, shrunk


def compare(name, base, cur):
    grown, shrunk = [], []
    for f in sorted(set(base) | set(cur)):
        g, s = compare_file(name, f, base.get(f, {}), cur.get(f, {}))
        grown += g
        shrunk += s
    return grown, shrunk


def report(results, n):
    for name, cur in results.items():
        print(f"quality [{name}] — находок {sum(map(total, cur.values()))} в {len(cur)} файлах")
        if EXPLAINED.get(name):
            print(f"  + намеренных (с причиной в коде): {EXPLAINED[name]} — не долг, не трогать")
        for f, c in sorted(cur.items(), key=lambda kv: -total(kv[1]))[:n]:
            print(f"  {total(c):5d}  {f}")


def write_base(base, results, init):
    for name, cur in results.items():
        if name not in base and not init:
            sys.exit(f"✗ quality [{name}]: базы нет — заведи её --update --init")
        base[name] = {f: dict(sorted(c.items())) for f, c in sorted(cur.items()) if c}
    with open(BASELINE, "w", encoding="utf-8") as fh:
        json.dump(base, fh, ensure_ascii=False, indent=1, sort_keys=True)
        fh.write("\n")
    print(f"✓ quality: база записана — {os.path.relpath(BASELINE, ROOT)}")


def check(base, results, args):
    grown, shrunk = [], []
    for name, cur in results.items():
        if name not in base:
            sys.exit(f"✗ quality [{name}]: базы нет — заведи её --update --init")
        g, s = compare(name, base[name], cur)
        grown += g
        shrunk += s
    for line in shrunk:
        print(f"↓ {line}")
    if grown:
        print("✗ quality: находок стало больше — исправь новое (база не растёт):")
        print("\n".join(f"  {line}" for line in grown))
        sys.exit(1)
    if "--update" in args:
        return write_base(base, results, "--init" in args)
    if shrunk and "--strict" in args:
        sys.exit("✗ quality: находок меньше, а база не сжата — запусти --update и закрепи тем же коммитом")
    print("✓ quality: роста нет" + (" (есть что сжать: --update)" if shrunk else ""))


# ---------- аудит: что есть в проекте ----------

STACKS = {
    "JS/TS": ["package.json"],
    "Python": ["pyproject.toml", "setup.py", "requirements.txt"],
    "Go": ["go.mod"],
    # «.swift» — сборка без манифеста (swiftc из скрипта): у приложений macOS/iOS чаще всего нет Package.swift
    "Swift": ["Package.swift", ".xcodeproj", ".swift"],
    "Kotlin/Java": ["build.gradle.kts", "build.gradle", "pom.xml"],
}
CHECKS = {
    "JS/TS": {"линтер": ["eslint", "biome", "oxlint"], "типы": ["tsc -", "tsc\"", "tsc\n", "vue-tsc", "typecheck", "type-check"], "мусор": ["knip"],
              "копипаста": ["jscpd"], "тесты": ["vitest", "jest", "playwright"], "покрытие": ["coverage"],
              "зависимости": ["npm audit", "pnpm audit", "yarn audit"], "сложность": ["complexity"],
              "размер файла": ["\"max-lines\"", "'max-lines'", "max-lines:"],
              "связность": ["dependency-cruiser", "depcruise", "madge", "import/no-cycle", "import-x/no-cycle"]},
    "Python": {"линтер": ["ruff", "flake8", "pylint"], "типы": ["mypy", "pyright"], "мусор": ["vulture"],
               "копипаста": ["jscpd"], "тесты": ["pytest"], "покрытие": ["coverage", "--cov"],
               "зависимости": ["pip-audit", "safety"], "сложность": ["complexity", "C901", "lizard"],
               "размер файла": ["too-many-lines", "c0302", "max-module-lines"],
               "связность": ["importlinter", "import-linter", "lint-imports"]},
    "Go": {"линтер": ["golangci"], "типы": ["go build", "go vet"], "мусор": ["staticcheck", "- unused"],
           "копипаста": ["jscpd", "dupl"], "тесты": ["go test"], "покрытие": ["-cover"],
           "зависимости": ["govulncheck"], "сложность": ["gocyclo", "gocognit", "complexity"],
           "связность": ["depguard", "go-arch-lint"]},
    "Swift": {"линтер": ["swiftlint"], "мусор": ["periphery"], "копипаста": ["jscpd"],
              "тесты": ["xcodebuild test", "swift test"], "сложность": ["cyclomatic_complexity", "complexity"],
              "размер файла": ["file_length", "type_body_length"]},
    "Kotlin/Java": {"линтер": ["detekt", "ktlint", "checkstyle", "spotbugs", "pmd", "errorprone", "error-prone"],
                    "мусор": ["UnusedPrivateMethod", "UnusedPrivateField", "UnusedLocalVariable", "UnusedPrivateMember"],
                    "копипаста": ["jscpd", "cpd"],
                    "тесты": ["gradlew test", "gradle test", "gradlew check", "gradlew build", "mvn test", "mvn verify",
                              "mvnw test", "mvnw verify", "mvn install", "mvnw install"],
                    "покрытие": ["jacoco", "kover"],
                    "зависимости": ["dependency-check", "dependencycheck", "snyk"],
                    "сложность": ["complexity"], "размер файла": ["LargeClass", "FileLength", "NcssCount", "ExcessiveClassLength"],
                    "связность": ["archunit", "konsist"]},
}
CONFIG_FILES = ["package.json", "pyproject.toml", "setup.cfg", "requirements.txt", "requirements-dev.txt",
                "eslint.config.js", "eslint.config.mjs", "eslint.config.ts", ".eslintrc.json", ".eslintrc.js", ".eslintrc.cjs",
                "biome.json", "knip.json", "knip.ts", ".jscpd.json", "ruff.toml", ".ruff.toml", "mypy.ini",
                "pyrightconfig.json", ".golangci.yml", ".golangci.yaml", ".swiftlint.yml", "detekt.yml",
                "build.gradle.kts", "build.gradle", "pom.xml", "gradle/libs.versions.toml", "config/checkstyle/checkstyle.xml",
                "checkstyle.xml", "config/pmd/ruleset.xml", "pmd-ruleset.xml", "config/detekt/detekt.yml", "Makefile", "go.mod", ".dependency-cruiser.js",
                ".dependency-cruiser.cjs", ".dependency-cruiser.json", ".madgerc", ".importlinter", ".go-arch-lint.yml"]
CI_GLOBS = [".github/workflows", ".gitlab-ci.yml", ".circleci", "bitbucket-pipelines.yml", "azure-pipelines.yml"]
HOOK_GLOBS = [".husky", "lefthook.yml", ".lefthook.yml", ".pre-commit-config.yaml", "scripts/git-hooks", ".githooks", ".git/hooks/pre-push",
              ".git/hooks/pre-commit"]


def project_dirs():
    skip = {"node_modules", ".git", "dist", "build", ".venv", "venv", "vendor", "Pods"}
    subs = [os.path.join(ROOT, d) for d in sorted(os.listdir(ROOT)) if d not in skip and os.path.isdir(os.path.join(ROOT, d))]
    return [ROOT] + subs


def collect(rel_paths, dirs):
    """{путь от корня: текст} для файлов и папок из rel_paths в каждой из dirs."""
    found = {}
    for d in dirs:
        for rel in rel_paths:
            p = os.path.join(d, rel)
            files = [os.path.join(p, f) for f in sorted(os.listdir(p))] if os.path.isdir(p) else [p]
            found.update({os.path.relpath(f, ROOT): read_lower(f) for f in files if os.path.isfile(f)})
    return found


def read_lower(path):
    with open(path, encoding="utf-8", errors="replace") as fh:
        return fh.read().lower()


def stacks_found(dirs):
    names = {d: set(os.listdir(d)) for d in dirs}
    has = lambda marker: [os.path.relpath(d, ROOT) for d in dirs if any(n == marker or n.endswith(marker) for n in names[d])]
    return {s: sorted({p for m in markers for p in has(m)}) for s, markers in STACKS.items() if any(has(m) for m in markers)}


def where(words, texts):
    return sorted(f for f, t in texts.items() if any(w.lower() in t for w in words))


def audit():
    dirs = project_dirs()
    stacks = stacks_found(dirs)
    if not stacks:
        sys.exit("✗ quality: стек не распознан — нет package.json, pyproject.toml, go.mod, Package.swift, *.swift, build.gradle, pom.xml")
    configs, ci, hooks = collect(CONFIG_FILES, dirs), collect(CI_GLOBS, [ROOT]), collect(HOOK_GLOBS, [ROOT])
    print("Совпадения по словам — это улики, не вердикт: открой файл и проверь (слово могло встретиться в комментарии).")
    for stack, places in stacks.items():
        print(f"\n## {stack} — {', '.join(places)}")
        print("| проверка | в конфиге | в CI | в хуке |\n|---|---|---|---|")
        for check_name, words in CHECKS[stack].items():
            cells = [", ".join(where(words, t)) or "—" for t in (configs, ci, hooks)]
            print(f"| {check_name} | " + " | ".join(cells) + " |")
    copies = stale_copies(os.path.join(ROOT, "scripts"), "complexity-guard", ["complexity_guard.py", "complexity_guard_eslint.mjs",
                                                                                       "complexity_guard_oxlint.mjs"])
    copies += stale_copies(os.path.join(ROOT, "scripts"), "quality-baseline", ["quality_baseline.py"])
    if copies:
        print("\n## Устаревшие копии стражей в проекте\n" + "\n".join(f"- {c}" for c in copies))
    rights = os.path.join(ROOT, ".github", "rights-paths")
    print("\n## Пути прав для rights-review\n" + ("- .github/rights-paths — есть, сверь с кодом" if os.path.exists(rights)
          else "- .github/rights-paths — нет: хук PR угадывает по словам в путях (режим 2, шаг 5)"))


# ---------- вход ----------

def selected(tools, args):
    if "--only" not in args:
        return tools
    i = args.index("--only")
    if i + 1 >= len(args) or args[i + 1].startswith("--"):
        sys.exit("✗ quality: --only <инструмент>[,<инструмент>…]")
    names = args[i + 1].split(",")
    unknown = [n for n in names if n not in tools]
    if unknown:
        sys.exit(f"✗ quality: нет в конфиге: {', '.join(unknown)}")
    return {n: tools[n] for n in names}


def rename(args):
    i = args.index("--rename")
    if len(args) < i + 3:
        sys.exit("✗ quality: --rename <старый путь> <новый путь>")
    old, new = args[i + 1], args[i + 2]
    base = read_base()
    moved = [name for name, files in base.items() if old in files]
    for name in moved:
        a, b = base[name].pop(old), base[name].get(new, {})
        if isinstance(a, int) or isinstance(b, int):
            base[name][new] = total(a) + total(b)
        else:
            base[name][new] = {k: a.get(k, 0) + b.get(k, 0) for k in sorted(set(a) | set(b))}
    if moved:
        write_base(base, {}, False)
    print(f"quality: {old} → {new} в {', '.join(moved)}" if moved else f"quality: {old} в базе нет — переносить нечего")


def init_missing(base, results):
    """--update --init: база для инструментов, у которых её нет; остальные идут в обычную проверку."""
    missing = {n: r for n, r in results.items() if n not in base}
    if missing:
        write_base(base, missing, True)
    return {n: r for n, r in results.items() if n not in missing}


def reinit(base, results):
    """--reinit --only <инструмент>: база инструмента заново — после обновления линтера или смены его команды
    сообщения другие, и обычный --update отказал бы (всё «новое»). Без --only не работает: остальные базы не трогаем."""
    for name, cur in results.items():
        was = sum(map(total, base.get(name, {}).values()))
        print(f"quality [{name}]: база заново — было находок {was}, стало {sum(map(total, cur.values()))}")
        base.pop(name, None)
    write_base(base, results, True)


def stop_if_stale():
    """Копия в проекте старше скилла — отказ: проверять устаревшими правилами нельзя. В CI скилла нет — молчит."""
    stale = stale_copies(HERE, "quality-baseline", ["quality_baseline.py"])
    if stale:
        sys.exit("\n".join(f"✗ quality: {line}" for line in stale))


def main():
    args = sys.argv[1:]
    if "--version" in args:
        return print(VERSION)
    if "--audit" in args:  # сам перечислит устаревшие копии
        return audit()
    stop_if_stale()
    if "--rename" in args:
        return rename(args)
    if "--reinit" in args and "--only" not in args:
        sys.exit("✗ quality: --reinit только с --only <инструмент> — базы остальных не трогаем")
    tools = selected(load_tools(), args)
    results = {name: run_tool(name, spec) for name, spec in tools.items()}
    if "--report" in args:
        i = args.index("--report")
        return report(results, int(args[i + 1]) if args[i + 1:i + 2] and args[i + 1].isdigit() else 20)
    base = read_base()
    if "--reinit" in args:
        return reinit(base, results)
    if "--init" in args and "--update" in args:
        results = init_missing(base, results)
        if not results:
            return
    check(base, results, args)


if __name__ == "__main__":
    main()
