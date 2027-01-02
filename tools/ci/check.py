#!/usr/bin/env python3
"""Прогоны игры на нескольких машинах.

  check.py plan             разложить список по машинам, итог - в GITHUB_OUTPUT
  check.py run "<пачка>"    прогнать пачку на этой машине, по числу ядер и ещё один сразу

Пачка: «сценарий,буквы,минуты,пометки» через точку с запятой. Полный список - check.list. Строка «прогоны: elder jes; shop o; menu»
в сообщении коммита оставляет только названное; «save +BUILTO_RELOAD» - то же с такой переменной окружения, «shipyard k13 =1700» - с таким
пределом в секундах, «defend c @11» - с зерном 11, «camp @7б» - повтор с обычным зерном (у него своё имя в журналах),
отдельный «!» - один заход, даже если провал; «indiaman liner1:rwmq» - два слова сценарию (запятая внутри слова пишется «/», «-» - без букв).

Строка «порознь: да» рядом с «прогоны:» - каждому прогону своя машина.

Сравнение времени: строка «пара: <дерево> load g; load b» вместо «прогоны:» - по машине на прогон, ничего рядом; вперемежку прежняя игра
(готовая, из кэша по её дереву) и эта, дважды, потом обе с отладчиком. Вместо дерева «-» - только эта.
«hoist ni ~» - как обычный прогон, без ровных кадров и отладчика, трижды.

Снимки: строка «снять: имя; имя» - по машине на сценарий tools/ci/shoot/<имя>.gd (кладёт его туда только сам заказ). Игра идёт с окном,
в живом режиме (tests/run_live.gd), кадры t.shot(...) и журнал уходят в архив.
"""
import json
import os
import re
import signal
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
GODOT = os.environ.get("GODOT", "godot")
SEED = "7"
LANES = (os.cpu_count() or 2) + 1  # прогонов сразу: ядер у машин четыре (подготовка идёт на такой же), но половину времени прогон ждёт часов
AIM = 3  # минут на дорожку; дольше идут только неделимые прогоны. Вес в списке - минуты прогона на занятой машине
MOST = 17  # машин: одновременно работ не больше двадцати; подготовка к этому времени уже кончилась, а три места - съёмке
LIMIT = 20 * 60  # секунд на прогон, если не сказано иное
# Строгая куча: «gang m +HEAP», «run split 7 t heap». Только без подрезания brk: связка открыта с RTLD_DEEPBIND и берёт память у libc, а движок -
# у подставленной кучи, и обе двигают один brk под разными замками. С подрезанием память портила сама проверка: 19 из 20 без всякой игры, см. heaps.
RAW = ["env", "LD_PRELOAD=/lib/x86_64-linux-gnu/libc_malloc_debug.so.0", "GLIBC_TUNABLES=glibc.malloc.check=3"]  # прежний вид, только для опыта heaps
HEAP = [*RAW[:2], RAW[2] + ":glibc.malloc.trim_threshold=17179869184:glibc.malloc.top_pad=67108864"]
AGAIN = 8 * 60  # провал дольше этого второй раз не гоняем: машине отпущено 50 минут
QUIET = 240  # после ошибки в коде прогон часто замирает: столько ждём вывода и снимаем
DUMB = 360  # и без ошибки столько молчат только зависшие
LOGS = os.environ.get("CHECK_LOGS", "/tmp/check")


def read_list():
    out = []
    for line in open(f"{HERE}/check.list", encoding="utf-8"):
        p = line.split("#")[0].split()
        if p:
            out.append((p[0], "" if p[1] == "-" else p[1], float(p[2]), " ".join(w for w in p[3:] if w == "дым" or w[0] in "=@")))
    return out


def wanted(full, text):
    """Названное в сообщении коммита. Веса - из списка, незнакомому дают три минуты."""
    asked = [w.split() for m in re.findall(r"^прогоны:(.*)$", text, re.M) for w in m.split(";") if w.strip()]
    if not asked or asked == [["всё"]]:  # «прогоны: всё; снять: …» - полный и съёмка одним заказом
        return full
    out = []
    for p in asked:
        env = [w[1:] for w in p if re.fullmatch(r"\+(BUILTO_\w+|TRACE|HEAP|CORE)", w)] + [w for w in p if re.fullmatch(r"=\d{2,4}|@\d{1,6}\w?|!", w)]
        p = [w for w in p if w[0] not in "+=@!"]
        was = len(out)
        same = [q for q in full if q[0] == p[0]]
        if len(p) == 1:
            out += same or [(p[0], "", 3.0, "")]
        for part in ["" if q == "-" else q for q in p[1:]]:
            out += [q for q in same if q[1] == part] or [(p[0], part, max(2.0, 1.2 * len(part)), "")]
        if any(w[0] == "@" for w in env):  # названное зерно заменяет зёрна из списка, а не прибавляется к ним
            seen = {}
            for q in out[was:]:
                seen.setdefault((q[0], q[1]), (q[0], q[1], q[2], " ".join(w for w in q[3].split() if w[0] != "@")))
            out[was:] = list(seen.values())
        least = max([int(w[1:]) / 120 for w in env if w[0] == "="], default=0.0)  # просят долгий предел - значит, долгий
        out[was:] = [(a, b, max(t, least), " ".join([d] * bool(d) + env)) for a, b, t, d in out[was:]]
    return out


