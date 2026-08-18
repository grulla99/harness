#!/usr/bin/env bash
# `/이해` 산출 HTML 자가 점검. 사용자에게 보여주기 **전에** 돌린다.
#
# 왜 필요한가: 규칙만 적어두면 "다이어그램 최소 1개" 를 세로 박스 스택 하나로
# 때우고 넘어간다(2026-08-11 실측: div.layer×7 + ▼×6, 신규/기존 구분 없음).
# 개수는 채웠는데 관계가 없는 그림이었다. 그래서 **모양**을 본다.
#
# 사용법: check-understand.sh <파일.html>
# 종료코드: 0 = 통과 / 1 = 지적 있음 (수정하고 다시 돌릴 것)

set -u
F="${1:-}"
[ -n "$F" ] || { echo "사용법: check-understand.sh <파일.html>" >&2; exit 1; }
[ -f "$F" ] || { echo "✗ 파일이 없다: $F" >&2; exit 1; }

python3 - "$F" <<'PY'
import os, re, sys

path = sys.argv[1]
html = open(path, encoding="utf-8", errors="replace").read()

issues, notes = [], []

# 0) 보관 위치 — `/tmp` 는 재부팅이면 사라진다. 3일 뒤 간격 반복으로 다시 열 물건이다.
#    차단(issue)이 아니라 참고(note)로 둔다: 이미 만들어 둔 /tmp 산출물을 하드 실패시키면
#    "고치라는데 고칠 게 없는" 상태가 된다 — 옮기라고 알려주는 것으로 충분하다.
#    경계에 os.sep 을 붙인다 — 안 붙이면 `~/Documents/이해-old/`, `~/Documents/이해백업/`
#    같은 **다른 디렉토리가 접두사만 같다는 이유로** 통과한다 (Codex 지적, 재현 확인).
_home = os.path.expanduser("~")
_want = os.path.realpath(os.path.join(_home, "Documents", "이해")) + os.sep
if not os.path.realpath(path).startswith(_want):
    notes.append(
        f"보관 위치가 `~/Documents/이해/` 밖이다 ({path}) — `/tmp` 계열은 재부팅이면 사라지는데 "
        "3일 뒤 간격 반복으로 다시 열어야 하는 물건이다. `mkdir -p ~/Documents/이해` 후 그리로 옮겨라")

def check_vague(html, sink):
    """애매한 비유가 현금화되지 않은 채 남아 있는지.

    비유 자체를 금지하는 게 아니라 **풀어주지 않은 비유**를 잡는다.
    같은 자리(±400자) 안에 실제 구조를 보여주는 흔적(코드·화살표·정의 표현)이
    있으면 통과. 산출물 종류와 무관하게 전부 검사한다 — 놀이터에서도 같은 규칙이다.
    """
    VAGUE = ["납작", "깨진", "깨져", "꼬인", "꼬여", "날아가", "먹힌", "먹혀",
             "흘러가", "제대로 안", "이상하게 되", "뭔가 문제"]
    CASHED = ["<code", "<pre", "→", "즉,", "즉 ", "다시 말해", "무슨 뜻이냐",
              "뜻입니다", "뜻이었", "라는 뜻", "때문", "{", "%w", "%v"]
    text = html
    hits = []
    for word in VAGUE:
        for m in re.finditer(re.escape(word), text):
            lo, hi = max(0, m.start() - 400), min(len(text), m.end() + 400)
            window = text[lo:hi]
            if not any(c in window for c in CASHED):
                hits.append(word)
                break
    if hits:
        sink.append(
            "풀어주지 않은 비유가 있다: " + ", ".join(f"'{h}'" for h in sorted(set(hits))) +
            ". 같은 문단 안에서 실제 구조(무엇이 어떻게 달라지는지)를 보이고, "
            "그 뒤로는 정확한 말만 써라 — 그리고 증상만이 아니라 "
            "인과 사슬 3단(무엇이 사라졌나 → 무엇이 실패하나 → 왜 그 증상인가)을 다 보여라 "
            "(03-playground.md '애매한 비유 금지')")


heads = [(m.start(), re.sub(r"<[^>]+>", "", m.group(1)).strip())
         for m in re.finditer(r"<h2[^>]*>(.*?)</h2>", html, re.S)]
