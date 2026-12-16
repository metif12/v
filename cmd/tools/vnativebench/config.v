module vnativebench

import json2
import os

// Options holds the parsed command line of vnativebench.
pub struct Options {
pub mut:
	suite      string
	manifest   string
	backends   string
	baseline   string
	runs       int
	warmup     int
	size       string
	metrics    string
	json       string
	md         string
	v          string
	seed       u64
	resamples  int
	timeout_ms int
	keep       bool
	list       bool
	verbose    bool
	filters    []string
}

// BackendRuntime says how a compiled artifact is executed.
pub enum BackendRuntime {
	executable // run the binary directly
	wasm       // run through `v wasm <file>`
	node       // run through `node <file>`
}

// Backend is one compilation target: a display name, the V flags that select
// it, how its output runs and the suffix of that output.
pub struct Backend {
pub:
	name          string
	spec          string
	vflags        []string
	runtime       BackendRuntime = .executable
	output_suffix string
}

// Workload is one entry of the manifest.
pub struct Workload {
pub:
	name  string
	file  string
	small string = '1'
	large string = '5'
}

// Manifest lists the workloads of a suite.
pub struct Manifest {
pub:
	workloads []Workload
}

const known_profiles = ['prod', 'debug', 'o2', 'o3']

struct ProfileFlags {
	suffix string
	flags  []string
}

// profile_flags translates one profile token into a name suffix and compiler
// flags.
fn profile_flags(profile string, spec string) !ProfileFlags {
	return match profile {
		'' { ProfileFlags{} }
		'prod' { ProfileFlags{ suffix: '-prod', flags: ['-prod'] } }
		'debug' { ProfileFlags{ suffix: '-debug' } }
		'o2' { ProfileFlags{ suffix: '-o2', flags: ['-cflags', '-O2'] } }
		'o3' { ProfileFlags{ suffix: '-o3', flags: ['-cflags', '-O3'] } }
		else { return error('unknown profile `${profile}` in `${spec}`') }
	}
}

// parse_backend turns a backend spec such as `c:gcc:o2`, `fastc:prod`,
// `wasm:prod` or `amd64` into a name, V compiler flags, a runtime and the
// output suffix.
pub fn parse_backend(spec string) !Backend {
	parts := spec.split(':')
	if parts.len == 0 || parts[0] == '' {
		return error('empty backend spec')
	}
	base := parts[0]
	match base {
		'c' {
			mut flags := ['-b', 'c']
			mut name := 'c'
			mut first_profile := 1
			if parts.len > 1 && parts[1] != '' && parts[1] !in known_profiles {
				flags << '-cc'
				flags << parts[1]
				name += '-${parts[1]}'
				first_profile = 2
			}
			for profile in parts[first_profile..] {
				parsed := profile_flags(profile, spec)!
				name += parsed.suffix
				flags << parsed.flags
			}
			return Backend{
				name:          name
				spec:          spec
				vflags:        flags
				output_suffix: exe_suffix()
			}
		}
		'fastc', 'amd64', 'arm64' {
			mut flags := ['-b', base]
			mut name := base
			for profile in parts[1..] {
				parsed := profile_flags(profile, spec)!
				name += parsed.suffix
				flags << parsed.flags
			}
			return Backend{
				name:          name
				spec:          spec
				vflags:        flags
				output_suffix: exe_suffix()
			}
		}
		'wasm' {
			mut flags := ['-b', 'wasm']
			mut name := 'wasm'
			for profile in parts[1..] {
				parsed := profile_flags(profile, spec)!
				name += parsed.suffix
				flags << parsed.flags
			}
			return Backend{
				name:          name
				spec:          spec
				vflags:        flags
				runtime:       .wasm
				output_suffix: '.wasm'
			}
		}
		'js' {
			mut flags := ['-b', 'js']
			mut name := 'js'
			for profile in parts[1..] {
				parsed := profile_flags(profile, spec)!
				name += parsed.suffix
				flags << parsed.flags
			}
			return Backend{
				name:          name
				spec:          spec
				vflags:        flags
				runtime:       .node
				output_suffix: '.js'
			}
		}
		else {
			return error('unknown backend `${base}`; use c, fastc, amd64, arm64, wasm or js')
		}
	}
}

// backend_supported reports whether the host can build and run the backend,
// with a reason when it cannot.
pub fn backend_supported(spec string) (bool, string) {
	base := spec.split(':')[0]
	match base {
		'c', 'fastc', 'wasm' {
			return true, ''
		}
		'js' {
			_ := os.find_abs_path_of_executable('node') or {
				return false, 'node is not on PATH'
			}
			return true, ''
		}
		'amd64' {
			$if linux {
				$if amd64 {
					return true, ''
				}
			}
			return false, 'the amd64 backend requires a Linux amd64 host'
		}
		'arm64' {
			$if arm64 {
				$if linux {
					return true, ''
				}
				$if macos {
					return true, ''
				}
			}
			return false, 'the arm64 backend requires an arm64 Linux or macOS host'
		}
		else {
			return false, 'unknown backend `${base}`'
		}
	}
}

// default_backend_specs returns a small matrix for the host: the C backend in
// production mode, plus the native backend when it can run here.
pub fn default_backend_specs() []string {
	mut specs := ['c:prod']
	$if linux {
		$if amd64 {
			specs << 'amd64:prod'
		}
	}
	$if arm64 {
		$if linux {
			specs << 'arm64:prod'
		}
		$if macos {
			specs << 'arm64:prod'
		}
	}
	return specs
}

// read_manifest loads and validates a manifest file.
pub fn read_manifest(path string) !Manifest {
	if !os.exists(path) {
		return error('manifest not found: ${path}')
	}
	text := os.read_file(path)!
	manifest := json2.decode[Manifest](text) or {
		return error('invalid manifest `${path}`: ${err}')
	}
	if manifest.workloads.len == 0 {
		return error('manifest `${path}` has no workloads')
	}
	return manifest
}

// workload_arg resolves the size argument for a workload. `size` is either
// `small`, `large` or a literal integer.
pub fn workload_arg(workload Workload, size string) string {
	return match size {
		'small' { workload.small }
		'large' { workload.large }
		else { size }
	}
}
