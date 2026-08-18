#!/usr/bin/env bash
# UserPromptSubmit hook — analyze user prompt + cwd, recommend relevant
# personal skill manuals so Claude reads them before working.
#
# 4-condition matching: keyword, intent, work location, file extension hints.
# Output is injected as additional context for the upcoming turn.

set -u

# harness telemetry — record this run (never reads stdin, never fails)
_telemetry_lib="$(dirname "$0")/lib/telemetry.sh"; [ -r "$_telemetry_lib" ] && . "$_telemetry_lib" && harness_log_hook "manual-suggester" "UserPromptSubmit" ran

input="$(cat)"

prompt=$(printf '%s' "$input" | python3 -c "
import sys, json
try:
    print(json.load(sys.stdin).get('prompt', ''))
except Exception:
    pass
" 2>/dev/null || true)

cwd=$(printf '%s' "$input" | python3 -c "
import sys, json
try:
    print(json.load(sys.stdin).get('cwd', ''))
except Exception:
    pass
" 2>/dev/null || true)

lp=$(printf '%s' "$prompt" | tr '[:upper:]' '[:lower:]')
lc=$(printf '%s' "$cwd" | tr '[:upper:]' '[:lower:]')

skills=()
# 이해 질문 신호. 스킬 추천과 **독립** 이다 — 아래 (5-ter) 참조
qna=0

# (1) intent: large work
#   - 모호하면 Ouroboros 의 ooo interview 를 권장 (ooo plugin 설치되어 있을 때)
#   - 그 후 ouroboros-handoff 스킬로 본 레포의 plan-and-save 로 넘김
if printf '%s' "$lp" | grep -Eq '(처음부터|새 기능|새기능|리팩토링|전면|새로 만들|새로만들|밑바닥|from scratch|refactor|new feature|migrate|migration|마이그레이션|만들어 ?줘|만들고 ?싶|tool 만|cli 만|system 만|시스템 만|기능 추가|기획)'; then
  skills+=("ouroboros-handoff")
  skills+=("plan-and-save")
fi

# (2) frontend keywords / path
if printf '%s' "$lp" | grep -Eq '(\.tsx?|\.vue|컴포넌트|component|frontend|프론트|nextjs|next\.js|vue|react|tailwind|tsx|jsx)'; then
  skills+=("frontend-work")
elif printf '%s' "$lc" | grep -Eq '(frontend|next|vue|nuxt)'; then
  skills+=("frontend-work")
fi

# (3) backend keywords / path
if printf '%s' "$lp" | grep -Eq '(\.go|golang| go [a-z]|api|백엔드|backend|gorm|mssql|trans(action)?|트랜잭션|sql|마이그|migration)'; then
  skills+=("backend-work")
elif printf '%s' "$lc" | grep -Eq '(backend|-go(-|$)|go-backend|/go/)'; then
  skills+=("backend-work")
fi

# (4) any modify/fix → quality-gate operations manual
if printf '%s' "$lp" | grep -Eq '(수정|버그|버그픽스|fix|패치|hotfix|에러|오류)'; then
  skills+=("quality-gate")
fi

# (5-bis) 복구 훈련 신호 → 조타수 모드 (사용자가 직접 디버깅을 조타)
if printf '%s' "$lp" | grep -Eq '(조타|내가 잡아볼|내가 디버깅|디버깅.*내가 |직접 잡아볼)'; then
  skills+=("debug-helm")
fi

# (5) 이해가 막힌 신호 → PR 이해 3단계 (특히 ③ 놀이터)
#   "이해 안 간다" 는 순간은 PR 직후가 아니라 아무 때나 온다. 그때 사용자가
#   스킬 이름을 기억하고 있을 리 없으므로 훅이 먼저 꺼내 준다.
if printf '%s' "$lp" | grep -Eq '(이해가? ?안|이해안|모르겠|잘 ?모르|헷갈|감이 ?안|어렵다|어려워|놀이터|시각화|퀴즈)'; then
  skills+=("pr-understand")
  qna=1
fi

# (5-ter) 이해 **질문** 신호 → 답변 끝에 코드이해 Q&A 카드 초고를 붙인다
#   (5) 는 "막혔다" 는 신호고, 이건 "이게 뭐냐" 는 신호다. 둘은 다르다 —
#   막힘은 놀이터로 풀고, 질문은 답한 뒤 **박제**하지 않으면 그 턴에서 휘발된다.
#   실측: notes/ 최신 카드가 2026-08-12 에서 멈췄다. 질문은 계속 나왔는데 남지 않았다.
#   나중에 `/card` 를 다시 치는 비용이 박제를 막으므로, 답변한 김에 초고까지 만든다.
if printf '%s' "$lp" | grep -Eq '(뭐임|뭐야|뭔데|뭐냐|무슨 ?뜻|무슨 ?의미|무슨 ?소리|무슨 ?역할|무슨 ?차이|뭐하는|뭐 하는|역할이 ?(뭐|무엇)|의도가|왜 ?이렇|왜 ?이런|왜 ?그렇|왜 ?저렇|왜 ?이래|왜 ?이러|왜 ?안 |왜 ?필요|왜.{0,10}(골랐|택했|썼)|어떻게 ?동작|어떻게 ?되는|어떻게 ?작동|어떻게 ?하는|동작 ?방식|어떤 ?원리|어떤 ?의미|원리가|어디에 ?쓰|차이가? ?뭐|차이점|설명해 ?줘|설명 ?좀|궁금)'; then
  qna=1
fi

# 오탐 억제 — 같은 문장에 **작업 지시 동사**가 있으면 질문이 아니라 일이다.
# "이 API 가 왜 이렇게 느린지 프로파일링해서 고쳐줘" 는 답이 아니라 수정을 원한다.
# 억제 없이 두면 다단계 작업마다 "저장할까요?" 로 턴이 끊긴다 — 그러면 무시하게 되고,
# 무시되는 주입은 주입하지 않은 것과 같다 (실측 PR 2건에서 이미 겪었다).
# 두 번째 갈래는 **"문서에 써넣어라"** 다 — "README 에 뭐하는 건지 설명해 줘" 는
# 나에게 묻는 게 아니라 파일을 고치라는 뜻이다. 대상 뒤의 조사(에/을/를)가 그 신호다.
if [ "$qna" -eq 1 ] && printf '%s' "$lp" | grep -Eq '(고쳐|수정해|수정하|패치|추가해|추가하|작성해|작성하|넣어|바꿔|바꾸|만들어|구현|삭제|지워|리팩|배포|커밋|푸시|머지|돌려봐|실행해|써줘|써 줘|달아|정리해|(readme|리드미|문서|주석|본문|위키|명세)[[:space:]]*[에을를])'; then
  qna=0
fi

unique=$(printf '%s\n' "${skills[@]:-}" | awk 'NF && !seen[$0]++')

# ⚠️ 스킬 추천이 없어도 카드 안내는 나가야 한다 — "이거 왜 이래?" 처럼
#    질문만 던진 턴은 어떤 스킬에도 안 걸리는데, 정작 박제가 가장 필요한 턴이 그 턴이다.
if [ -z "$unique" ] && [ "$qna" -eq 0 ]; then
  exit 0
fi

if [ -n "$unique" ]; then
  echo "## 📚 관련 개인 매뉴얼 (자동 추천)"
  echo
  echo "아래 SKILL.md 목차를 먼저 Read하고, 필요한 **챕터만** 골라 읽으세요:"
  echo
  while IFS= read -r s; do
    echo "- \`~/.claude/skills/$s/SKILL.md\`"
  done <<<"$unique"
fi

# 이해가 막힌 신호 → ③ 놀이터를 바로 안내 (①② 를 거칠 필요 없다)
if printf '%s\n' "$unique" | grep -q "pr-understand"; then
  echo
  echo "💡 이해가 막힌 신호 감지. **\`놀이터 만들어줘\`** 라고 하면 만져볼 수 있는 HTML 을 만듭니다"
  echo "   (③ 은 ①설명서·②퀴즈를 거치지 않아도 됩니다. 대상은 PR 이 아니어도 됩니다)"
fi

# 이해 질문 신호 → 답한 김에 카드 초고까지 만든다 (나중에 다시 부르는 비용이 박제를 막는다)
if [ "$qna" -eq 1 ]; then
  echo
  echo "## 📇 이해 질문 감지 — **답변 끝에 카드 초고를 붙여라**"
  echo
  echo "답을 하고 끝내면 그 이해는 이 턴에서 휘발된다. 답변 마지막에 **📚 코드이해 Q&A**"
  echo "초고(질문 / 상황: 코드 발췌+\`file:line\` / 답변 / 개념·코드 예시)를 붙이고"
  echo "**\"이대로 저장할까요?\" 를 한 번만** 물어라 — 사용자가 \`/card\` 를 다시 치게 하지 마라."
  echo "승인하면 그때 저장한다. **승인 없이 저장 금지** (skill \`card\` 경로 D, D2.5 게이트 통과분만)."
  echo "교훈·재발방지 성격이면 Q&A 가 아니라 FE·PR형(경로 C, 로컬 notes 포함)이다."
fi

# 모호한 큰 작업 신호 → Ouroboros 사용 권장
if printf '%s\n' "$unique" | grep -q "ouroboros-handoff"; then
  echo
  echo "💡 모호한 큰 작업 신호 감지. **\`ooo interview\` 로 Seed 부터 만드세요** (Ouroboros plugin)."
  echo "   설치 안 되어 있으면: \`/plugin install ouroboros@ouroboros\` 후 \`ooo setup\`"
fi
echo
echo "_규약: \`~/.claude/rules/harness.md\` 참조_"
