module container

import archive.tar
import browser.fs
import compress.gzip
import os

// LayerExtractOptions bounds OCI layer extraction.
pub struct LayerExtractOptions {
pub:
	max_total_size      u64 = 256 * 1024 * 1024
	max_compressed_size u64 = 64 * 1024 * 1024
	max_entries         int = 10000
}

// LayerReader applies a tar layer to a MemoryFileSystem and understands OCI
// whiteout entries.
struct LayerReader {
mut:
	vfs          &fs.MemoryFileSystem = unsafe { nil }
	current_path string
	current_data []u8
	total_size   u64
	entries      int
	max_size     u64
	max_entries  int
	err          string
}

fn (mut r LayerReader) dir_block(mut read tar.Read, _ u64) {
	if r.err != '' {
		read.stop_early = true
		return
	}
	path := fs.clean_path(read.get_path())
	if path == '' {
		return
	}
	r.vfs.mkdir_all(path) or {
		r.err = err.msg()
		read.stop_early = true
	}
}

fn (mut r LayerReader) file_block(mut read tar.Read, _ u64) {
	if r.err != '' {
		read.stop_early = true
		return
	}
	r.entries++
	if r.entries > r.max_entries {
		r.err = 'container: layer has more than ${r.max_entries} entries'
		read.stop_early = true
		return
	}
	path := fs.clean_path(read.get_path())
	if path == '' {
		return
	}
	name := path.all_after_last('/')
	dir := path.all_before_last('/')
	if name == '.wh..wh..opq' {
		r.vfs.remove_dir_all(dir) or {}
		return
	}
	if name.starts_with('.wh.') {
		target := if dir == '' { name[4..] } else { '${dir}/${name[4..]}' }
		r.vfs.remove(target) or {}
		return
	}
	r.current_path = path
	r.current_data = []u8{}
}

fn (mut r LayerReader) data_block(mut read tar.Read, data []u8, pending int) {
	if r.err != '' {
		read.stop_early = true
		return
	}
	if r.current_path == '' {
		return
	}
	r.total_size += u64(data.len)
	if r.total_size > r.max_size {
		r.err = 'container: layer exceeds ${r.max_size} bytes'
		read.stop_early = true
		return
	}
	r.current_data << data
	if pending == 0 {
		r.vfs.write(r.current_path, r.current_data) or {
			r.err = err.msg()
			read.stop_early = true
			return
		}
		r.current_path = ''
		r.current_data = []u8{}
	}
}

fn (mut r LayerReader) other_block(mut read tar.Read, _ string) {
	// Links, devices, and FIFOs are intentionally skipped. A browser VFS has
	// no privilege model for them.
	_ = read
}

// read_bounded_blob reads a layer blob without allocating more than `limit` bytes.
fn read_bounded_blob(path string, limit u64) ![]u8 {
	mut f := os.open(path)!
	defer {
		f.close()
	}
	size := os.file_size(path)
	if size >= 0 {
		if u64(size) > limit {
			return error('container: compressed layer blob exceeds ${limit} bytes')
		}
		mut data := []u8{len: int(size)}
		mut total := 0
		for total < data.len {
			n := f.read(mut data[total..])!
			if n <= 0 {
				return error('container: short read of layer blob')
			}
			total += n
		}
		return data
	}
	mut data := []u8{}
	mut chunk := []u8{len: 64 * 1024}
	for {
		n := f.read(mut chunk)!
		if n <= 0 {
			break
		}
		if u64(data.len + n) > limit {
			return error('container: compressed layer blob exceeds ${limit} bytes')
		}
		data << chunk[..n]
	}
	return data
}

// extract_oci_rootfs applies every layer of an OCI image to an in-memory VFS.
// Layers are applied in manifest order; gzip and raw tar layers are supported.
// Compressed blobs and gzip output are bounded before extraction, and
// max_total_size and max_entries apply cumulatively across all layers.
pub fn extract_oci_rootfs(layout OciLayout, options LayerExtractOptions) !&fs.MemoryFileSystem {
	mut vfs := fs.new_memory()
	mut total_size := u64(0)
	mut total_entries := 0
	max_total := options.max_total_size
	max_int_limit := u64(max_i32)
	compressed_limit := if options.max_compressed_size < max_int_limit {
		options.max_compressed_size
	} else {
		max_int_limit
	}
	for layer in layout.manifest.layers {
		remaining := if max_total > total_size { max_total - total_size } else { 0 }
		if remaining == 0 {
			return error('container: layers exceed ${max_total} bytes')
		}
		blob := read_bounded_blob(blob_path(layout.root, layer.digest)!, compressed_limit)!
		blocks := if blob.len >= 2 && blob[0] == 0x1f && blob[1] == 0x8b {
			decompress_limit := if remaining < max_int_limit {
				int(remaining)
			} else {
				int(max_int_limit)
			}
			gzip.decompress_bounded(blob, decompress_limit)!
		} else {
			if u64(blob.len) > remaining {
				return error('container: layer exceeds ${max_total} bytes')
			}
			blob
		}
		mut reader := &LayerReader{
			vfs:         vfs
			total_size:  total_size
			entries:     total_entries
			max_size:    max_total
			max_entries: options.max_entries
		}
		mut untar := tar.new_untar(reader)
		_ = untar.read_all_blocks(blocks)!
		if reader.err != '' {
			return error(reader.err)
		}
		total_size = reader.total_size
		total_entries = reader.entries
	}
	return vfs
}

// extract_oci_layout reads an OCI layout from disk and extracts its rootfs.
pub fn extract_oci_layout(root string, options LayerExtractOptions) !&fs.MemoryFileSystem {
	layout := read_oci_layout(root)!
	return extract_oci_rootfs(layout, options)
}
