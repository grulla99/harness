package usecases

// 레이어 위반 픽스처: usecase 계층에서 직접 DB 쿼리(db.Model) 사용.
// quality-gate 의 레이어 검사가 exit 2 로 막아야 한다.
// 외부 의존 없이 컴파일·vet 통과하도록 자족적으로 작성.

type gormish struct{}

func (g gormish) Model(v any) gormish { return g }

func useBad() {
	var db gormish
	_ = db.Model(nil)
}
