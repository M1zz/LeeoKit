#!/usr/bin/env python3
"""LeeoKit 공개 심볼 → 그걸 쓰는 앱. 레거시를 지울지 정하는 근거.

  python3 scripts/usage-map.py                 # 기능별 요약
  python3 scripts/usage-map.py Feedback        # 그 기능의 심볼 하나하나
  python3 scripts/usage-map.py --unused        # 아무 앱도 안 쓰는 공개 심볼
  python3 scripts/usage-map.py --unused --since v3.30.1
      # 그 태그에도 있던 것만 '지움 · 내림', 뒤에 생긴 것은 '새것'(아직 앱에 못 붙였을 수 있다)

앱: ~/Documents/workspace 의 Auto · 개발중 · code · siri-ai 에서 LeeoKit 을 링크하는 Xcode 프로젝트.
쓴다 = 그 앱의 Swift 파일 어디든 그 이름이 낱말로 나온다(시험 코드 포함).
⚠️ 멤버(func · var · case)는 이름만 보므로 흔한 이름(isAvailable 등)은 실제보다 많이 잡힌다.
   '안 쓴다' 는 믿어도 되고, '쓴다' 는 지우기 전에 한 번 더 본다.
"""
import glob, os, re, sys

KIT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WS = os.path.expanduser("~/Documents/workspace")
ROOTS = ("Auto", "개발중", "code", "siri-ai")  # LeeoKit 을 쓰는 앱이 있는 곳
SKIP = re.compile(r"/(build|\.build|DerivedData|SourcePackages|Pods)/")
DECL = re.compile(r"^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:public|open)\s+(?:(?:static|final|class|override|mutating|nonisolated|convenience|required|indirect|lazy|weak)\s+)*"
                  r"(struct|class|enum|protocol|actor|typealias|func|var|let|case|init|subscript|extension)\s*([A-Za-z_]\w*)?")
WORD = re.compile(r"[A-Za-z_]\w*")


def kit_symbols():
    out = []  # (기능, 종류, 이름, 파일:줄)
    for f in sorted(glob.glob(os.path.join(KIT, "Sources/LeeoKit/**/*.swift"), recursive=True)):
        rel = os.path.relpath(f, os.path.join(KIT, "Sources/LeeoKit"))
        feature = rel.split("/")[0] if "/" in rel else "(최상위)"
        for n, line in enumerate(open(f, encoding="utf-8"), 1):
            m = DECL.match(line)
            if m and m.group(2) and m.group(1) not in ("extension", "init", "subscript"):
                out.append((feature, m.group(1), m.group(2), "%s:%d" % (rel, n)))
    return out


def apps():
    """LeeoKit 을 링크하는 Xcode 프로젝트가 든 폴더 → 그 폴더 Swift 에 나오는 낱말."""
    roots = set()
    for top in ROOTS:
        for p in glob.glob(os.path.join(WS, top, "**/*.xcodeproj/project.pbxproj"), recursive=True):
            if not SKIP.search(p) and "LeeoKit" in open(p, encoding="utf-8", errors="ignore").read():
                roots.add(os.path.dirname(os.path.dirname(p)))  # …/<앱>/<이름>.xcodeproj/project.pbxproj
    out = {}
    for d in sorted(roots):
        words = set()
        for f in glob.glob(os.path.join(d, "**/*.swift"), recursive=True):
            if SKIP.search(f):
                continue
            # import LeeoKit 이 없는 파일도 본다. 앱 모듈을 거쳐 LeeoKit 멤버를 쓰는 시험 파일이 있다.
            words |= set(WORD.findall(open(f, encoding="utf-8", errors="ignore").read()))
        out[os.path.relpath(d, WS)] = words
    return out


def main():
    syms, users = kit_symbols(), apps()
    used = {s: [a for a, w in users.items() if s[2] in w] for s in syms}
    arg = next((a for a in sys.argv[1:] if not a.startswith("--")), None)
    if "--unused" in sys.argv:
        # 안 쓰는 공개 심볼을 LeeoKit 안에서의 쓰임으로 가른다:
        #   지움   = LeeoKit 안에서도 선언 말고는 안 나온다
        #   내림   = LeeoKit 안에서만 쓴다 → public 을 떼면 된다
        def count(globpat):
            c = {}
            for f in glob.glob(os.path.join(KIT, globpat), recursive=True):
                for w in WORD.findall(open(f, encoding="utf-8").read()):
                    c[w] = c.get(w, 0) + 1
            return c
        src, tests = count("Sources/LeeoKit/**/*.swift"), count("Tests/**/*.swift")
        since = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--since=")), None)
        if "--since" in sys.argv:
            since = sys.argv[sys.argv.index("--since") + 1]
        old = None
        if since:
            import subprocess
            names = subprocess.run(["git", "-C", KIT, "ls-tree", "-r", "--name-only", since, "Sources/LeeoKit"],
                                   capture_output=True, text=True, check=True).stdout.split()
            old = set()
            for f in names:
                if f.endswith(".swift"):
                    old |= set(WORD.findall(subprocess.run(["git", "-C", KIT, "show", "%s:%s" % (since, f)],
                                                           capture_output=True, text=True).stdout))
        decls = {}
        for s in syms:
            decls[s[2]] = decls.get(s[2], 0) + 1
        for s in syms:
            if not used[s]:
                inner = src.get(s[2], 0) - decls[s[2]]
                verdict = "새것" if old is not None and s[2] not in old else ("지움" if inner <= 0 else "내림")
                print("%-4s %-12s %-9s %-40s %-48s 안%d 시험%d" % (verdict, s[0], s[1], s[2], s[3],
                                                             max(inner, 0), tests.get(s[2], 0)))
        return
    if arg:
        for s in [s for s in syms if s[0] == arg]:
            u = used[s]
            print("%3d  %-9s %-40s %s%s" % (len(u), s[1], s[2], s[3], "" if len(u) > 6 else "  " + ", ".join(u)))
        return
    print("앱 %d개 · 공개 심볼 %d개\n" % (len(users), len(syms)))
    print("%-14s %6s %6s %6s  %s" % ("기능", "공개", "안씀", "앱수", "쓰는 앱(타입 기준)"))
    feats = sorted({s[0] for s in syms})
    for ft in feats:
        ss = [s for s in syms if s[0] == ft]
        types = [s for s in ss if s[1] in ("struct", "class", "enum", "protocol", "actor", "typealias")]
        apps_using = sorted({a for s in types for a in used[s]})
        print("%-14s %6d %6d %6d  %s" % (ft, len(ss), sum(1 for s in ss if not used[s]), len(apps_using),
                                        ", ".join(apps_using) if len(apps_using) <= 6 else ""))


if __name__ == "__main__":
    main()
