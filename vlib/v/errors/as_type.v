module errors

// as_type returns err as a value of type T if err holds T, or none otherwise.
// It is the generic form of `if err is T` for types implementing IError and
// mirrors Go's errors.AsType[T]. T can be a concrete error type or a pointer
// type such as &MyError.
pub fn as_type[T](err IError) ?T {
	if err is T {
		return err
	}
	return none
}