titles_all = " ".join(t for _, t in heads)

# 산출물 종류를 먼저 가른다. 구조 요구는 `/이해`(설명서+퀴즈) 에만 적용된다 —
# `/놀이터` 나 퀴즈 단독 페이지에까지 들이대면 전부 오탐이 된다.
is_understand = (
    path.endswith("-이해.html")
    or ("퀴즈" in titles_all and ("구조" in titles_all or "요약" in titles_all))
)
if not is_understand:
    print(f"▶ 점검: {path}")
    print("\n△ `/이해` 산출물이 아니라고 판단해 구조 검사는 건너뛴다")
    print("   (파일명이 `-이해.html` 로 끝나거나, §퀴즈 + §구조/§요약 이 함께 있어야 대상)")
    # 보관 위치 규칙은 놀이터에도 적용된다 — 이 분기에서 버리면 규칙이 반쪽이 된다
    for n in notes:
        print("\n△ " + n)
    m = re.search(r"(^|\n)\s*pre\{([^}]*)\}", html)
    if "<pre" in html and (not m or "white-space" not in m.group(2)):
        print("\n△ `pre` CSS 에 white-space 가 없다 — 줄바꿈이 삼켜질 수 있다")
    # 애매한 비유는 산출물 종류와 무관하게 잡는다 (놀이터도 대상)
    vague = []
    check_vague(html, vague)
    if vague:
        print("\n✗ 지적 1건 — 고치고 다시 돌려라\n")
        print("  1. " + vague[0])
        sys.exit(1)
    sys.exit(0)

def check_quiz_quality(html, sink, notes):
    """퀴즈 문항이 '이 페이지에서만 통하는 지식' 을 묻고 있지 않은지.

    기준: 답을 알고 나면 다른 프로젝트에서도 쓸 수 있는가.
    - 페이지 내부 열거(①②③) 참조 → 번호를 외워야 시작되는 문항. 자기 완결이 아니다
    - 매직넘버/상수값 암기 → 값 자체는 전이되지 않는다
    """
    stems = re.findall(r'q:\s*"((?:[^"\\]|\\.)*)"', html)
    stems += [re.sub(r"<[^>]+>", "", m) for m in
              re.findall(r'class="qtext"[^>]*>(.*?)</p>', html, re.S)]
    if not stems:
        return
    enum = [t for t in stems if re.search(r"[\u2460-\u2468]", t)]
    if enum:
        sink.append(
            "문항 %d개가 페이지 내부 번호(①②③)를 참조한다 — "
            "번호를 외워야 시작되는 문항은 자기 완결이 아니다. "
            "'①(대조표 만들기)' 대신 '모든 건에 공통으로 쓰이는 대조표를 만드는 단계' 처럼 "
            "맥락을 문항 안에 풀어 써라 (02-quiz.md '자기 완결성')" % len(enum))
    # 3문항 이상이면 결함 찾기 슬롯이 있어야 한다 (02-quiz.md).
    # 마커("결함 찾기" tag) 기반이라 우회 가능 — 오탐 이력이 있어 우선 참고로만 둔다.
    if len(stems) >= 3 and "결함 찾기" not in html:
        notes.append(
            "결함 찾기 문항이 없다 — '왜 이렇게 했나' 는 판단의 소비다. 실코드 vs 결함 변형을 "
            "가려내는 문항 1개를 넣어라 (02-quiz.md '결함 찾기 문항', tag 는 \"결함 찾기\")")

    magic = [t for t in stems if re.search(r"0x[0-9A-Fa-f]{2,}|\b\d{3,}\b", t)]
    if magic:
        notes.append(
            "문항 %d개에 상수/매직넘버가 들어 있다 — 값 자체를 묻고 있지 않은지 확인하라. "
            "값이 아니라 '왜 그런 제한이 필요한가' 를 물어야 다른 데서도 쓴다" % len(magic))


def section(keyword):
    for i, (pos, title) in enumerate(heads):
        if keyword in title:
            end = heads[i + 1][0] if i + 1 < len(heads) else len(html)
            return html[pos:end]
    return None

