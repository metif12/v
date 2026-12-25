module errors

struct CustomError {
	code int
}

fn (e CustomError) msg() string {
	return 'custom error ${e.code}'
}

fn (e CustomError) code() int {
	return e.code
}

struct OtherError {
	text string
}

fn (e OtherError) msg() string {
	return e.text
}

fn (e OtherError) code() int {
	return 0
}

fn test_as_type_extracts_matching_error() {
	err := IError(CustomError{ code: 42 })
	got := as_type[CustomError](err) or {
		assert false, 'expected CustomError'
		return
	}
	assert got.code == 42
	if _ := as_type[OtherError](err) {
		assert false, 'unexpected OtherError'
	}
}

fn test_as_type_pointer_and_plain_error() {
	err := IError(&OtherError{ text: 'nope' })
	got := as_type[&OtherError](err) or {
		assert false, 'expected &OtherError'
		return
	}
	assert got.text == 'nope'
	if _ := as_type[CustomError](err) {
		assert false, 'unexpected CustomError'
	}
	plain := IError(error('plain'))
	if _ := as_type[CustomError](plain) {
		assert false, 'unexpected CustomError for plain error'
	}
}
