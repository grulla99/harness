---
name: ouroboros-handoff
description: Ouroboros 의 ooo interview/seed 결과를 본 레포의 plan-and-save 워크플로우 (.harness/<slug>/{plan,context,checklist}.md)로 옮기는 핸드오프 가이드
---

# Ouroboros Handoff (목차)

> Ouroboros 가 "무엇을 만들지" 를 검증된 Seed 로 만들면, 본 add-on 이 "어떻게 안 까먹고 만들지" 를 책임진다.

## 언제 발동
- 사용자가 `ooo interview` / `ooo seed` / `ooo run` / `ooo evolve` 결과를 가지고 왔을 때
- manual-suggester.sh 가 큰 작업 키워드 감지 → 본 스킬과 `plan-and-save` 동시 추천
- Ouroboros 의 Seed.json 또는 EventStore 에 산출물이 있을 때

## 핸드오프 흐름
```
Ouroboros (interview→seed→evaluate)
    │
    │ Seed.json + Decisions
    ▼
ouroboros-handoff (본 스킬)
    │
    │ ① Seed → plan.md 의 목표/성공기준
    │ ② Decisions → context.md 의 Decisions
    │ ③ Seed.steps → checklist.md
    ▼
plan-and-save (본 레포)
    │
    │ .harness/<slug>/{plan,context,checklist}.md
    ▼
일반 작업 시작 (한 번에 1–2 step + quality-gate)
```

## 절차
1. 사용자에게 Seed/평가 산출물 위치 확인 (보통 Ouroboros 의 EventStore 또는 사용자가 붙여넣은 JSON)
2. 챕터 `chapters/01-mapping.md` 참조하여 Seed 필드 → 본 레포 3-문서로 매핑
3. `.harness/<slug>/` 생성 + 3개 문서 저장
4. `context.md` 의 References 섹션에 Ouroboros lineage id + **experience-store trace 포인터** 기록 (재시작·감사용)
   - v0.50 부터 실행 이력이 greppable 하게 남음: `ooo harness list` / `ooo harness show <run_id>` / `ooo harness trace <run_id>` / `ooo harness diff`
   - References 에 run_id 를 적어두면 나중에 `ooo harness trace <run_id>` 로 결정 흐름을 되짚을 수 있다
5. 사용자에게 "새 대화 열고 plan.md 부터 Read 하라" 안내 (`plan-and-save` 의 절대 규칙)

## Ouroboros 0.50 반영 (2026-07 갱신)
- **세션 재개 명령 개명**: 구 `ooo resume` → **`ooo resume-session`** (또는 `/ouroboros:resume-session`).
  Claude Code 기본 `/resume` 세션 피커를 가리지 않도록 개명됨. MCP 끊긴 뒤 in-flight 세션 재부착에 사용.
- **인터뷰 fan-out**: 모호성 milestone 마다 lateral-review(researcher/contrarian/simplifier +상황 시 architect)가 병렬 dispatch 된다.
  handoff 시 Seed 뿐 아니라 fan-out 에서 나온 대안·반론도 context.md 의 Decisions/허용된 위험에 함께 옮긴다.
- **provenance 게이트**: auto/seed 실행 전 저모호(≤0.20) + source-tagged ledger 결정을 요구.
  Seed 의 Ambiguity 가 0.2 초과면 여전히 `ooo interview` 로 되돌린다 (기존 규칙 유지).

## 절대 규칙
1. Seed 가 없는 채로 본 스킬 발동 금지 — 모호하면 사용자에게 `ooo interview` 먼저 실행 요청
2. Ouroboros 의 Decisions 를 본 레포의 context.md 에 옮길 때 **이유(Why)** 도 그대로 보존
3. Seed 가 변경되면 (Ouroboros 의 evolve 로) → context.md 의 결정 변경 로그에 추가
4. Ouroboros 의 lineage id 를 잃지 않기 — context.md 의 References 에 기록 필수

## 챕터 인덱스
| 챕터 | 언제 | 내용 |
|------|------|------|
| `chapters/01-mapping.md` | Seed → 3 문서 변환 시 | 필드 매핑 표 + 예시 |

## 자주 빠지는 함정
- Ouroboros 가 만든 Seed 를 그대로 plan.md 로 복붙 → 본 레포의 양식(plan-and-save chapter 01) 따라 재구성
- Decisions 만 옮기고 References (Ouroboros lineage) 누락 → 재시작 시 맥락 손실
- Ambiguity 점수가 0.2 초과인 채로 본 스킬 호출 → Ouroboros 로 되돌려보내기
