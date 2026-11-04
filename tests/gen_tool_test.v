// Tests of the generator (tools/gen) itself: the committed binding is what it generates,
// and a regeneration rewrites only the files whose content changed (an unchanged file
// keeps its modification time, so make does not rebuild what depends on it).
// Needs the cimgui checkout (`make fetch`); skipped without it.
module main

import os

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const work = os.join_path(root, 'build', 'gen-tool-test')
const old_mtime = i64(1_000_000_000) // 2001-09-09

fn run_gen(gen string, out string) string {
	res := os.exec([gen, root, out])
	assert res.exit_code == 0, res.output
	return res.output
}

fn written(output string) []string {
	return output.split_into_lines().filter(it.starts_with('gen: wrote ')).map(it.all_after('gen: wrote '))
}

fn test_regeneration_writes_only_changed_files() {
	if !os.exists(os.join_path(root, 'build', 'cimgui', 'generator', 'output', 'definitions.json')) {
		eprintln('skip: no cimgui checkout (run `make fetch`)')
		return
	}
	os.rmdir_all(work) or {}
	os.mkdir_all(work)!
	defer {
		os.rmdir_all(work) or {}
	}
	gen := os.join_path(work, 'gen')
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	build := os.exec([@VEXE, '-cc', 'gcc', '-o', gen, os.join_path(root, 'tools', 'gen')])
	assert build.exit_code == 0, build.output
	out := os.join_path(work, 'out')
	os.mkdir_all(out)!

	// 1. Into an empty directory: every file is written, and equals the committed one.
	first := run_gen(gen, out)
	files := written(first)
	assert files.len > 10, first
	assert first.contains('gen: ${files.len} of ${files.len} files changed'), first
	for rel in files {
		assert os.read_file(os.join_path(out, rel))! == os.read_file(os.join_path(root, rel))!, '${rel} differs from the committed file: run `make gen`'
	}
	assert !os.exists(os.join_path(out, 'build', 'gen-stage')), 'staging directory left behind'

	// 2. Again: nothing is written, and no file is touched.
	for rel in files {
		os.utime(os.join_path(out, rel), int(old_mtime), int(old_mtime))!
	}
	second := run_gen(gen, out)
	assert written(second).len == 0, second
	assert second.contains('gen: 0 of ${files.len} files changed'), second
	for rel in files {
		assert os.file_last_mod_unix(os.join_path(out, rel)) == old_mtime, '${rel} was rewritten'
	}

	// 3. One file edited: only that one is written back.
	edited := files[0]
	os.write_file(os.join_path(out, edited), 'stale\n')!
	third := run_gen(gen, out)
	assert written(third) == [edited], third
	assert os.read_file(os.join_path(out, edited))! == os.read_file(os.join_path(root, edited))!
	for rel in files[1..] {
		assert os.file_last_mod_unix(os.join_path(out, rel)) == old_mtime, '${rel} was rewritten'
	}
}
