# notes/ — 개인 지식 베이스

FE 요청·버그 수정·코드 리뷰 등 **반복되는 실수와 도메인 사실**을 1교훈 1카드로 누적한다.
회사 work-log 와 분리 — 여기는 **본인용**이라 톤·정밀도 자유.

> 공개 레포에는 카드 내용을 넣지 않는다 (업무 도메인 정보가 담기므로).
> 카드 파일은 각자 로컬/비공개 저장소에서 관리하고, 여기는 구조와 규칙만 둔다.

## 디렉터리

| 폴더 | 무엇을 모으나 | 카드 예시 (파일명 형태) |
|---|---|---|
| `api-pitfalls/` | "이 API 쓰지 마, 저거 써" 같은 함정·오용 | put-items-no-batch.md |
| `review-patterns/` | PR 리뷰에서 반복 지적되는 패턴 | swagger-drift-service-wide.md |
| `system-facts/` | 도메인/시스템 사실 (한 번 학습하면 자산) | scd2-history-model.md |
| `incidents/` | 인시던트 + 진단 절차 | dead-handler-behind-endpoint.md |

## 카드 작성 규칙 (Karpathy #2: 최소만)

1. **1 카드 = 1 교훈**. 두 가지면 두 파일로.
2. **파일명**: `kebab-case`. 핵심을 단어 4~6개로.
3. **본문 최대 30줄** 권장. 길어지면 `system-facts/`로 빼고 여기선 링크.
4. **frontmatter** 필수 (검색·필터용):
   ```yaml
   ---
   date: YYYY-MM-DD
   tags: [api, mistake]                # 자유, but 일관 유지
   related: PR#NN, 작업명
   stack: backend | frontend | infra
   severity: low | medium | high       # 재발 시 비용
   ---
   ```
5. **본문 4섹션** (강제 아니나 권장):
   - **상황** — 무슨 일이 있었나 (구체적 트리거)
   - **원인** — 코드/구조 근거 (파일:라인 인용)
   - **다음에** — 다음에 어떻게 다르게 할지 (action)
   - **근거** — 파일·PR·이슈 링크

## 안티패턴 (이 노트가 죽는 길)

- 거대 회고 1장 → 안 봄. **카드 단위로 쪼개라.**
- 작업 중간 메모 → `.harness/<slug>/` 에. 여기는 **사후 교훈**.
- "다음에 잘하자" 같은 추상 결심 → action 없으면 빼라.
