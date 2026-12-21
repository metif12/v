// vtest build: linux && amd64

module amd64

import os

fn test_native_enum_explicit_u32_high_value_comparison_and_match() {
	$if linux && amd64 {
		dir := os.join_path(os.vtmp_dir(), 'amd64_enum_u32_${os.getpid()}')
		os.mkdir_all(dir)!
		defer { os.rmdir_all(dir) or {} }
		path := os.join_path(dir, 'main.v')
		os.write_file(path, "enum Flag as u32 {
	low = 1
	top = 0x8000_0000
}

fn name(f Flag) string {
	return match f {
		.low { 'low' }
		.top { 'top' }
	}
}

fn main() {
	f := Flag.top
	println(f == .top)
	println(f != .top)
	println(Flag.low == .low)
	println(name(f))
}")!
		for flags in [[]string{}, ['-prod']] {
			result := os.exec([@VEXE, '-b', 'amd64', ...flags, 'run', path])
			assert result.exit_code == 0, result.output
			assert result.output.trim_space() == 'true\nfalse\ntrue\ntop', result.output
		}
	}
}
