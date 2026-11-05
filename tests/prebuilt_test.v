// Tests of scripts/prebuilt.sh install and of native.mk with a fake package, in a
// temporary copy of the files the source fingerprint hashes: build/prebuilt.txt (the
// stamp) says "the prebuilt package is installed" only while the libraries in build/
// are the package's, so that libraries built from other sources never pass as it.
// (Windows: the release workflow installs the package there; this test needs a POSIX
// sh with POSIX paths.)
module main

import crypto.sha256
import os

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))

// Pkg is a temporary checkout with a fake package of its platform.
struct Pkg {
	dir  string // the checkout
	url  string // the directory with the package and SHA256SUMS
	plat string
	libs []string
}

// run runs scripts/prebuilt.sh in the checkout with the environment `env` ('' unsets).
fn (p Pkg) run(env map[string]string, args ...string) os.Result {
	for k in ['VIMGUI_PREBUILT', 'VIMGUI_PREBUILT_URL'] {
		os.unsetenv(k)
	}
	for k, v in env {
		os.setenv(k, v, true)
	}
	mut cmd := ['sh', os.join_path(p.dir, 'scripts', 'prebuilt.sh')]
	cmd << args
	res := os.exec(cmd)
	for k in ['VIMGUI_PREBUILT', 'VIMGUI_PREBUILT_URL'] {
		os.unsetenv(k)
	}
	return res
}

// install runs `prebuilt.sh install` with the package directory as VIMGUI_PREBUILT_URL.
fn (p Pkg) install(prebuilt string) os.Result {
	mut env := {
		'VIMGUI_PREBUILT_URL': p.url
	}
	if prebuilt != '' {
		env['VIMGUI_PREBUILT'] = prebuilt
	}
	return p.run(env, 'install')
}

fn (p Pkg) stamp() string {
	return os.read_file(os.join_path(p.dir, 'build', 'prebuilt.txt')) or { '' }
}

fn (p Pkg) lib(name string) string {
	return os.read_file(os.join_path(p.dir, 'build', name)) or { '' }
}

// installed reports whether anything of the package is in build/: a library, include/
// or licenses/.
fn (p Pkg) installed() bool {
	build := os.join_path(p.dir, 'build')
	return p.libs.any(os.exists(os.join_path(build, it)))
		|| os.exists(os.join_path(build, 'include')) || os.exists(os.join_path(build, 'licenses'))
}

// new_pkg copies the fingerprinted files into a temporary directory and packs a fake
// package for them; none when this platform has no packages.
fn new_pkg(name string) ?Pkg {
	dir := os.join_path(os.vtmp_dir(), 'vimgui_prebuilt_test_${os.getpid()}_${name}')
	os.rmdir_all(dir) or {}
	os.mkdir_all(os.join_path(dir, 'scripts')) or { panic(err) }
	for f in ['v.mod', 'Makefile', 'native.mk', 'scripts/prebuilt.sh', 'scripts/fetch_cimgui.sh',
		'scripts/fetch_cimplot.sh', 'scripts/fetch_deps.sh'] {
		os.cp(os.join_path(root, f), os.join_path(dir, f)) or { panic(err) }
	}
	os.cp_all(os.join_path(root, 'c'), os.join_path(dir, 'c'), true) or { panic(err) }
	mut p := Pkg{
		dir: dir
		url: os.join_path(dir, 'dist')
	}
	plat := p.run({}, 'platform').output.trim_space()
	if plat == '' {
		return none
	}
	ver := p.run({}, 'version').output.trim_space()
	fp := p.run({}, 'fingerprint').output.trim_space()
	assert fp.len == 64, fp
	libs := if plat.starts_with('linux') {
		['libvimgui.a', 'libvimplot.a']
	} else {
		['libvimgui.a', 'libvimplot.a', 'libglfw3.a', 'libfreetype.a']
	}
	pname := 'vimgui-${ver}-${plat}'
	stage := os.join_path(dir, 'stage', pname)
	for d in ['include', 'licenses'] {
		os.mkdir_all(os.join_path(stage, d)) or { panic(err) }
	}
	for l in libs {
		os.write_file(os.join_path(stage, l), 'package ${l}\n') or { panic(err) }
	}
	os.write_file(os.join_path(stage, 'include', 'cimgui.h'), '// package\n') or { panic(err) }
	os.write_file(os.join_path(stage, 'licenses', 'v-imgui.txt'), 'MIT\n') or { panic(err) }
	os.write_file(os.join_path(stage, 'manifest.txt'), 'name=vimgui\nversion=${ver}\nplatform=${plat}\nfingerprint=${fp}\ncompiler=test\n') or {
		panic(err)
	}
	os.mkdir_all(p.url) or { panic(err) }
	tgz := os.join_path(p.url, '${pname}.tar.gz')
	res := os.exec(['sh', '-c', 'cd "$1" && tar -cf - "$2" | gzip > "$3"', 'sh',
		os.join_path(dir, 'stage'), pname, tgz])
	assert res.exit_code == 0, res.output
	sum := sha256.sum(os.read_bytes(tgz) or { panic(err) }).hex()
	os.write_file(os.join_path(p.url, 'SHA256SUMS'), '${sum}  ${pname}.tar.gz\n') or {
		panic(err)
	}
	return Pkg{
		...p
		plat: plat
		libs: libs
	}
}

