# Chapter 03 — checklist.md 템플릿

`.harness/<slug>/checklist.md` 는 공정표. 진행률을 한눈에.

```markdown
# Checklist: <작업명>

마지막 갱신: YYYY-MM-DD HH:MM

## 진행률
- 완료: 0 / N
- 진행중: <step 이름>

## Steps
- [ ] 1. <plan.md step 1과 동일 문구>
  - [ ] 세부 1-1
  - [ ] 세부 1-2
- [ ] 2. ...

## 후속 / 발견된 이슈 (Discovered)
- [ ] 작업 도중 새로 발견된 항목 — plan.md 에는 없음

## 완료된 PR / 커밋
- (작업 완료 시 추가)
```

## 갱신 규칙
1. step을 시작할 때 → 해당 항목을 `[~]` 로 표시 (마크다운 호환은 `[ ]` 유지하고 별도 메모)
2. step을 끝낼 때 → 즉시 `[x]` 로 변경
3. 한 step 안에서 새 작업이 발견되면 → "후속" 섹션에 추가, 절대 plan.md 를 임의 수정 금지
4. 결정이 바뀌면 → context.md 의 변경 로그에 적고, 영향 받는 step을 갱신