def spread(jobs):
    """Жадно: самое долгое - на самую свободную дорожку."""
    return pack(jobs, MOST)


def pack(jobs, most):
    n = max(1, min(most, -(-sum(j[2] for j in jobs) // (LANES * AIM)))) if jobs else 0
    lanes = [[0.0, i % int(n)] for i in range(int(n) * LANES)] if n else []
    out = [[] for _ in range(int(n))]
    for j in sorted(jobs, key=lambda q: -q[2]):
        k = min(lanes, key=lambda q: q[0])
        k[0] += j[2]
        out[k[1]].append(j)
    return [m for m in out if m]


def plan():
    text = subprocess.run(["git", "log", "-1", "--format=%B"], capture_output=True, text=True, cwd=ROOT).stdout
    pair = re.search(r"^пара: +(-|[0-9a-f]{40}) +(.*)$", text, re.M)
    two = [{"what": " ".join(w.split()), "name": "-".join(w.replace("~", "").split()), "tree": "" if pair[1] == "-" else pair[1]} for w in pair[2].split(";") if w.strip()] if pair else []
    machines = [] if pair or re.search(r"^снять:", text, re.M) and not re.search(r"^прогоны:", text, re.M) else spread(wanted(read_list(), text))
    if re.search(r"^порознь", text, re.M) and re.search(r"^прогоны:", text, re.M):  # каждому прогону своя машина, долгие вперёд
        machines = [[j] for j in sorted(wanted(read_list(), text), key=lambda q: -q[2])]
    rows = [{"n": i + 1, "jobs": ";".join(f"{a},{b},{t:g},{d}" for a, b, t, d in m)} for i, m in enumerate(machines)]
    for r in rows:
        print(r["n"], r["jobs"])
    with open(os.environ.get("GITHUB_OUTPUT", os.devnull), "a", encoding="utf-8") as f:
        f.write("machines=" + json.dumps(rows, ensure_ascii=False) + "\n")
        shoots = re.search(r"^снять: +(.*)$", text, re.M)
        f.write("shoots=" + json.dumps([q.strip() for q in shoots[1].split(";") if q.strip()] if shoots else [], ensure_ascii=False) + "\n")
        f.write("pairs=" + json.dumps(two, ensure_ascii=False) + "\n")
        # «сан: 5207 asan split 7 g x4; tsan menu» - заходы под проверкой адресов или гонок; число - запуск, в котором собран движок («движок: да»)
        san = re.search(r"^сан: +(\d+) +(.*)$", text, re.M)
        sans = []
        for q in san[2].split(";") if san else []:
            kind, what, *w = q.split()
            times = next((int(i[1:]) for i in w if re.fullmatch(r"x\d+", i)), 1)
            w = [i for i in w if not re.fullmatch(r"x\d+", i)]
            sans += [{"kind": kind, "engine": san[1], "args": "--menu" if what == "menu" else " ".join([("--shoot" if what.startswith("x_") else "--auto"), what, *w]), "name": "_".join([kind, what, *w[1:], str(i + 1)])} for i in range(times)]
        f.write("sans=" + json.dumps(sans, ensure_ascii=False) + "\n")
        # «движок: да» - собрать оба движка с проверкой, «движок: linux android» - названные; «годот: 5207 имя» - взять движок, собранный тем запуском
        eng = re.search(r"^движок: +([\w ]+)$", text, re.M)
        f.write("engines=" + json.dumps([] if not eng else ["asan", "tsan"] if eng[1].strip() == "да" else eng[1].split()) + "\n")
        mine = re.search(r"^годот: +(\d+ +[\w.-]+)$", text, re.M)
        f.write("mine=" + (mine[1] if mine else "") + "\n")
        pack = re.search(r"^пакет: +(-|\d+ +[\w.-]+(?: +[0-9a-f]{128})?)$", text, re.M)
        f.write("package=" + (pack[1] if pack else "") + "\n")


def threads(pid):
    """Кто из потоков считает, а кто ждёт: по секунде работы ядра на поток. Все ждут - взаимная блокировка, кто-то считает - долгая работа."""
    def busy():
        out = {}
        for q in os.listdir(f"/proc/{pid}/task"):
            name, _, rest = open(f"/proc/{pid}/task/{q}/stat").read().partition(" (")[2].rpartition(") ")
            w = rest.split()
            out[q] = (name, w[0], int(w[11]) + int(w[12]))
        return out
    try:
        a = busy()
        time.sleep(1)
        def at(q):  # ядро, вызов и адрес, на котором ждут: одинаковый адрес у двух потоков - одна и та же задвижка
            try:
                c = open(f"/proc/{pid}/task/{q}/syscall").read().split()
                return f"{open(f'/proc/{pid}/task/{q}/wchan').read()} {' '.join(c[:4])}"
            except OSError:
                return "?"
        return "".join(f"  поток {q} {n}: {s}, {at(q)}, за секунду работал {(c - a[q][2]) / os.sysconf('SC_CLK_TCK'):.2f} с, всего {c / os.sysconf('SC_CLK_TCK'):.1f} с\n" for q, (n, s, c) in busy().items() if q in a)
    except OSError:
        return ""


def play(what, letters, flags, log):
    """Один заход: (код, секунды, весь вывод)."""
    seed = next((re.match(r"@(\d+)", k)[1] for k in flags if k[0] == "@"), SEED)
    args = ["--menu"] if what == "menu" else ["--auto", what, seed] + (letters.replace("/", ",").split(":") if letters else [])
    t = time.monotonic()
    with tempfile.TemporaryDirectory() as home, open(log, "wb").close() or open(log, "ab") as f:  # дописывать в конец: туда же пишет и служба
        # Своя папка у каждого: миры и настройки соседей не мешают.
        env = os.environ | {k: "1" for k in flags if k.startswith(("BUILTO_", "TRACE"))} | {"BUILTO_LIGHT": "1", "XDG_DATA_HOME": f"{home}/data", "XDG_CONFIG_HOME": f"{home}/config", "XDG_CACHE_HOME": f"{home}/cache"}
        # Меню жмут пальцем, а без окна касания в кнопки не попадают.
        tight = HEAP if "HEAP" in flags else []
        if "CORE" in flags:  # «order gj +CORE» - упавший оставит слепок, следы всех потоков лягут рядом с журналом
            cores_on()
        face = ["xvfb-run", "-a", "-s", "-screen 0 1600x720x24", *tight, GODOT] if what == "menu" else [*tight, GODOT, "--headless"]
        p = subprocess.Popen([*face, "--path", f"{ROOT}/game", "--audio-driver", "Dummy", "--resolution", "1600x720", "--", *args],
                             stdout=f, stderr=subprocess.STDOUT, env=env, start_new_session=True)
        limit = min(3300, max((int(k[1:]) for k in flags if k[0] == "="), default=LIMIT))
        dumb = limit if any(k[0] == "=" for k in flags) else DUMB  # кому дали свой предел, тот вправе и молчать дольше
        size, still, why = 0, t, ""
        while p.poll() is None and not why:
            time.sleep(0.5)
            now, was = time.monotonic(), size
            size = os.path.getsize(log)
            still = now if size != was else still
            if now - t > limit:
                why = "не уложился"
            elif now - still > dumb:
                why = "замер"
            elif now - still > 20 and (b := open(log, "rb").read()) and (b"'new' on a null value" in b or now - still > QUIET and b"SCRIPT ERROR" in b):
                why = "замер после ошибки"
        if why:
            why += f", снят службой на {int(time.monotonic() - t)} с, молчал {int(time.monotonic() - still)} с"
            with open(log, "ab") as g:
                g.write(f"\nСНЯТ СЛУЖБОЙ: {why}. Signal 11 ниже послан нами, это не вылет.\n{threads(p.pid)}".encode())
            os.kill(p.pid, signal.SIGSEGV)  # на прощание движок печатает, где стоял скрипт
            try:
                p.wait(15)
            except subprocess.TimeoutExpired:
                pass
            try:
                os.killpg(p.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
        p.wait()
    text = open(log, encoding="utf-8", errors="replace").read()
    if "CORE" in flags and p.returncode and not why:
        keep_core(LOGS)
        read_cores(LOGS, os.path.basename(log)[:-4])
    return (124 if why else p.returncode), int(time.monotonic() - t), text, why


def errors(text):
    """Ошибки в коде: текст, место, сколько раз."""
    out = {}
    lines = text.splitlines()
    for i, s in enumerate(lines):
        if "SCRIPT ERROR" in s:
            at = next((m[1] for q in lines[i + 1:i + 3] if (m := re.search(r"\(res://(\S+:\d+)\)", q))), "")
            k = f"{s.split('SCRIPT ERROR:')[-1].strip()[:150]} @{at}".replace("|", "/")
            out[k] = out.get(k, 0) + 1
    return [f"{n}x {k}" if n > 1 else k for k, n in out.items()]


def check(job):
    what, letters, _, flags = job
    flags = flags.split()
    smoke = "дым" in flags
    tag = " ".join([letters] * bool(letters) + [k for k in flags if k.startswith(("BUILTO_", "TRACE", "HEAP", "@"))])
    if what != "menu" and not os.path.exists(f"{ROOT}/game/tests/run_{what}.gd"):
        return row(what, tag, 0, 0, 0, "пропуск: нет такого прогона", [], []), True, ""
    total = 0
    first = ""
    for turn in (1, 2):
        log = f"{LOGS}/{what}_{tag.replace(' ', '_').replace(':', '-').replace('/', '-')[:80] or 'all'}_{turn}.log"
        rc, sec, text, why = play(what, letters, flags, log)
        total += sec
        fails = [q.strip()[4:].strip().replace("|", "/") for q in re.findall(r"^ +FAIL.*$", text, re.M)]
        good = len(re.findall(r"^ +ok ", text, re.M))
        errs = errors(text)
        if rc and not why:
            why = f"упал движок, код {rc}"
        elif not why and what != "menu" and f"итог {what}" not in text:
            why = "не дошёл до конца"
        elif not why and not good and not fails and not smoke:
            why = "ни одной проверки"
        bad = bool(fails or errs or why)
        note = f"{'провал' if bad else 'случайное' if turn == 2 else 'ок'}: {good}/{len(fails)}{' ' + why if why else ''}"
        if not bad:
            return row(what, tag, rc, total, turn, note, [first] if first else [], []), True, ""
        # Ошибка в коде случайной не бывает, а замерший прогон второй раз съест столько же.
        if errs or rc == 124 or turn == 2 or sec > AGAIN or "!" in flags:
            return row(what, tag, rc, total, turn, note, fails, errs), False, text
        first = "заход 1: " + "; ".join(fails or [why])
    raise AssertionError


def row(what, letters, rc, sec, turn, note, fails, errs):
    s = "|".join(["РЕЗ", what, letters or "-", str(rc), str(sec), str(turn), note, "; ".join(fails)[:330], "; ".join(errs)[:330]])
    return s.replace("\n", " ")[:700]


def run(spec):
    os.makedirs(LOGS, exist_ok=True)
    near()
    jobs = [(a, b, float(t), d) for a, b, t, d in (q.split(",") for q in spec.split(";") if q)]
    rows, bad = [], 0
    ram = os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES") / 2**30
    print(f"ядер {os.cpu_count()}, памяти {ram:.1f} ГБ, сразу {LANES}, прогонов {len(jobs)}", flush=True)
    with ThreadPoolExecutor(LANES) as pool:
        for r in [pool.submit(check, j) for j in sorted(jobs, key=lambda q: -q[2])]:
            s, fine, text = r.result()
            rows.append(s)
            print(s, flush=True)
            if not fine:
                bad += 1
                print("::group::хвост " + " ".join(s.split("|")[1:3]))
                print("\n".join(q[:220] for q in text.splitlines()[-60:]))
                print("::endgroup::", flush=True)
    with open(os.environ.get("GITHUB_STEP_SUMMARY", os.devnull), "a", encoding="utf-8") as f:
        f.write("| прогон | буквы | код | сек | заход | итог | провалы | ошибки |\n|---|---|---|---|---|---|---|---|\n")
        for s in rows:
            f.write("| " + " | ".join(s.split("|")[1:]) + " |\n")
    print(f"всего {len(rows)}, провалов {bad}")
    return 1 if bad else 0


def pair(spec):
    """Замер одного прогона на пустой машине: прежняя и эта по очереди. Проверки тут не судим, нужны журналы целиком."""
    os.makedirs(LOGS, exist_ok=True)
    what, *letters = spec.split()
    free = "~" in letters
    letters = [q for q in letters if q != "~"]
    old = os.environ.get("BEFORE", "")
    if what == "shoot":  # «пара: <дерево> shoot wsu_look2» - одна съёмка обеими играми подряд на одной машине
        global ROOT
        here, out = ROOT, 0
        turns = [("до", os.path.dirname(old)), ("после", here)] if old else [("после", here)]
        if "abba" in letters:  # до, после, после, до: чтобы прогретая машина не досталась одной стороне
            letters.remove("abba")
            turns = [(f"{n}_{i // 2 + 1}", g) for i, (n, g) in enumerate(turns + turns[::-1])]
        for n, g in turns:
            ROOT = g
            out += shoot(" ".join(letters))
            os.rename("/tmp/shots", f"{LOGS}/{n}")
        ROOT = here
        return min(1, out)
    sides = ([("до", old)] if old else []) + [("после", f"{ROOT}/game")]
    order = [(n, g, i, False) for i in ((1, 2, 3) if free else (1, 2) if old else (1,)) for n, g in sides] + [(n, g, 1, True) for n, g in sides if not free]
    bad = 0
    for name, game, i, deb in order:
        log = f"{LOGS}/{what}_{'_'.join(letters) or 'all'}_{name}_{'отладчик' if deb else i}.log"
        with tempfile.TemporaryDirectory() as home, open(log, "wb") as f:
            env = os.environ | ({"BUILTO_LIGHT": "1"} if free else {}) | {"XDG_DATA_HOME": f"{home}/data", "XDG_CONFIG_HOME": f"{home}/config", "XDG_CACHE_HOME": f"{home}/cache"}
            t = time.monotonic()
            try:
                rc = subprocess.run([GODOT, *(["-d"] if deb else []), "--headless", *([] if free else ["--fixed-fps", "60"]), "--path", game, "--audio-driver", "Dummy", "--", "--auto", what, SEED, *letters],
                                    stdin=subprocess.DEVNULL, stdout=f, stderr=subprocess.STDOUT, env=env, timeout=LIMIT).returncode
            except subprocess.TimeoutExpired:
                rc = 124
        text = open(log, encoding="utf-8", errors="replace").read()
        end = f"итог {what}" in text
        bad += not end
        print(f"ПАРА|{what}|{' '.join(letters) or '-'}|{name}|{'отладчик' if deb else i}|{rc}|{int(time.monotonic() - t)}|{'дошёл' if end else 'не дошёл до конца'}|{len(errors(text))}", flush=True)
    return 1 if bad else 0


def near():
    """Приложенные к заказу файлы - в /tmp: сценарий просит их по полному пути. *.xz.b64 распаковать."""
    import base64
    import glob
    import lzma
    import shutil
    for q in glob.glob(f"{HERE}/shoot/*"):
        if q.endswith(".xz.b64"):
            with open(q, "rb") as f, open("/tmp/" + os.path.basename(q)[:-7], "wb") as g:
                g.write(lzma.decompress(base64.b64decode(f.read())))
        elif os.path.isdir(q):
            shutil.copytree(q, "/tmp/" + os.path.basename(q), dirs_exist_ok=True)
        else:
            shutil.copy(q, "/tmp/")


def sheets(script, listing):
    """Лист моделей без мира: godot --script, строка списка - один кадр в /tmp/shots."""
    import glob
    import shlex
    os.makedirs("/tmp/shots", exist_ok=True)
    icd = sorted(glob.glob("/usr/share/vulkan/icd.d/lvp_icd*.json"))
    bad = 0
    with open(f"/tmp/shots/{script[:-3]}.log", "w", encoding="utf-8") as f:
        for q in open(f"/tmp/{listing}", encoding="utf-8").read().splitlines():
            if not q.strip():
                continue
            t = time.monotonic()
            r = subprocess.run(["timeout", "600", "xvfb-run", "-a", "-s", "-screen 0 1600x720x24", GODOT, "--path", f"{ROOT}/game", "--audio-driver", "Dummy", "--resolution", "320x240", "--script", f"/tmp/{script}", "--", *shlex.split(q)],
                               capture_output=True, text=True, errors="replace", stdin=subprocess.DEVNULL, env=os.environ | ({"VK_ICD_FILENAMES": icd[0]} if icd else {}))
            f.write(f"== {q}\n{r.stdout}{r.stderr}\n")
            bad += r.returncode != 0
            print(f"ЛИСТ|{q[:60]}|{r.returncode}|{int(time.monotonic() - t)} с", flush=True)
    n = len(glob.glob("/tmp/shots/*.jpg"))
    print(f"СНЯТО|{script}|кадров {n}|с кодом не ноль {bad}")
    return 0 if n else 1


def window(what, seed=SEED, *more):
    """Прогон с окном: «run drawcount 7 pmtv TAG=x =1200 ~»; ~ - к именам кадров впереди добавить имя прогона и зерно;
    rt-safe - ключ движка --render-thread safe; ~2 - второй такой же прогон, отличается только именем;
    x10 - десять раз подряд на этой машине; !150 - столько секунд молчания считать зависанием; head - без окна;
    debug - без окна и под отладчиком (без него движок не считает время по функциям), на каждую его остановку отвечаем «c»."""
    times = next((int(q[1:]) for q in more if re.fullmatch(r"x\d+", q)), 0)
    more = [q for q in more if not re.fullmatch(r"x\d+", q)]
    return max([once(what, seed, f"_{i + 1}" if times else "", *more) for i in range(max(1, times))])


def keep_core(to):
    """Упало - положить рядом с журналом ту самую связку: без неё адреса libbuilto в следе не прочесть."""
    import glob
    import shutil
    for q in glob.glob(f"{ROOT}/game/native/bin/*linux*.so"):
        shutil.copy(q, to)


CORES = "/tmp/cores"
# Кадр, в котором упало, лежит под обработчиком падения: ищем его за «signal handler called» и смотрим регистры и команды там.
GDB = """
set pagination off
set confirm off
thread apply all bt 25
python
f = gdb.newest_frame()
while f is not None and f.type() != gdb.SIGTRAMP_FRAME:
    f = f.older()
if f is not None and f.older() is not None:
    f = f.older()
    f.select()
    print("УПАЛО ЗДЕСЬ: 0x%x %s" % (f.pc(), f.name()))
else:
    print("сигнального кадра нет, показан верхний")
end
info registers
x/12i $pc-24
x/6i $pc
info sharedlibrary
quit
"""


def cores_on():
    """Упавшая игра оставляет слепок памяти: по нему снимут следы всех потоков."""
    os.makedirs(CORES, exist_ok=True)
    os.chmod(CORES, 0o777)
    # Отладчик ставим до игры и без лишнего: после неё он тянет новую libc, и слепок с ней расходится.
    subprocess.run("sudo apt-mark hold libc6 libc-bin mesa-vulkan-drivers libllvm20 > /dev/null; sudo apt-get install -y -q --no-install-recommends gdb > /tmp/gdb.log 2>&1 || tail -5 /tmp/gdb.log", shell=True, check=False)
    subprocess.run(["sudo", "sysctl", "-qw", f"kernel.core_pattern={CORES}/core.%e.%p"], check=False)
    subprocess.run(["sudo", "prlimit", "--pid", str(os.getpid()), "--core=unlimited:unlimited"], check=False)
    r = subprocess.run("dpkg-query -W -f='${Package} ${Version}; ' mesa-vulkan-drivers 'libllvm*' 2>/dev/null; nproc; grep -m1 'model name' /proc/cpuinfo", shell=True, capture_output=True, text=True)
    print("МАШИНА", " ".join(r.stdout.split()), flush=True)


def read_cores(to, tag):
    """Следы всех потоков из слепков - текстом рядом с журналом; сами слепки не храним."""
    import glob
    found = sorted(glob.glob(f"{CORES}/core.*"))
    if not found:
        print("СЛЕПКА НЕТ", flush=True)
        return
    # Имена функций рисовальщика: пакет с ними лежит отдельно от обычных и нужен только упавшему.
    subprocess.run("(sudo apt-get install -y -q ubuntu-dbgsym-keyring; echo 'deb [signed-by=/usr/share/keyrings/ubuntu-dbgsym-keyring.gpg] http://ddebs.ubuntu.com noble-updates main universe' | sudo tee /etc/apt/sources.list.d/ddebs.list; sudo apt-get update -q; "
                   "sudo apt-get install -y -q --no-install-recommends mesa-vulkan-drivers-dbgsym=$(dpkg-query -W -f='${Version}' mesa-vulkan-drivers)) > /tmp/gdb.log 2>&1; tail -3 /tmp/gdb.log; ls -la /lib/x86_64-linux-gnu/libc.so.6", shell=True, check=False)
    open("/tmp/core.gdb", "w", encoding="utf-8").write(GDB)
    for i, q in enumerate(found):
        out = f"{to}/{tag}_gdb{i or ''}.txt"
        with open(out, "wb") as f:
            f.write(f"{os.path.basename(q)}, {os.path.getsize(q) >> 20} МБ\n".encode())
            f.flush()
            try:
                subprocess.run(["gdb", "-q", "-batch", "-iex", "set debuginfod enabled on", "-x", "/tmp/core.gdb", GODOT, q], stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, timeout=900, check=False,
                               env=os.environ | {"DEBUGINFOD_URLS": "https://debuginfod.ubuntu.com"})
            except (subprocess.TimeoutExpired, OSError) as e:
                f.write(f"gdb: {e}\n".encode())
        os.remove(q)
        t = open(out, encoding="utf-8", errors="replace").read()
        print(f"СЛЕПОК {os.path.basename(out)}: знаков {len(t)}, потоков {len(re.findall(r'^Thread ', t, re.M))}\n" + t[max(0, t.find('УПАЛО ЗДЕСЬ')):][:1500], flush=True)


def heap_works():
    """Ловит ли строгая куча порчу на этой машине: запись за край блока обязана кончиться «free(): invalid pointer» и кодом -6."""
    bad = ("import ctypes; c = ctypes.CDLL(None); c.malloc.restype = ctypes.c_void_p; c.malloc.argtypes = [ctypes.c_size_t]; c.free.argtypes = [ctypes.c_void_p]; "
           "p = c.malloc(24); ctypes.memset(p + 24, 0x41, 1); c.free(p); print('не поймано')")
    for name, pre in (("обычная", []), ("строгая", HEAP)):
        r = subprocess.run([*pre, sys.executable, "-I", "-c", bad], capture_output=True, text=True, errors="replace")
        print(f"КУЧА {name}: код {r.returncode}, {(r.stdout + r.stderr).strip()[:160]}", flush=True)


def once(what, seed, nth, *more):
    import glob
    if "heap" in more:
        heap_works()
        cores_on()
    dumb = next((int(q[1:]) for q in more if q[0] == "!"), DUMB)
    debug = "debug" in more
    head = "head" in more or debug
    tight = HEAP if "heap" in more else []
    more = [q for q in more if q[0] != "!"]
    extra = dict(q.split("=", 1) for q in more if "=" in q[1:])
    limit = next((int(q[1:]) for q in more if q[0] == "="), 55 * 60)
    keys = [w for q in more if q.startswith("rt-") for w in ("--render-thread", q[3:])]
    letters = [q for q in more if "=" not in q and q[0] != "~" and q not in ("head", "heap", "debug") and not q.startswith("rt-")]
    args = ["--menu"] if what == "menu" else ["--auto", what, seed, *letters]
    shots, name = "/tmp/shots", f"{what}_{seed}" + "".join("_" + q.replace(":", "-") for q in more if "=" not in q and q != "~") + nth
    os.makedirs(shots, exist_ok=True)
    log = f"{shots}/{name}.log"
    icd = sorted(glob.glob("/usr/share/vulkan/icd.d/lvp_icd*.json"))
    t = time.monotonic()
    face = [*tight, GODOT, "--headless", "--fixed-fps", "60"] if head else ["xvfb-run", "-a", "-s", "-screen 0 1600x720x24", *tight, GODOT]
    if debug:
        face = [*tight, GODOT, "--headless", "-d"]
    yes = subprocess.Popen(["yes", "c"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) if debug else None
    with open(log, "wb") as f:
        p = subprocess.Popen([*face, *keys, "--path", f"{ROOT}/game", "--audio-driver", "Dummy", "--resolution", "1600x720", "--", *args],
                             stdout=f, stderr=subprocess.STDOUT, stdin=yes.stdout if yes else subprocess.DEVNULL, env=os.environ | extra | ({"VK_ICD_FILENAMES": icd[0]} if icd else {}), start_new_session=True)
        size, still, why = 0, t, ""
        while p.poll() is None and not why:
            time.sleep(0.5)
            now, was, size = time.monotonic(), size, os.path.getsize(log)
            still = now if size != was else still
            why = "не уложился" if now - t > limit else "замер" if now - still > dumb else ""
        if why:  # кто из потоков считает, а кто ждёт: по этому видно взаимную блокировку
            pid = subprocess.run(["pgrep", "-g", str(os.getpgid(p.pid)), "-x", os.path.basename(GODOT)], capture_output=True, text=True).stdout.split()
            with open(log, "ab") as g:
                g.write(f"\nСНЯТ СЛУЖБОЙ: {why} на {int(time.monotonic() - t)} с, молчал {int(time.monotonic() - still)} с. Это не вылет.\n{threads(int(pid[-1])) if pid else ''}Signal 11 ниже послан нами, это не вылет.\n".encode())
            if pid:
                os.kill(int(pid[-1]), signal.SIGSEGV)  # на прощание движок печатает, где стоял скрипт
                time.sleep(15)
        code = p.poll() if not why else None
        try:
            os.killpg(p.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        if yes:
            yes.kill()
    pics = glob.glob(f"{shots}/*.jpg")
    for q in pics if "~" in more else []:
        os.rename(q, f"{shots}/{name}_{os.path.basename(q)}")
    text = open(log, encoding="utf-8", errors="replace").read()
    end = ("мир открыт снова" if what == "menu" else f"итог {what}") in text and not why
    if code not in (0, None):
        with open(log, "ab") as g:
            g.write(f"\nКОД ВЫХОДА {code}\n".encode())
        keep_core(shots)
        if tight:
            read_cores(shots, name)
    fails = re.findall(r"^ +FAIL.*$", text, re.M)
    errs = errors(text)
    print(f"СНЯТО|{name}|кадров {len(pics)}|{'дошёл' if end else 'не дошёл до конца'}{', ' + why if why else ''}, код {code}|провалов {len(fails)}|всего {int(time.monotonic() - t)} с|{'; '.join(errs)[:400]}", flush=True)
    print("\n".join(q[:220] for q in fails + text.splitlines()[-40:]))
    return 0 if end and not fails and not errs else 1


def heaps(times):
    """Опыт tools/ci/shoot/engine/heaps.c. Строгая куча подставлена всему процессу, а связку движок открывает с RTLD_DEEPBIND, и она берёт
    память у libc: две кучи двигают один brk. Падает ли это само, без игры, и что меняется, если убрать одно из условий."""
    import collections
    import shutil
    at, shots = "/tmp/heaps", "/tmp/shots"
    os.makedirs(shots, exist_ok=True)
    shutil.copytree(f"{HERE}/shoot/engine", at, dirs_exist_ok=True)
    subprocess.run("gcc -O1 -g '-DNAME(x)=lib_##x' -shared -fPIC heaplib.c -o heaplib.so && gcc -O1 -g '-DNAME(x)=main_##x' heaplib.c heaps.c -o heaps -ldl -lpthread && ldd --version | head -1", shell=True, cwd=at, check=True)
    heap_works()
    for name, pre, bind, men in (("две кучи, потоков 3", RAW, "deep", 3), ("две кучи, поток один", RAW, "deep", 0), ("две кучи, без подрезания", HEAP, "deep", 3),
                                 ("одна строгая", RAW, "flat", 3), ("одна обычная", [], "deep", 3)):
        ends, says = collections.Counter(), []
        for i in range(times):
            try:
                r = subprocess.run([*pre, "./heaps", bind, str(men), "400"], cwd=at, capture_output=True, text=True, errors="replace", timeout=300)
                end, out = r.returncode, " / ".join((r.stdout + r.stderr).split("\n")).strip()
            except subprocess.TimeoutExpired:
                end, out = "не уложился", ""
            ends[end] += 1
            says.append(out)
        with open(f"{shots}/heaps.log", "a", encoding="utf-8") as f:
            f.write(f"== {name}\n" + "\n".join(says) + "\n")
        print(f"СНЯТО|heaps|{name}|заходов {times}|чисто {ends[0]}|коды {dict(ends)}|{says[0][:330]}", flush=True)
    return 0


def vmrace(times):
    """Опыт tools/ci/shoot/engine: 30000 функций, каждую два потока зовут первый раз разом. Счёт падений и следы первых трёх."""
    import shutil
    at, shots = "/tmp/vmrace", "/tmp/shots"
    os.makedirs(shots, exist_ok=True)
    shutil.copytree(f"{HERE}/shoot/engine", at, dirs_exist_ok=True)
    heap_works()
    cores_on()
    print("ДВИЖОК", subprocess.run([GODOT, "--version"], capture_output=True, text=True).stdout.strip(), flush=True)
    subprocess.run([sys.executable, "-I", f"{at}/gen.py", "30000"], cwd=at, check=True)
    down = trash = 0
    for i in range(times):
        log = f"{shots}/vmrace_{i + 1:02}.log"
        with open(log, "wb") as f:
            try:
                code = subprocess.run([*HEAP, GODOT, "--headless", "--path", at, "--script", "res://run.gd"], stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, timeout=600).returncode
            except subprocess.TimeoutExpired:
                code = None
        text = open(log, encoding="utf-8", errors="replace").read()
        bad = re.search(r"bad=(\d+) of (\d+)", text)
        fell = code != 0 or not bad
        down += fell
        trash += bool(bad and int(bad[1]))
        why = next((q for q in text.splitlines() if re.search(r"malloc|free\(\)|corrupt|crashed with|Aborted|Segm|double", q)), "")
        print(f"ОПЫТ {i + 1}: код {code}, {bad[0] if bad else 'не дошёл'} {why[:140]}", flush=True)
        if fell and down <= 3:
            read_cores(shots, f"vmrace_{i + 1:02}")
        for q in os.listdir(CORES):
            os.remove(f"{CORES}/{q}")
    print(f"СНЯТО|vmrace|заходов {times}|упало {down}|с мусором в ответах {trash}", flush=True)
    return 0


def shoot(name):
    """Живая игра с окном: дождаться её, дать приказ снять, забрать кадры."""
    import glob
    import shutil
    name, *extra = name.split()  # «имя TAG=x» - переменные для сценария
    near()
    if name == "script":  # «script x.gd список.txt» - без мира: по запуску на строку списка, это слова после «--»
        return sheets(*extra)
    if name == "vmrace":  # «vmrace 20 ~linux» - опыт без игры: два потока впервые выполняют одно и то же действие; столько заходов подряд
        return vmrace(int(extra[0]))
    if name == "heaps":  # «heaps 10» - опыт без игры: уживаются ли две кучи на одном brk
        return heaps(int(extra[0]))
    if name == "run":  # «run play 11 буквы» - обычный прогон, но с окном
        return window(*extra)
    live, shots = "/tmp/live_ci", "/tmp/shots"
    log = f"{shots}/{'_'.join([name, *extra]).replace('=', '')}.log"
    keys = [w for q in extra if q.startswith("rt-") for w in ("--render-thread", q[3:])]  # «x_bury rt-separate» - с ключом движка
    tight = HEAP if "heap" in extra else []  # «x_leap rt-separate heap ~3» - строгая куча; ~3 отличает заход только именем журнала
    cores = bool(tight) or "core" in extra  # core - куча обычная, но упавший оставит слепок
    tag = "_".join([name, *extra]).replace("=", "")
    if tight:
        heap_works()
    if cores:
        cores_on()
    extra = [q for q in extra if not q.startswith("rt-") and q not in ("heap", "core") and q[0] != "~"]
    os.makedirs(live, exist_ok=True)
    os.makedirs(shots, exist_ok=True)
    icd = sorted(glob.glob("/usr/share/vulkan/icd.d/lvp_icd*.json"))
    env = os.environ | {"LIVE_DIR": live} | dict(k.split("=", 1) for k in extra) | ({"VK_ICD_FILENAMES": icd[0]} if icd else {})
    t = time.monotonic()
    done = f"{live}/done"

    def wait(limit):
        end = time.monotonic() + limit
        while time.monotonic() < end and p.poll() is None:
            if os.path.exists(done):
                time.sleep(0.3)
                os.remove(done)
                return True
            time.sleep(0.5)
        return False

    with open(log, "wb") as f:
        p = subprocess.Popen(["xvfb-run", "-a", "-s", "-screen 0 1600x720x24", *tight, GODOT, *keys, "--path", f"{ROOT}/game", "--audio-driver", "Dummy", "--resolution", "1600x720", "--", "--auto", "live", SEED],
                             stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, env=env, start_new_session=True)
        ready = wait(600)
        t1 = time.monotonic() - t
        fine = False
        if ready:
            for text in (f"run /tmp/{name}.gd", "quit"):
                open(f"{live}/cmd.new", "w").write(text)
                os.rename(f"{live}/cmd.new", f"{live}/cmd")
                fine = wait(LIMIT + 300) if text != "quit" else fine
            try:
                p.wait(120 if cores else 30)
            except subprocess.TimeoutExpired:
                pass
        code = p.poll()
        if code not in (0, None):
            keep_core(shots)
            if cores:
                read_cores(shots, tag)
        try:
            os.killpg(p.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
    text = open(log, encoding="utf-8", errors="replace").read()
    if "SHEET=1" in extra:  # склейки вместо отдельных кадров: забрать их вдесятеро легче
        pics = sorted(glob.glob(f"{shots}/*.jpg"))
        tag = "_".join([name, *extra]).replace("=", "").replace("_SHEET1", "")
        for i in range(0, len(pics), 24):
            subprocess.run(["montage", "-label", "%t", *pics[i:i + 24], "-tile", "3x8", "-geometry", "640x288+2+2", "-pointsize", "14", "-quality", "80", f"{shots}/sheet_{tag}_{i // 24}.jpg"], check=False)
        if glob.glob(f"{shots}/sheet_*.jpg"):
            for q in pics:
                os.remove(q)
    n = len(glob.glob(f"{shots}/*.jpg"))
    errs = errors(text)
    print(f"СНЯТО|{' '.join([name, *extra])}|кадров {n}|{'сценарий дошёл' if fine else 'сценарий не дошёл' if ready else 'игра не поднялась'}|код {code}|rid_owner.h {text.count('rid_owner.h')}|загрузка {int(t1)} с|всего {int(time.monotonic() - t)} с|{'; '.join(errs)[:400]}", flush=True)
    print("\n".join(q[:220] for q in text.splitlines()[-40:]))
    return 0 if fine and n else 1


if __name__ == "__main__":
    sys.exit(plan() if sys.argv[1] == "plan" else {"run": run, "pair": pair, "shoot": shoot}[sys.argv[1]](sys.argv[2]))
