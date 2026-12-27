import sys
n=int(sys.argv[1])
o=["extends RefCounted"]
for i in range(n):
    k=i%3
    op=["a + b","a * b","a + b"][k]
    # грязная ячейка: перед действием в ней лежит строка/положение из кучи
    o.append(f"static func f{i}(a, b):\n\treturn {op}")
o.append("static func all() -> Array:\n\treturn ["+",".join(f"f{i}" for i in range(n))+"]")
open("many.gd","w").write("\n".join(o)+"\n")
