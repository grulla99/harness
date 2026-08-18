# Chapter 02 — context.md 템플릿

`.harness/<slug>/context.md` 는 시방서. AI가 기억을 잃어도 여기서 복원한다.

```markdown
# Context: <작업명>

## 결정 사항 (Decisions)
- [YYYY-MM-DD] <결정> — 이유: <왜 이렇게 정했나>

## 결정 변경 로그 (Decision Changes)
- [YYYY-MM-DD] <이전> → <이후> — 이유: <근거>

## 참고 자료 (References)
- 코드: `path/to/file.go:123`
- 문서: <url>
- 이슈: #1234
- 회의 노트: <경로>

## 핵심 용어 (Glossary)
- 조직 vs 그룹: 이 프로젝트에선 **조직**으로 통일
- ...

## 환경 / 시크릿 위치
- DB: <어디 정의>
- API key: <어디 정의> (값은 절대 여기에 적지 않음)

## 함정 (Gotchas)
- 이 모듈은 X 패턴을 쓰지 마라 (이유)
- Y 함수는 트랜잭션 밖에서 호출하면 안 됨
```

## 작성 팁
- 결정 사항은 **결과물**이 아닌 **이유**를 써라. 결과물은 코드를 보면 된다.
- 시크릿/토큰 값을 적지 마라. 위치만.
- 참고 코드 링크는 `file:line` 형식으로.
