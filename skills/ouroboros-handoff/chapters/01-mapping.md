# Chapter 01 — Seed → 3 문서 매핑

## 매핑 표
| Ouroboros Seed 필드 | 본 레포 문서 | 위치 |
|---|---|---|
| `goal` | `plan.md` | "## 목표 (Why)" 섹션 |
| `success_criteria[]` | `plan.md` | "## 성공 기준 (Done When)" 체크박스 |
| `constraints[]` | `plan.md` | "## 의존성 / 위험" 또는 별도 "Constraints" 섹션 |
| `out_of_scope[]` | `plan.md` | "## 비범위 (Out of Scope)" |
| `ontology` (도메인 모델) | `context.md` | "## Glossary" + "## Decisions" |
| `decisions[]` (with reasoning) | `context.md` | "## Decisions" — "[YYYY-MM-DD] X — 이유: Y" 형식 |
| `references[]` | `context.md` | "## 참고 자료" |
| `steps[]` (Ouroboros 가 분해한) | `checklist.md` | "## Steps" 체크박스 |
| `lineage_id` | `context.md` | "## 참고 자료" 의 "Ouroboros lineage" 항목 |
| `ambiguity_score` | `context.md` | "## Decisions" 에 진입 통과값 명시 |
| `evaluation_results` | `context.md` | "## Decisions" 에 "Ouroboros eval: PASS" |

## 변환 예시

### Ouroboros Seed (입력)
```json
{
  "lineage_id": "lin_abc123",
  "goal": "팀용 task management CLI",
  "success_criteria": [
    "10명 팀이 1주 사용 후 NPS ≥ 30",
    "10만 task 까지 100ms 내 list"
  ],
  "constraints": ["Go 1.21+", "SQLite", "single binary"],
  "out_of_scope": ["mobile app", "real-time sync"],
  "ontology": {
    "Task": {"deletable": true, "archivable": true, "shared": true},
    "Priority": {"levels": ["P0", "P1", "P2", "P3"]}
  },
  "decisions": [
    {"text": "SQLite 단일파일", "why": "단일 바이너리 제약 + 동시성 충분"}
  ],
  "ambiguity_score": 0.18,
  "steps": [
    "schema 정의",
    "CLI 명령어 (add/list/done/archive)",
    "검색/필터링",
    "import/export"
  ]
}
```

### 변환 후 plan.md
```markdown
# Plan: task-management-cli

생성일: 2026-05-06
담당: <이름>
상태: approved

## 목표 (Why)
팀용 task management CLI

## 성공 기준 (Done When)
- [ ] 10명 팀이 1주 사용 후 NPS ≥ 30
- [ ] 10만 task 까지 100ms 내 list

## 범위 (In Scope)
- (Steps 참조)

## 비범위 (Out of Scope)
- mobile app
- real-time sync

## 단계 (Steps)
1. schema 정의 (Task, Priority 모델)
2. CLI 명령어 (add/list/done/archive)
3. 검색/필터링
4. import/export

## 의존성 / 위험 (Risks)
- Go 1.21+
- SQLite
- single binary 제약
```

### 변환 후 context.md
```markdown
# Context: task-management-cli

## 결정 사항 (Decisions)
- [2026-05-06] SQLite 단일파일 — 이유: 단일 바이너리 제약 + 동시성 충분
- [2026-05-06] Ouroboros eval: PASS (Ambiguity 0.18, lineage lin_abc123)

## 참고 자료 (References)
- Ouroboros lineage: `lin_abc123` (재시작: `ooo resume-session lin_abc123`)
- Seed.json: <위치 또는 git 경로>

## 핵심 용어 (Glossary)
- Task: 삭제 가능, 보관 가능, 공유 가능
- Priority: P0~P3 레벨
```

### 변환 후 checklist.md
```markdown
# Checklist: task-management-cli

## Steps
- [ ] 1. schema 정의 (Task, Priority 모델)
- [ ] 2. CLI 명령어 (add/list/done/archive)
- [ ] 3. 검색/필터링
- [ ] 4. import/export

## 후속 / 발견된 이슈 (Discovered)
- (작업 중 추가)
```

## Steps 가 너무 적을 때 (4개 미만)
Ouroboros 의 자동 분해가 거칠 수 있음. 본 스킬 호출자는 4개 미만이면 plan-and-save 의 1단계로 되돌아가 5–12 step 으로 재분해.

## Ouroboros 의 evolve 로 변경됐을 때
1. 새 Seed 와 기존 Seed 의 diff 확인
2. context.md 의 "결정 변경 로그" 에 추가
3. 영향 받는 step 을 checklist.md 에서 갱신 (완료된 항목은 보존, 영향 없는 새 항목 추가)
