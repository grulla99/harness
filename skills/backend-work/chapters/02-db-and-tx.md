# Chapter 02 — DB 작업과 트랜잭션

## DB 쿼리 위치 (레이어 분리) — 2026-05 보강
- **DB 쿼리는 repository 에만 둔다.** raw(`tx.Raw`/`tx.Exec`)든 GORM 빌더
  (`tx.Table`/`tx.Model`/`tx.Joins`/`tx.Pluck`/`tx.Unscoped().Model` 등)든
  **usecase / controller 에서 직접 호출 금지.**
- usecase 는 repository **인터페이스 메서드만** 호출한다. DB 접근이 필요하면
  repository 에 메서드를 추가하고 usecase 는 그것을 부른다.
- 도메인 에러 매핑(`apperrors`)은 usecase, 기술 에러(`fmt.Errorf(... %w)`)는 repository.
- **자주 놓치는 함정**: `tx.Unscoped().Model(...)` 처럼 체인 중간에 끼면
  `tx.Model(` 단순 grep 에 안 걸려 누락된다. 넓은 패턴
  `(tx|db)\.(Unscoped\(\)\.)?(Raw|Exec|Table|Model|Joins|Pluck|Distinct)\(` 로 스캔하고,
  quality-gate hook 이 변경 파일에 대해 자동 검사한다.
- raw 가 불가피하면(stored proc / lock hint / recursive CTE / window) repository 함수
  바로 위에 사유 태그 `// raw-query-reason: <카테고리> — <설명>` 를 단다.

## 트랜잭션 경계
```go
// usecase
func (u *UserUsecase) CreateWithOrg(ctx context.Context, in dto.CreateUser) error {
    return u.txManager.Run(ctx, func(ctx context.Context) error {
        if err := u.userRepo.Create(ctx, ...); err != nil {
            return err
        }
        return u.orgRepo.AddMember(ctx, ...)
    })
}
```
- usecase 가 `Run` 시작/종료
- repository 는 ctx 에서 tx 꺼내 쓸 뿐, 자체 트랜잭션 시작 금지

## Soft Delete (회사 레포 규약)
```go
type Entity struct {
    DeletedAt     gorm.DeletedAt
    DeletedUserID *uint
}
// 삭제 시
db.Model(&e).Updates(map[string]any{
    "deleted_at": time.Now(),
    "deleted_user_id": actor.ID,
})
```
- **hard delete 금지** (DELETE FROM 직접 호출 금지)
- 조회 시 `Unscoped()` 사용은 매우 신중하게

## 마이그레이션
- AutoMigrate / DDL 실행 전 **반드시 사용자 승인** (bypass 모드라도)
- 비가역 변경(컬럼 drop, 타입 변경)은 별도 PR
- 데이터 백필이 필요하면 단계 분리: ① 컬럼 추가 → ② 백필 → ③ NOT NULL 강제

## SCD2 (이력 테이블)
- 워딩은 프로젝트 확정 용어로 통일 (동의어 혼용 금지)
- 변경 시 새 row 생성 + 이전 row 의 valid_to 업데이트

## 테스트
- mock DB 금지. 실제 DB 연결로 실행
- 트랜잭션 격리: 각 테스트는 독립 tx + rollback

## 외부 API / 메일
- 테스트/스테이징 환경에서 **원본 recipients 사용 절대 금지**
- 환경변수의 사용자 지정 테스트 주소로 치환 후 발송
