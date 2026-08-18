package notests

// 테스트 파일이 없는 형제 패키지. `go test ./...` 시 "[no test files]" 를 출력.
// mixedfail 의 실패와 같은 출력에 섞여도 실패가 삼켜지지 않아야 한다.

func N() int { return 0 }