# 1) 구조 섹션 존재
struct = section("구조")
if struct is None:
    issues.append("§구조 섹션이 없다. 설명서의 심장이므로 생략 불가")
    struct = ""

# 2) 그림이 있는가
visual = struct.count("<svg") + len(re.findall(r'<(?:div|span)[^>]*class="[^"]+"', struct))
if visual < 4:
    issues.append("§구조에 그림이 없다 — 문단만으로는 구조가 안 읽힌다")

# 3) 나열 판정: 같은 클래스 박스가 5개 이상 연속이면 '글머리표에 테두리 친 것'
# diagram-kit 의 관계형 부품(분기의 갈래, 전후비교의 한쪽 등)은 여러 개가 나오는 게 정상이다.
# 분기 3개면 갈래는 6개다 — 그걸 '나열' 로 세면 권장하는 그림을 오히려 막는다(실제로 그랬다).
# 세는 대상은 **관계를 뜻하지 않는 자체 정의 박스**로 한정한다.
KIT_PARTS = {"dk", "dk-branch", "dk-ba", "dk-pipe", "dk-cap", "dk-layer",
             "arm", "arms", "cond", "side", "vs", "chip", "badge", "node", "stage", "lyr"}
classes = [c for c in re.findall(r'<div[^>]*class="([a-zA-Z0-9_-]+)', struct)
           if c not in KIT_PARTS]
from collections import Counter
if classes:
    name, cnt = Counter(classes).most_common(1)[0]
    if cnt >= 5:
        issues.append(
            f"§구조가 나열이다 — `.{name}` 박스가 {cnt}개. 같은 상자를 세로로 쌓는 건 "
            "글머리표에 테두리를 친 것이다. 3~4 덩어리로 묶고, 분기·전후비교·데이터변화 중 "
            "최소 하나를 섞어라 (assets/diagram-kit.html)")

# 4) 신규/기존 구분 — 이 PR 이 뭘 바꿨는지가 그림에 있어야 한다
if struct and not re.search(r'class="[^"]*\b(new|old)\b|신규|기존|badge|이 PR', struct):
    issues.append("§구조에 신규/기존 구분이 없다 — 무엇이 이번에 생긴 것인지 색·배지로 표시하라")

# 4-bis) 퀴즈가 있으면 답안 보존 모듈이 있어야 한다.
#        없으면 사용자가 쓴 답이 새로고침 한 번에 사라지고, AI 가 채점할 방법도 없다.
if ("<textarea" in html or 'type="radio"' in html) and 'id="asExport"' not in html:
    issues.append(
        "답안 보존 모듈이 없다 — 사용자가 쓴 답이 새로고침하면 날아가고 AI 가 채점할 수도 없다. "
        "assets/answer-store.html 을 붙이거나 bin/add-answer-store.sh 로 주입하라")

# 4-bis-2) 주관식은 페이지가 판정하지 못한다 — "AI 채점" 안내가 있어야 한다.
#          키워드 매칭이 "정답입니다" 를 선언하면 허술한 판정이 사실처럼 굳는다 (2026-08-14 지적).
if re.search(r'<textarea[^>]*id="(?!pgPredict)', html) and not re.search(r"AI 채점|채점 대기", html):
    issues.append(
        "주관식이 있는데 'AI 채점' 안내가 없다 — 키워드 매칭은 판정이 아니다(단어만 넣은 "
        "오답 통과·동의어 정답 차단). 페이지는 '제출됨 — 최종 판정은 AI 채점' 까지만 말하고, "
        "힌트 후 재확인 시 그대로 제출을 허용하라 (02-quiz.md '주관식')")

# 4-ter) 풀어주지 않은 비유
check_vague(html, issues)

# 4-quater) 퀴즈 문항의 전이 가능성
check_quiz_quality(html, issues, notes)

# 4-quinquies) 예측 관문 — 설명보다 먼저 예측을 받았는가
if 'id="pgPredict"' not in html:
    issues.append(
        "예측 관문이 없다 — 설명부터 읽으면 '아 그렇구나' 로 끝난다(유창성 착각). "
        "assets/predict-gate.html 을 </header> 뒤에 붙여 제출 전에는 설명이 안 열리게 하라")
