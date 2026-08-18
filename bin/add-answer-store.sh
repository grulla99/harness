#!/usr/bin/env bash
# 이미 만들어진 `/이해`·퀴즈 HTML 에 답안 자동저장 + 내보내기 모듈을 주입한다.
#
# 새로 만드는 페이지는 assets/answer-store.html 을 처음부터 넣으면 되고,
# 이 스크립트는 **이미 사용자에게 건넨 페이지를 되살릴 때** 쓴다.
#
# 사용법: add-answer-store.sh <파일.html> [...]
# 멱등: 이미 주입돼 있으면 건너뛴다. 원본은 <파일>.bak 으로 남긴다.

set -u

ASSET="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/skills/pr-understand/assets/answer-store.html"
[ -f "$ASSET" ] || { echo "✗ 모듈이 없다: $ASSET" >&2; exit 1; }
[ $# -gt 0 ] || { echo "사용법: add-answer-store.sh <파일.html> [...]" >&2; exit 1; }

rc=0
for F in "$@"; do
  if [ ! -f "$F" ]; then echo "✗ 없음: $F"; rc=1; continue; fi
  if grep -q 'id="asExport"' "$F"; then echo "· 이미 있음, 건너뜀: $(basename "$F")"; continue; fi
  if ! grep -q '</body>' "$F"; then echo "✗ </body> 가 없어 주입 지점을 못 찾음: $(basename "$F")"; rc=1; continue; fi

  cp "$F" "$F.bak"
  python3 - "$F" "$ASSET" <<'PY'
import sys, io
target, asset = sys.argv[1], sys.argv[2]
html = io.open(target, encoding="utf-8").read()
mod  = io.open(asset,  encoding="utf-8").read()
i = html.rfind("</body>")
io.open(target, "w", encoding="utf-8").write(html[:i] + "\n" + mod + "\n" + html[i:])
PY
  echo "✓ 주입: $(basename "$F")  (원본 → $(basename "$F").bak)"
done
exit $rc
