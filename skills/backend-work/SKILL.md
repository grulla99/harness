---
name: backend-work
description: 백엔드 (Go, API, DB) 작업 시 개인 공통 체크리스트. 회사 플러그인의 백엔드 가이드와 함께 동작
---

# Backend Work — 개인 공통 매뉴얼 (목차)

> 회사 stack 별 가이드(사내 플러그인의 go-backend-guidelines 류)는 **함께** 사용한다.
> 본 스킬은 개인 cross-cutting 항목.

## 개인 원칙 (요약)
1. **에러 wrap 필수**: `fmt.Errorf("도메인 컨텍스트: %w", err)`
2. **트랜잭션 경계 명시**: usecase 레이어에서 시작/종료, repository 는 받기만
2-1. **DB 쿼리는 repository 에만**: usecase/controller 에서 `tx.Table/Raw/Model/Joins` 등
   직접 쿼리 금지 (`tx.Unscoped().Model` 체인 포함). raw 든 GORM 빌더든 동일. quality-gate hook 자동 검사
3. **변수명 풀어쓰기**: `tx, db, id, err` 외 축약 금지 (auto-memory 규약)
4. **soft delete only** (회사 레포 규약): `deleted_at + deleted_user_id`. hard delete 금지
5. **테스트는 실제 DB**: mock 금지 (auto-memory 규약)
6. **AutoMigrate/DDL 사전 승인**: bypass 모드라도 사용자 확인 필수
7. **테스트 메일/외부 send API**: 원본 recipients 절대 사용 금지, 사용자 지정 테스트 주소로 치환

## 챕터 인덱스
| 챕터 | 언제 | 내용 |
|------|------|------|
| `chapters/01-error-handling.md` | 새 함수/외부 호출 작성 | 에러 wrap & 로깅 |
| `chapters/02-db-and-tx.md` | DB 작업, 트랜잭션 | GORM 패턴, soft delete |

## 자주 빠지는 함정
- 외부 API 호출 후 `if err != nil { return err }` 그대로 → 컨텍스트 손실
- 트랜잭션을 repository 안에서 시작 → 호출자가 묶지 못함
- migration을 코드 변경과 같이 푸시 → 롤백 어려움. 분리 PR.
- 도메인 용어 흔들림 → 프로젝트에서 확정한 워딩으로 통일 (동의어 새로 만들지 말 것)