fn test_the_stamp_follows_the_libraries() {
	$if windows {
		return
	}
	p := new_pkg('stamp') or { return }
	defer {
		os.rmdir_all(p.dir) or {}
	}
	// installed: the stamp holds the manifest and the libraries' SHA-256
	mut r := p.install('')
	assert r.exit_code == 0, r.output
	assert r.output.contains('installed the prebuilt libraries')
	assert p.lib('libvimgui.a') == 'package libvimgui.a\n'
	assert p.stamp().contains('platform=${p.plat}\n')
	for l in p.libs {
		assert p.stamp().contains('installed_sha256_${l}=${sha256.sum(p.lib(l).bytes()).hex()}\n')
	}
	// installed already: nothing is fetched
	r = p.install('')
	assert r.exit_code == 0 && r.output == '', r.output

	// a source build replaced a library (it failed halfway: build/obj, the stamp kept):
	// the stamp no longer fits, and goes with the rest of the package; the library of
	// the other build stays
	os.mkdir_all(os.join_path(p.dir, 'build', 'obj')) or { panic(err) }
	os.write_file(os.join_path(p.dir, 'build', 'libvimgui.a'), 'foreign\n') or { panic(err) }
	r = p.install('')
	assert r.exit_code == 1, r.output
	assert p.stamp() == ''
	assert p.lib('libvimgui.a') == 'foreign\n'
	assert p.lib('libvimplot.a') == ''
	assert !os.exists(os.join_path(p.dir, 'build', 'include'))
	assert !os.exists(os.join_path(p.dir, 'build', 'licenses'))
	// VIMGUI_PREBUILT=1 installs the package again
	r = p.install('1')
	assert r.exit_code == 0, r.output
	assert p.lib('libvimgui.a') == 'package libvimgui.a\n' && p.stamp() != ''

	os.rmdir_all(os.join_path(p.dir, 'build', 'obj')) or { panic(err) }

	// another checkout's sources: no stamp, and the package installed for the old
	// sources goes, so that if the source build that follows fails (or with
	// VIMGUI_PREBUILT=1, which fails at once) V finds no library to link against the
	// changed c/ headers
	cfg := os.join_path(p.dir, 'c', 'vimgui_config.h')
	orig := os.read_file(cfg) or { panic(err) }
	os.write_file(cfg, orig + '// a local change\n') or { panic(err) }
	r = p.install('')
	assert r.exit_code == 1
	assert r.output.contains('built from other native sources than this checkout'), r.output
	assert p.stamp() == '' && !p.installed()
	os.write_file(cfg, orig) or { panic(err) }
	r = p.install('1')
	assert r.exit_code == 0 && p.stamp() != '' && p.installed(), r.output
	os.write_file(cfg, orig + '// a local change\n') or { panic(err) }
	r = p.install('1')
	assert r.exit_code == 1, r.output
	assert p.stamp() == '' && !p.installed()
	os.write_file(cfg, orig) or { panic(err) }
	r = p.install('1')
	assert r.exit_code == 0 && p.stamp() != '', r.output

	// VIMGUI_PREBUILT=0: a source build follows, so the stamp and the package go
	r = p.install('0')
	assert r.exit_code == 1 && p.stamp() == '' && !p.installed(), r.output
	// and without a stamp nothing in build/ is removed: libraries of a source build stay
	os.write_file(os.join_path(p.dir, 'build', 'libvimgui.a'), 'source\n') or { panic(err) }
	os.mkdir_all(os.join_path(p.dir, 'build', 'include')) or { panic(err) }
	r = p.install('0')
	assert r.exit_code == 1, r.output
	assert p.lib('libvimgui.a') == 'source\n'
	assert os.is_dir(os.join_path(p.dir, 'build', 'include'))
}

