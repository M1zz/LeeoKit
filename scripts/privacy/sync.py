#!/usr/bin/env python3
"""앱의 개인정보 처리방침 쪽에 공용 절('개발자에게 보내는 정보')을 넣거나 새로 고친다.

    python3 scripts/privacy/sync.py <앱 레포> [--mode kit|own|feedback]   넣기 · 새로 고치기
    python3 scripts/privacy/sync.py --check <앱 레포> [<앱 레포> …]        틀과 다른 쪽이 있으면 끝 코드 1

    kit       LeeoKit 의 '내 데이터는 어디에' 스위치로 끈다 (기본)
    own       앱이 가진 통계 스위치 하나로 모두 끈다
    feedback  자동으로 보내는 것이 없거나 따로 동의를 받는 앱. 의견 부분만 넣는다

문구는 strings.py 한 곳에 있다. 한 번 넣은 쪽에는 표시(leeokit:privacy)가 남아 다시 돌리면 그 자리만 바뀌고,
모드도 표시에서 읽는다. 첫 자리는 첫 소제목(h2, 없으면 h3) 앞이다. 표시를 손으로 옮겨도 된다.
"""
import datetime, glob, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from strings import GIFT, KEEP, KEYS, T, WEB

START, END = '<!--leeokit:privacy mode=%s updated=%s-->', '<!--/leeokit:privacy-->'
P = '<p style="margin:.7em 0">%s</p>'     # 앱마다 다른 스타일 위에서도 간격이 같게
BLOCK = re.compile(r'<!--leeokit:privacy mode=(\w+) updated=([\d-]+)-->(.*?)<!--/leeokit:privacy-->', re.S)
SKIP = re.compile(r'/(build|DerivedData|node_modules|\.build|\.git|\.claude|SourcePackages|_site)/')
CATALOG = json.load(open(os.path.join(HERE, '../../Sources/LeeoKit/Resources/Localizable.xcstrings'), encoding='utf-8'))['strings']
ALIAS = {'zh-cn': 'zh-Hans', 'zh-tw': 'zh-Hant', 'zh-hk': 'zh-Hant', 'pt': 'pt-BR', 'no': 'nb'}


def language(code):
    """쪽의 lang 값 → 문구가 있는 언어. 없으면 None (조용히 영어로 채우지 않는다)."""
    low = code.lower()
    if low in ALIAS: return ALIAS[low]
    for known in T:
        if known.lower() == low: return known
    for known in T:
        if known == low.split('-')[0]: return known
    return 'pt-BR' if low.startswith('pt') else None


def ui(key, lang):
    return CATALOG[key]['localizations'][lang]['stringUnit']['value']


def strings(lang):
    s = dict(zip(KEYS, T[lang]), gift=GIFT[lang], keep=KEEP[lang], web=WEB[lang])
    s['off_kit'] = s['off_kit'].replace('{entry}', ui('내 데이터는 어디에', lang)).replace('{switch}', ui('앱을 더 좋게 만들 데이터 보내기', lang))
    return s


def body(lang, mode, markdown):
    s = strings(lang)
    items = ['feedback', 'gift'] if mode == 'feedback' else ['open', 'use', 'crash', 'feedback', 'gift']
    after = ['number', 'never', 'delete', 'web'] if mode == 'feedback' else ['off_' + mode, 'number', 'never', 'keep', 'delete', 'web']
    if mode == 'feedback':                                  # 무작위 번호를 만들지 않으므로 그 문장은 뺀다
        s['number'] = re.sub(r'^.*?(?:\. |。| (?=หมายเลขนิรนาม))', '', s['number'], count=1)
    lead = s['lead_feedback' if mode == 'feedback' else 'lead']
    if markdown:
        md = lambda x: x.replace('<strong>', '**').replace('</strong>', '**')
        return '\n\n'.join(['## ' + s['title'], lead, '\n'.join('- ' + md(s[i]) for i in items)] + [s[a] for a in after])
    return '\n'.join(['<h2>%s</h2>' % s['title'], P % lead, '<ul style="margin:.7em 0;padding-inline-start:1.4em">'] + ['  <li>%s</li>' % s[i] for i in items]
                     + ['</ul>'] + [P % s[a] for a in after])


def pages(root):
    found = set()
    for pattern in ('**/*privacy*.html', '**/*privacy*.md', '**/privacy/index.html'):
        found |= set(glob.glob(os.path.join(root, pattern), recursive=True))
    return sorted(f for f in found if not SKIP.search(f))


