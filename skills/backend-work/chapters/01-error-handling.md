# Chapter 01 — 에러 핸들링

## Wrap 규칙
```go
if err != nil {
    return fmt.Errorf("createUser: insert org_member: %w", err)
}
```
- **무엇을 시도했는가** 가 컨텍스트에 들어간다
- `%w` 로 원본 보존 → `errors.Is/As` 호환

## 분류
1. **사용자 에러** (잘못된 입력) → 4xx, 도메인 에러 타입
2. **시스템 에러** (DB 다운, 외부 API 실패) → 5xx, 알람
3. **예상된 미발생** (not found 등) → 도메인 typed error

```go
var ErrUserNotFound = errors.New("user not found")
// 사용 시
if errors.Is(err, ErrUserNotFound) { ... }
```

## 로깅
- 한 에러는 **한 곳에서만** 로그한다 (보통 최상위 핸들러)
- 중간에서는 wrap 만, log 금지 — 중복 로그 폭증 방지
- 시크릿/토큰 로그 금지

## 패닉
- `panic` 은 진정한 invariant 위반에만 사용
- HTTP 핸들러에서는 recover 미들웨어 필수

## 테스트
- 각 도메인 에러는 별도 테스트 케이스
- `errors.Is` 로 검증 (문자열 비교 금지)
