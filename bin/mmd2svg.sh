#!/usr/bin/env bash
# mermaid(.mmd) → 인라인용 SVG 두 장(라이트/다크) + 붙여넣을 HTML 조각.
#
# 왜 미리 굽는가: `/이해`·`/놀이터` 산출물은 **단일 자족 HTML** 이어야 한다.
#   - CDN <script> → 나중에 오프라인에서 열면 그림이 사라진다
#   - mermaid.js 인라인 → 페이지마다 +3.5MB
#   - 미리 SVG 로 구움 → +14KB, JS 없음, 완전 자족  ← 이 스크립트
# 실측(2026-08-11): 첫 실행은 설치 때문에 오래 걸리고 이후엔 ~0.7초.
#
# 사용법:
#   mmd2svg.sh <input.mmd> [출력 베이스이름]
#   mmd2svg.sh diagram.mmd            → diagram-light.svg / diagram-dark.svg / diagram.snippet.html
#
# 출력한 snippet 을 그대로 페이지에 붙이고, CSS 는 한 번만 넣으면 된다(스크립트가 안내).

set -u

die() { printf '✗ %s\n' "$1" >&2; exit 1; }

IN="${1:-}"
[ -n "$IN" ] || die "사용법: mmd2svg.sh <input.mmd> [출력 베이스이름]"
[ -f "$IN" ] || die "입력 파일이 없다: $IN"

BASE="${2:-${IN%.*}}"
command -v npx >/dev/null 2>&1 || die "npx 가 없다 (node 설치 필요)"

render() {
  local theme="$1" out="$2"
  # -b transparent: 페이지 배경과 섞이게. 배경을 흰색으로 두면 다크모드에서 흰 판이 뜬다.
  npx -y @mermaid-js/mermaid-cli -i "$IN" -o "$out" -t "$theme" -b transparent >/dev/null 2>&1
  [ -s "$out" ] || die "렌더 실패($theme). 첫 실행이면 mermaid-cli 다운로드에 시간이 걸린다 — 다시 시도해 보라"
}

echo "▶ 렌더 중 (첫 실행은 mermaid-cli 설치로 오래 걸릴 수 있다)"
render default "$BASE-light.svg"
render dark    "$BASE-dark.svg"

SNIPPET="$BASE.snippet.html"
{
  printf '<div class="mmd">\n'
  printf '  <div class="mmd-light">\n'
  # <?xml …?> 프롤로그는 인라인 삽입 시 불필요하고 파서를 흔든다 — 제거한다
  sed '/^<?xml/d' "$BASE-light.svg" | sed 's/^/    /'
  printf '  </div>\n  <div class="mmd-dark">\n'
  sed '/^<?xml/d' "$BASE-dark.svg" | sed 's/^/    /'
  printf '  </div>\n</div>\n'
} > "$SNIPPET"

cat <<EOF

✓ 완료
  $BASE-light.svg   ($(wc -c < "$BASE-light.svg" | tr -d ' ') bytes)
  $BASE-dark.svg    ($(wc -c < "$BASE-dark.svg" | tr -d ' ') bytes)
  $SNIPPET          ← 이 파일 내용을 페이지에 그대로 붙인다

페이지 CSS 에 아래를 **한 번만** 추가 (이미 있으면 생략):

  .mmd svg{max-width:100%;height:auto;display:block;margin:0 auto}
  .mmd-dark{display:none}
  @media (prefers-color-scheme:dark){
    .mmd-light{display:none}
    .mmd-dark{display:block}
  }

⚠️ 그림 아래에는 반드시 "👀 보실 곳:" 캡션을 달 것 (harness.md §3-ter / 01-explainer.md)
EOF
