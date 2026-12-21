// vtest build: linux && amd64

module amd64

import os

fn test_native_signed_division_of_lowest_i64_by_minus_one() {
	$if linux && amd64 {
		dir := os.join_path(os.vtmp_dir(), 'amd64_division_min_${os.getpid()}')
		os.mkdir_all(dir)!
		defer { os.rmdir_all(dir) or {} }
		path := os.join_path(dir, 'main.v')
		os.write_file(path, 'fn div(a i64, b i64) i64 {
	return a / b
}

fn mod(a i64, b i64) i64 {
	return a % b
}

fn main() {
	low := i64(-9223372036854775807) - 1
	println(div(7, -1))
	println(div(84, 7))
	println(mod(85, 7))
	println(mod(low, -1))
	println(div(low, -1))
}')!
		for flags in [[]string{}, ['-prod']] {
			result := os.exec([@VEXE, '-b', 'amd64', ...flags, 'run', path])
			assert result.exit_code == 0, result.output
			assert result.output.trim_space() == '-7\n12\n1\n0\n-9223372036854775808', result.output
		}
	}
}
