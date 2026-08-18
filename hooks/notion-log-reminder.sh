#!/usr/bin/env bash
# Stop hook — Notion 작업 로그(명령형) 넛지.
# 매 턴 끝에 "FE/PR 이슈나 코드이해 Q&A 가 있었으면 `노션 정리` 했나?" 를 상기시킴.
# 비차단. retry 시 skip 해서 노이즈 방지. 실제 쓰기는 사용자가 명령할 때 AI 가 수행.

set -u

input="$(cat)"

stop_active=$(printf '%s' "$input" | python3 -c "
import sys, json
try:
    d = json.load(sys.stdin)
    print('true' if d.get('stop_hook_active') else 'false')
except Exception:
    print('false')
" 2>/dev/null || echo "false")

if [ "$stop_active" = "true" ]; then
  exit 0
fi

cat <<'EOF'
─────────────────────────────────────────
🗂️  Notion 로그 체크 (명령형 — 자동 기록 안 함)
  이번 대화에 아래가 있었으면 `노션 정리` 라고 명령하세요:
  ① FE 요청 / PR 리뷰 지적 / 수정·개선 이슈  → FE·PR 카드보드
  ② 코드 line-by-line 이해 질문 & 답변        → 코드이해 Q&A
  (규칙: harness.md §6 / 페이지ID: memory project_notion_log.md)
─────────────────────────────────────────
EOF
exit 0