def page_language(path, text):
    m = re.search(r'<html[^>]*\blang="([^"]+)"', text)
    if m: return m[1]
    parts = os.path.relpath(path).split(os.sep)
    for p in reversed(parts[:-1]):
        if language(p) and len(p) > 1 and re.fullmatch(r'[a-z]{2}(-[A-Za-z]+)?', p): return p
    return 'ko' if re.search('[가-힣]', text) else 'en'


def place(text, markdown):
    """(공용 절이 설 자리, 감쌀 상자들). 첫 소제목 앞. 소제목이 상자 안에 있으면 같은 상자를 하나 더 만들어 담는다."""
    if markdown:
        m = re.search(r'^## ', text, re.M)
        return (m.start(), []) if m else (None, [])
    top = re.search(r'</h1>', text)
    m = re.compile(r'<h2\b').search(text, top.end() if top else 0) or re.compile(r'<h3\b').search(text, top.end() if top else 0)
    if not m: return None, []
    at, boxes = m.start(), []
    while True:
        box = re.search(r'<(div|section|article)\b[^>]*>\s*$', text[:at])
        if not box: return at, boxes
        at = box.start()
        boxes.insert(0, (re.sub(r'\s+id="[^"]*"', '', box[0].strip()), box[1]))


def split(text):
    """[(언어, 그 언어의 글)]. 보통은 한 조각이고, <div data-lang="…"> 로 여러 언어를 담은 쪽은 언어마다 한 조각."""
    starts = [m for m in re.finditer(r'<div data-lang="([^"]+)"[^>]*>', text)]
    if len(starts) < 2: return [(None, text)]
    ends = [m.start() for m in starts[1:]] + [len(text)]
    return [('', text[:starts[0].start()])] + [(m[1], text[m.start():e]) for m, e in zip(starts, ends)]


def forwards(path, text):
    """다른 쪽으로 보내기만 하는 쪽인가. 언어를 골라 보내는 첫 쪽도 그렇다(언어 폴더 안의 쪽은 본문이다)."""
    in_language_folder = language(os.path.basename(os.path.dirname(path)))
    return 'http-equiv="refresh"' in text or (not in_language_folder and re.search(r'location\.replace\(lang\b', text))


def sync(root, mode=None, check=False):
    today, result = datetime.date.today().isoformat(), {'새로': 0, '고침': 0, '그대로': 0, '못 넣음': []}
    for path in pages(root):
        text = open(path, encoding='utf-8').read()
        if forwards(path, text): continue
        markdown, out = path.endswith('.md'), []
        for code, part in split(text):
            if code == '': out.append(part); continue
            lang = language(code or page_language(path, text))
            old = BLOCK.search(part)
            use = mode or (old[1] if old else 'kit')
            if not lang:
                result['못 넣음'].append((path, '문구가 없는 언어')); out.append(part); continue
            inner = '\n' + body(lang, use, markdown) + '\n'
            if old and old[1] == use and old[3] == inner:
                result['그대로'] += 1; out.append(part); continue
            block = START % (use, today) + inner + END
            if old:
                out.append(part[:old.start()] + block + part[old.end():]); result['고침'] += 1; continue
            at, boxes = place(part, markdown)
            if at is None:
                result['못 넣음'].append((path, '소제목이 없음')); out.append(part); continue
            block = ''.join(o for o, _ in boxes) + block + ''.join(f'</{tag}>' for _, tag in reversed(boxes))
            out.append(part[:at] + block + '\n\n' + part[at:]); result['새로'] += 1
        new = ''.join(out)
        if new != text and not check: open(path, 'w', encoding='utf-8').write(new)
    return result


if __name__ == '__main__':
    args = sys.argv[1:]
    check = '--check' in args
    mode = args[args.index('--mode') + 1] if '--mode' in args else None
    if mode not in (None, 'kit', 'own', 'feedback'): sys.exit('모드는 kit · own · feedback 중 하나')
    roots = [a for i, a in enumerate(args) if not a.startswith('--') and (i == 0 or args[i - 1] != '--mode')]
    if not roots: sys.exit(__doc__)
    bad = False
    for root in roots:
        r = sync(root, mode, check)
        print(os.path.basename(os.path.abspath(root)), '·', ' · '.join(f'{k} {v}' for k, v in r.items() if k != '못 넣음'))
        for p, why in r['못 넣음']: print('   못 넣음:', p, '-', why)
        bad |= bool(r['못 넣음']) or (check and bool(r['새로'] + r['고침']))
    sys.exit(1 if bad else 0)