fn test_a_source_build_removes_the_stamp_first() {
	$if windows {
		return
	}
	p := new_pkg('native') or { return }
	defer {
		os.rmdir_all(p.dir) or {}
	}
	r := p.install('1')
	assert r.exit_code == 0, r.output
	// `make native` (dry run): the stamp is removed before anything is compiled
	res := os.exec(['make', '-C', p.dir, '-n', 'native'])
	lines := res.output.split_into_lines()
	unstamp := lines.index('rm -f build/prebuilt.txt')
	first_compile := lines.index(lines.filter(it.contains(' -c '))[0] or { '' })
	assert unstamp >= 0 && first_compile > unstamp, res.output
	// and `make unstamp` removes it
	assert os.exec(['make', '-C', p.dir, '-s', 'unstamp']).exit_code == 0
	assert p.stamp() == ''
}

// `make clean` removes everything `prebuilt.sh install` put into build/ (the libraries,
// include/, licenses/ and the stamp), so that the next `make` starts afresh, and keeps
// the source checkouts and build/vmodules.
fn test_make_clean_removes_the_installed_package() {
	$if windows {
		return
	}
	p := new_pkg('clean') or { return }
	defer {
		os.rmdir_all(p.dir) or {}
	}
	build := os.join_path(p.dir, 'build')
	keep := ['.deps-fetched', 'cimgui', 'cimplot', 'freetype', 'glfw', 'vmodules']
	for d in ['cimgui', 'cimplot', 'freetype', 'glfw', 'vmodules'] {
		os.mkdir_all(os.join_path(build, d)) or { panic(err) }
	}
	for f in ['cimgui/.fetched', 'cimplot/.fetched', '.deps-fetched'] {
		os.write_file(os.join_path(build, f), '') or { panic(err) }
	}
	r := p.install('1')
	assert r.exit_code == 0, r.output
	assert os.is_file(os.join_path(build, 'licenses', 'v-imgui.txt'))
	assert os.is_file(os.join_path(build, 'include', 'cimgui.h'))
	// and what an interrupted install, `prebuilt.sh package` and fingerprint leave behind
	os.mkdir_all(os.join_path(build, 'prebuilt-download')) or { panic(err) }
	os.write_file(os.join_path(build, 'prebuilt.txt.tmp'), '') or { panic(err) }
	os.mkdir_all(os.join_path(build, 'package', 'vimgui-0.0.0-x')) or { panic(err) }
	os.write_file(os.join_path(build, 'fingerprint.12345'), '') or { panic(err) }
	mut before := os.ls(build) or { panic(err) }
	before.sort()
	assert before != keep

	res := os.exec(['make', '-C', p.dir, '-s', 'clean'])
	assert res.exit_code == 0, res.output
	mut after := os.ls(build) or { panic(err) }
	after.sort()
	assert after == keep, 'make clean left ${after}'
	assert os.is_file(os.join_path(build, 'cimgui', '.fetched'))
	assert os.is_file(os.join_path(build, 'cimplot', '.fetched'))
}
