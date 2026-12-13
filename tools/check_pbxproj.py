import re
import sys

path = r"D:\dshworkspace\moba\dsh-ios-browser\DSHLanBrowser.xcodeproj\project.pbxproj"
text = open(path, "r", encoding="utf-8").read()

# 1) 括号平衡（pbxproj 里的字符串不含花括号；忽略 // 注释行）
depth = 0
for i, ch in enumerate(text):
    if ch == "{":
        depth += 1
    elif ch == "}":
        depth -= 1
        if depth < 0:
            print("brace underflow at", i)
            sys.exit(1)
print("brace balance:", depth)

# 2) 所有 24 位 hex 引用是否都有定义
defined = set(re.findall(r"^\t\t([0-9A-F]{24})", text, re.M))
refs = set(re.findall(r"\b([0-9A-F]{24})\b", text))
missing = refs - defined - {""}
print("defined:", len(defined), "refs:", len(refs), "missing:", len(missing))
for m in sorted(missing):
    print("  missing", m)

# 3) 关键字段
for key in ["PBXProject", "PBXNativeTarget", "PBXSourcesBuildPhase", "PBXResourcesBuildPhase",
            "XCBuildConfiguration", "XCConfigurationList", "rootObject"]:
    print(key, "=>", key in text)

# 4) 残留模板占位符
for bad in ["__ID__", "{{", "}}", "{id}"]:
    if bad in text:
        print("WARNING: template residue", bad)
print("bytes:", len(text.encode("utf-8")))