else:
    # 관문은 있는데 질문이 없으면 사용자는 "뭘 적으라는 거냐"에서 멈춘다 (2026-08-13 실측)
    if 'id="pgQuestion"' not in html:
        issues.append(
            "예측 관문에 질문이 없다 — 사실(문제·손댄 영역)만 주면 무엇을 예측하라는지 모른다. "
            "pgQuestion 블록에 '당신이 구현한다면 무엇을 만들/바꾸겠나 · 어디가 까다롭겠나' 를 "
            "그 변경에 맞게 구체화해서 넣어라")
    if "(변경의 목적 · 손댄 영역 · 규모)" in html:
        issues.append(
            "예측 관문의 '지금까지 아는 것' 이 템플릿 placeholder 그대로다 — "
            "문제·손댄 영역·규모를 실제 내용으로 채워라")

# 4-sexies) 반증 가능한 근거 — 내 산문만으로 된 설명은 내 오해를 그대로 전달한다
if not re.search(r"실패하는 테스트|테스트 출력|실행 결과|재현 명령|확인하지 못했", html):
    notes.append(
        "'이 변경이 없으면 무엇이 실패하는지' 를 돌려본 결과로 보인 곳이 없다 — "
        "설명이 내 산문에만 묶이면 내가 틀렸을 때 그 오해가 정답으로 채점된다. "
        "확인 못 했으면 '확인하지 못했다' 고 명시하라")

# 5) 👀 캡션이 그림 수만큼 있는가
caps = html.count("👀")
if caps == 0:
    issues.append("`👀 보실 곳:` 캡션이 없다 — 그림 해석을 사용자에게 떠넘기지 마라")

# 6) 섹션 순서 (코드가 퀴즈 앞, 구조가 코드 앞)
titles = [t for _, t in heads]
def idx(k):
    return next((i for i, t in enumerate(titles) if k in t), -1)
i_s, i_c, i_q = idx("구조"), idx("코드"), idx("퀴즈")
if i_s >= 0 and i_c >= 0 and i_s > i_c:
    issues.append("§구조가 §코드보다 뒤에 있다 — 코드를 먼저 보면 구조가 아니라 문자열을 읽는다")
if i_c >= 0 and i_q >= 0 and i_c > i_q:
    issues.append("§코드가 §퀴즈보다 뒤에 있다 — 코드는 설명의 맨 마지막, 퀴즈 앞이다")

# 7) 구조 그림이 코드 섹션과 같은 내용인지 (호출 순서 중복)
code = section("코드") or ""
if struct and code:
    st = set(re.findall(r"[\w./-]+\.(?:go|ts|tsx|py|vue|sh)", struct))
    ct = set(re.findall(r"[\w./-]+\.(?:go|ts|tsx|py|vue|sh)", code))
    if len(st) >= 4 and st and len(st & ct) / len(st) > 0.8:
        notes.append(
            f"§구조가 §코드와 같은 파일들을 같은 순서로 훑는 것 같다(겹침 {len(st&ct)}/{len(st)}). "
            "호출 순서는 §코드가 맡는다 — 구조 그림은 코드가 못 보여주는 것(신규 여부·분기·값 변화)을 맡아라")

# 8) 코드 블록 줄바꿈 함정
for m in re.finditer(r'<div[^>]*class="([^"]*)"[^>]*>\s*<code', html):
    pass
if "<pre" in html:
    m = re.search(r"(^|\n)\s*pre\{([^}]*)\}", html)
    if not m or "white-space" not in m.group(2):
        notes.append("`pre` CSS 에 white-space 가 없다 — 브라우저가 줄바꿈을 삼켜 한 줄로 뭉갤 수 있다")

print(f"▶ 점검: {path}")
if issues:
    print(f"\n✗ 지적 {len(issues)}건 — 고치고 다시 돌려라\n")
    for i, s in enumerate(issues, 1):
        print(f"  {i}. {s}")
if notes:
    print(f"\n△ 참고 {len(notes)}건\n")
    for i, s in enumerate(notes, 1):
        print(f"  {i}. {s}")
if not issues and not notes:
    print("\n✓ 통과")
elif not issues:
    print("\n✓ 차단 사유 없음 (참고만)")
sys.exit(1 if issues else 0)
PY
