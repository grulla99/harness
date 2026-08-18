---
name: plan-and-save
description: 큰 작업(새 기능, 리팩토링, 처음부터 다시 만들기) 시작 시 계획→검토→3개 문서 저장 후 새 대화에서 이어가는 작업기억 워크플로우
---

# Plan & Save — 작업 기억 시스템 (목차)

> 30분 후에도 흐트러지지 않는 AI 작업의 핵심.
> "계획 없이 바로 작업 시작" = 최악의 패턴. 항상 이 매뉴얼을 거친다.

## 언제 발동하나
- 사용자가 큰 작업을 요청했을 때 (새 기능, 리팩토링, 마이그레이션, 처음부터 재작성)
- manual-suggester.sh 가 자동 추천한 경우
- 단순 1-shot 수정이 아닌 다단계 작업

## Ouroboros (외부) 와의 관계
- 요청이 **모호** 하면 먼저 Ouroboros 의 `ooo interview` → `ooo seed` 로 검증된 Seed 만들기 → `ouroboros-handoff` 스킬로 본 스킬에 핸드오프
- 요청이 **이미 구체적** 이면 (사용자가 plan 수준의 명세 제공) 인터뷰 건너뛰고 바로 1단계 진행
- Ouroboros 미설치면: `/plugin install ouroboros@ouroboros` 후 `ooo setup`

## 3단계 프로세스 (요약)
1. **계획 수립** — 챕터 `chapters/01-plan-template.md` 참조
2. **검토** — AI 계획에 대한 사용자 검토. 핵심 오해 여부 확인
3. **저장** — `chapters/02-context-template.md`, `chapters/03-checklist-template.md` 형식으로 3개 문서 작성

## 선택 절차 — 능력 훈련 모드 (사용자가 먼저 꺼낼 때만)

AI 와 일할 때 결과물 품질을 가르는 능력은 **지시의 해상도**와 **분해**다.
둘 다 남이 한 것을 읽어서는 안 늘고 직접 해봐야 는다. 큰 작업에서 가끔,
**사용자가 원할 때만** 아래를 끼운다 (매번 요구하면 숙제가 되고 "알아서 해" 흐름과 충돌한다):

- **지시 먼저** — 사용자가 **5줄 이내 지시문**을 먼저 쓴다. 나는 구현하지 않고
  *"이 지시로는 여기가 갈립니다"* — 모호점 2~4개를 되돌려준다. 각 모호점에는
  "안 정하면 이렇게 됩니다"를 붙인다. 자기 지시문의 구멍을 보는 것이 해상도 훈련이다
- **분해 먼저** — 1단계에서 계획을 내가 세우기 전에, 사용자가 단계 분해를 먼저
  제안한다(거친 목록이면 충분). 나는 **빠진 것 · 검증 불가능한 덩어리 · 순서 위험**만
  비평하고, 합쳐서 plan.md 로 만든다

둘 다 산출물은 평소와 같다 (plan/context/checklist 3-doc). 훈련이 워크플로우를 바꾸지 않는다.

## 저장 위치
- **프로젝트 루트의 `.harness/<slug>/`** (cwd 하위)
  - `plan.md`
  - `context.md`
  - `checklist.md`
- `<slug>` 은 작업명 kebab-case (예: `migrate-auth-2026q2`)

## 절대 규칙
1. 사용자가 계획을 승인했어도 **바로 실행 금지**. 먼저 3개 문서 저장.
2. 그다음 사용자에게 **"새 대화 시작 후 `.harness/<slug>/plan.md` 부터 Read하고 이어가라"** 안내.
3. 한 번에 1~2개 작업만 진행. 끝낼 때마다 `checklist.md` 갱신.
4. 도중에 결정이 바뀌면 `context.md` 의 **결정 변경 로그** 섹션에 추가.

## 챕터 인덱스 (필요한 것만 Read)
| 챕터 | 언제 | 내용 |
|------|------|------|
| `chapters/01-plan-template.md` | 1단계 시작 시 | plan.md 양식 |
| `chapters/02-context-template.md` | 3단계에 진입 시 | context.md 양식 |
| `chapters/03-checklist-template.md` | 3단계에 진입 시 | checklist.md 양식 |

## 함께 호출할 만한 에이전트 (Claude Code subagent)
> ⚠️ 예전에 여기 있던 `my-contrarian`·`my-simplifier`·`my-researcher` 는 **삭제됐다**
> (2026-08 정리, 30일 호출 0회). 실재하는 것만 쓴다 — `rules/agents.md` 참조.
- `Explore` (내장) — 기존 코드·유사 구현 넓게 탐색
- `회사 플러그인의 simplify-reviewer` — 옵션 중 가장 단순한 것 누락 점검
- `회사 플러그인의 adversarial-verifier` — 계획의 완료 조건이 검증 가능한지 사전 점검

## Ouroboros 명령어 (외부)
큰 작업 단계별 도구. `plan-and-save` 와 직교한다:
- `ooo interview` — Wonder→Ontology, 가정 드러내기
- `ooo seed` — 확정된 스펙
- `ooo evaluate` — 3-stage 검증 (Mechanical / Semantic / Multi-Model Consensus)
- `ooo evolve` — 30-gen 진화 루프, Similarity ≥ 0.95 수렴
- `ooo unstuck` — 5가지 페르소나 (막혔을 때)

## 자주 빠지는 함정
- "알아서 해" 라는 사용자 지시 → 반드시 1단계로 되돌아가 계획 작성
- 한 번에 모든 작업 시도 → 1~2개씩 끊고 체크리스트 갱신 후 보고
- `plan.md` 와 `checklist.md` 가 어긋남 → context.md 의 결정 로그로 동기화
