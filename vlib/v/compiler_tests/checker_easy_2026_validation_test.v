import os
import v.tempname

struct EasyValidationCase {
	name     string
	source   string
	expected string
}

fn test_checker_easy_2026_validation_rejections() {
	root := os.join_path(os.vtmp_dir(), 'v_checker_easy_2026_${tempname.unique_token()}')
	os.mkdir(root) or { panic(err) }
	defer {
		os.rmdir_all(root) or {}
	}
	cases := [
		EasyValidationCase{
			name:     'negative_channel_cap'
			source:   'fn main() {
	c := chan int{cap: -1}
	println(c.cap)
}
'
			expected: 'channel cap can not be negative'
		}
		EasyValidationCase{
			name:     'channel_len_field'
			source:   'fn main() {
	c := chan int{len: 3}
	println(c.cap)
}
'
			expected: 'wrong field `len`, expecting `cap`'
		}
		EasyValidationCase{
			name:     'duplicate_label'
			source:   'fn main() {
	a: for {
		break a
	}
	a: for {
		break a
	}
	println(1)
}
'
			expected: 'label `a` is already defined'
		}
		EasyValidationCase{
			name:     'deprecated_number_message'
			source:   '@[deprecated: 5]
fn f() {}

fn main() {
	f()
}
'
			expected: '`@[deprecated]` message must be a string literal'
		}
		EasyValidationCase{
			name:     'fnptr_unknown_static_method'
			source:   'type FnPtr = fn (voidptr)

struct Aa {
	f FnPtr = FnPtr.nop
}

fn main() {
	a := Aa{}
	println(isnil(a.f))
}
'
			expected: '`FnPtr` has no property `nop`'
		}
		EasyValidationCase{
			name:     'map_as_map_key'
			source:   'fn main() {
	m := map[map[int]int]int{}
	println(m)
}
'
			expected: 'map key type `map[int]int` not supported'
		}
		EasyValidationCase{
			name:     'array_as_map_key'
			source:   'fn main() {
	mut m := map[[]int]int{}
	m[[1]] = 2
	println(m[[1]])
}
'
			expected: 'map key type `[]int` not supported'
		}
		EasyValidationCase{
			name:     'generic_undefined_ident'
			source:   'fn f[T](a T) T {
	return a + zz
}

fn main() {
	println(2)
}
'
			expected: 'undefined ident: `zz`'
		}
		EasyValidationCase{
			name:     'generic_shift_float'
			source:   'fn f[T](a T) T {
	return a << 1
}

fn main() {
	println(f(2.5))
}
'
			expected: 'invalid operation: shift on type `f64`'
		}
		EasyValidationCase{
			name:     'lambda_without_fn_type'
			source:   'fn main() {
	f := |x| x + 1
	println(f(1))
}
'
			expected: 'cannot infer the type of the lambda; a function type is required'
		}
	]
	for case in cases {
		dir := os.join_path(root, case.name)
		os.mkdir_all(dir) or { panic(err) }
		source := os.join_path(dir, 'main.v')
		os.write_file(source, case.source) or { panic(err) }
		result := os.exec([@VEXE, '-nocolor', '-b', 'c', '-o', os.join_path(dir, 'program'), source])
		assert result.exit_code != 0, '${case.name}: expected failure, got success\n${result.output}'
		assert result.output.contains(case.expected), '${case.name}: expected `${case.expected}` in\n${result.output}'
		assert !result.output.contains('C compilation failed'), '${case.name}: reached C compilation\n${result.output}'
	}
}
