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
	return Time.get_ticks_usec()


static func z(t: int, n: StringName) -> int:
	var u := Time.get_ticks_usec()
	if u - t > 60 and OS.get_thread_caller_id() == main:
		cur[n] = int(cur.get(n, 0)) + u - t
		return Time.get_ticks_usec()
	return u


## Кадр кончился: долгий печатаем по строкам, остальное копим.
static func turn(ms: float, long: float) -> void:
	frames += 1
	for n: StringName in cur:
		all[n] = int(all.get(n, 0)) + int(cur[n])
	if ms > long:
		var k := cur.keys()
		k.sort_custom(func(a: StringName, b: StringName) -> bool: return cur[a] > cur[b])
		for n: StringName in k.slice(0, 24):
			if int(cur[n]) > 900:
				print("ZZ %.1f %s" % [cur[n] / 1000.0, n])
	cur = {}


static func tell(what: String) -> void:
	var k := all.keys()
	k.sort_custom(func(a: StringName, b: StringName) -> bool: return all[a] > all[b])
	print("ИТОГ ", what, ", кадров ", frames)
	for n: StringName in k.slice(0, 70):
		print("СР %.3f мс на кадр: %s" % [all[n] / 1000.0 / maxi(1, frames), n])
	all = {}
	frames = 0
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
var _from := Time.get_ticks_msec()
var _last := Time.get_ticks_usec()
func _ready() -> void:
	process_priority = 100000
	process_mode = Node.PROCESS_MODE_ALWAYS
func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last) / 1000.0
	_last = now
	Zz.turn(ms, 30.0)
	if ms > 30.0:
		print("ДОЛГО %.0f мс, через %.1f с после запуска, играет %s" % [ms, (Time.get_ticks_msec() - _from) / 1000.0, G.player != null and G.player.active])
""")
