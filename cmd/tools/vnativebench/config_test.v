module vnativebench

fn test_parse_backend_c() {
	backend := parse_backend('c:gcc:o2')!
	assert backend.name == 'c-gcc-o2'
	assert backend.spec == 'c:gcc:o2'
	assert backend.vflags == ['-b', 'c', '-cc', 'gcc', '-cflags', '-O2']
}

fn test_parse_backend_default_c() {
	backend := parse_backend('c')!
	assert backend.name == 'c'
	assert backend.vflags == ['-b', 'c']
}

fn test_parse_backend_c_profile_without_compiler() {
	backend := parse_backend('c:prod')!
	assert backend.name == 'c-prod'
	assert backend.vflags == ['-b', 'c', '-prod']
}

fn test_parse_backend_native() {
	backend := parse_backend('amd64:prod')!
	assert backend.name == 'amd64-prod'
	assert backend.vflags == ['-b', 'amd64', '-prod']
}

fn test_parse_backend_rejects_unknown() {
	mut failed := false
	_ := parse_backend('nope') or {
		failed = true
		Backend{}
	}
	assert failed
}

fn test_parse_backend_rejects_unknown_profile() {
	mut failed := false
	_ := parse_backend('c:gcc:fast') or {
		failed = true
		Backend{}
	}
	assert failed
}

fn test_c_backend_is_always_supported() {
	supported, reason := backend_supported('c:gcc')
	assert supported
	assert reason == ''
}

fn test_workload_arg() {
	workload := Workload{
		name:  'demo'
		file:  'workloads/demo.v'
		small: '1'
		large: '9'
	}
	assert workload_arg(workload, 'small') == '1'
	assert workload_arg(workload, 'large') == '9'
	assert workload_arg(workload, '3') == '3'
}

fn test_parse_backend_wasm() {
	backend := parse_backend('wasm:prod')!
	assert backend.name == 'wasm-prod'
	assert backend.runtime == .wasm
	assert backend.output_suffix == '.wasm'
	assert backend.vflags == ['-b', 'wasm', '-prod']
}

fn test_parse_backend_js() {
	backend := parse_backend('js')!
	assert backend.name == 'js'
	assert backend.runtime == .node
	assert backend.output_suffix == '.js'
	assert backend.vflags == ['-b', 'js']
}

fn test_parse_backend_fastc() {
	backend := parse_backend('fastc:prod')!
	assert backend.name == 'fastc-prod'
	assert backend.runtime == .executable
	assert backend.output_suffix == exe_suffix()
}

fn test_run_args_per_runtime() {
	assert run_args('v', 'app.exe', .executable, '1') == ['app.exe', '1']
	assert run_args('v', 'app.wasm', .wasm, '1') == ['v', 'wasm', 'app.wasm', '1']
	assert run_args('v', 'app.js', .node, '1') == ['node', 'app.js', '1']
}
