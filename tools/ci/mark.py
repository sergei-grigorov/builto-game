# sc_mark.py <корень дерева> - разметить часами все функции game/src и подключить их к game/tests/run_rush.gd. Только для замера, не вливать.
import sys,os
R=os.path.abspath(sys.argv[1])
# scpu_sum.py <папка src> - разметить все функции: сколько мкс уходит на каждую строку верхнего уровня; печатает tests/run_rush через Zz.tell
import re,glob
os.chdir(R+"/game/src"); KEY=re.compile(r"^(else|elif|\)|\]|\}|and |or |@|if .* else$)"); n=0
files=[p for d in ("life","world","build","player") for p in glob.glob(d+"/*.gd")]+["game.gd","core/g.gd","core/saver.gd","core/snd.gd","ui/hud.gd","ui/pad.gd","ui/tips.gd","core/options.gd"]
for p in files:
    if not os.path.exists(p): continue
    L=open(p).read().split("\n"); out=[]; i=0
    while i<len(L):
        m=re.match(r"^(\t*)(static )?func (\w+)\(.*\).*:$",L[i])
        if not m or m[1] not in ("","\t"): out.append(L[i]); i+=1; continue
        ind=m[1]; j=i+1
        while j<len(L) and (L[j]=="" or L[j].startswith(ind+"\t")): j+=1
        while L[j-1]=="": j-=1
        body=L[i+1:j]; name=m[3]; t=ind+"\t"
        void="-> void" in L[i]
        big=name in ("_process","_physics_process","tick","_work","_finish","_draw","_tick","step","_unfold","_begin","_veil")
        if len(body)<2 or any("await " in b for b in body) or '"""' in "".join(body) or not (big or len(body)>5): out+=L[i:j]; i=j; continue
        tag=p.split("/")[-1][:-3]+":"+name
        out.append(L[i]); out.append(t+"var zt := Zz.now()")
        c=0; depth=0
        for b in body:
            top=b.startswith(t) and len(b)>len(t) and b[len(t)] not in "\t#" and depth==0 and not KEY.match(b[len(t):])
            if top and c: out.append(t+'zt = Zz.z(zt, &"%s до %s")'%(tag,re.sub(r'[\\"%]','',b.strip())[:60]))
            c+=top; out.append(b)
            q=re.sub(r'"(\\.|[^"\\])*"','',b).split("#")[0]
            depth+=q.count("(")+q.count("[")+q.count("{")-q.count(")")-q.count("]")-q.count("}")
        last=[b for b in body if b.startswith(t) and len(b)>len(t) and b[len(t)] not in "\t#"][-1]
        if not re.match(r"^\t*(return|match)\b",last) and void: out.append(t+'Zz.z(zt, &"%s конец")'%tag)
        n+=1; i=j
    open(p,"w").write("\n".join(out))
open("core/zz.gd","w").write('''class_name Zz

static var cur: Dictionary = {}
static var all: Dictionary = {}
static var frames := 0
static var main := OS.get_main_thread_id()


static func now() -> int:
	return BuiltoStructure.cpu_time()


static func z(t: int, n: StringName) -> int:
	if OS.get_thread_caller_id() != main:
		return t
	var u := BuiltoStructure.cpu_time()
	if u - t > 15:
		var box := ph if Engine.is_in_physics_frame() else cur
		box[n] = int(box.get(n, 0)) + u - t
		return BuiltoStructure.cpu_time()
	return u


static var ph: Dictionary = {}
static var phall: Dictionary = {}
static var steps := 0
static var from := 0
static var at := 0


static func beat() -> void:
	if at == 0:
		at = BuiltoStructure.cpu_time()
	steps += 1


static func top(d: Dictionary, k: float, what: String, most: int, least: float) -> void:
	var q := d.keys()
	q.sort_custom(func(a: StringName, b: StringName) -> bool: return d[a] > d[b])
	for n: StringName in q.slice(0, most):
		if d[n] / 1000.0 / k >= least:
			print("%s %.3f %s" % [what, d[n] / 1000.0 / k, n])


static var many := 0


## Кадр кончился. Долгий по своей работе или по шагу физики печатаем по строкам.
static func close() -> void:
	var now_ := BuiltoStructure.cpu_time()
	var p := (now_ - at) / 1000.0 if steps > 0 else 0.0
	var own := (now_ - from) / 1000.0 - p
	if from > 0 and G.player != null and G.player.active:
		if own > 9.0:
			print("РАБОТА %.1f мс" % own)
			top(cur, 1.0, "  К", 14, 0.5)
		if steps > 0 and p / steps > 6.0:
			print("ШАГ %.1f мс, шагов %d" % [p / steps, steps])
			top(ph, float(steps), "  Ф", 14, 0.4)
	for n: StringName in cur:
		all[n] = int(all.get(n, 0)) + int(cur[n])
	for n: StringName in ph:
		phall[n] = int(phall.get(n, 0)) + int(ph[n])
	frames += 1
	many += steps
	cur = {}
	ph = {}
	steps = 0
	at = 0
	from = BuiltoStructure.cpu_time()


static func tell(what: String) -> void:
	print("ИТОГ ", what, ", кадров ", frames, ", шагов ", many)
	top(all, maxf(1.0, frames), "СР К", 60, 0.03)
	top(phall, maxf(1.0, many), "СР Ф", 60, 0.03)
	all = {}
	phall = {}
	frames = 0
	many = 0
''')
print("функций",n)

f=R+"/game/tests/run_cpu.gd"; s=open(f).read()
def sub(a,b):
    global s
    assert s.count(a)==1,(a,s.count(a)); s=s.replace(a,b)
sub('	await t.begin(seed_v)\n','	t.add_child(preload("res://tests/zz_watch.gd").new())\n	await t.begin(seed_v)\n')
sub('	print("%-46s','	Zz.tell(n)\n	print("%-46s')
open(f,"w").write(s)
open(R+"/game/tests/zz_watch.gd","w").write("""extends Node
func _ready() -> void:
	get_tree().physics_frame.connect(Zz.beat)
	get_tree().process_frame.connect(Zz.close)
""")
