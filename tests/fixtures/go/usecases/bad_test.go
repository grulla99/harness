package usecases

// _test.go 예외 픽스처: usecase 경로의 _test.go 에서 db.Model 을 써도
// fixture/검증용 직접 DB 셋업은 정상이므로 레이어 검사에서 제외되어야 한다.
// (2026-06-26 거짓양성 회귀 케이스)

import "testing"

func TestSetup(t *testing.T) {
	var db gormish
	_ = db.Model(nil)
}
