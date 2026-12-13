import re
import subprocess
import sys

base = r"D:\dshworkspace\moba\dsh-ios-browser"
boot = open(base + r"\DSHLanBrowser\BootScript.swift", encoding="utf-8").read()

# 1) raw string 结束符数量
print("raw string delimiters:", boot.count('"""#'))
# 提取两个 raw string 内容（#""" ... """#）
parts = re.findall(r'#"""\n(.*?)\n"""#', boot, re.S)
print("extracted raw strings:", len(parts))
for i, js in enumerate(parts):
    path = base + rf"\tools\_boot_{i}.js"
    open(path, "w", encoding="utf-8", newline="\n").write(js)
    print("wrote", path, "chars", len(js))

# 2) 用 node 检查 JS 语法
node = r"H:\dsh-harmony-ide-user\tools\node\node.exe"
for i in range(len(parts)):
    js_path = base + rf"\tools\_boot_{i}.js"
    check = (
        "const fs=require('fs');"
        f"const s=fs.readFileSync({js_path!r},'utf8');"
        "try{new Function(s);console.log('JS OK')}catch(e){console.log('JS ERROR',e.message)}"
    )
    r = subprocess.run([node, "-e", check], capture_output=True, text=True,
                       encoding="utf-8", errors="replace")
    print("boot", i, "=>", (r.stdout or r.stderr).strip()[:300])

# 3) Swift 源文件粗检：括号/注释/字符串剥离
def strip_swift(src: str) -> str:
    out = []
    i = 0
    n = len(src)
    mode = None  # None, 'line', 'block', 'string', 'raw'
    while i < n:
        c = src[i]
        nxt = src[i + 1] if i + 1 < n else ""
        if mode is None:
            if c == "/" and nxt == "/":
                mode = "line"
                i += 2
                continue
            if c == "/" and nxt == "*":
                mode = "block"
                i += 2
                continue
            if c == '"':
                if src.startswith('"""#', i):
                    mode = "raw"
                    i += 4
                    continue
                mode = "string"
                i += 1
                continue
            out.append(c)
            i += 1
            continue
        if mode == "line":
            if c == "\n":
                mode = None
                out.append("\n")
            i += 1
            continue
        if mode == "block":
            if c == "*" and nxt == "/":
                mode = None
                i += 2
            else:
                i += 1
            continue
        if mode == "string":
            if c == "\\":
                i += 2
                continue
            if c == '"':
                mode = None
            i += 1
            continue
        if mode == "raw":
            if src.startswith('"""#', i):
                mode = None
                i += 4
            else:
                i += 1
            continue
    return "".join(out)


import glob
for path in glob.glob(base + r"\DSHLanBrowser\*.swift"):
    src = open(path, encoding="utf-8").read()
    code = strip_swift(src)
    print(path.split("\\")[-1],
          "braces", code.count("{"), code.count("}"),
          "parens", code.count("("), code.count(")"))
