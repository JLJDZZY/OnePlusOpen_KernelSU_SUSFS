#!/system/bin/sh
# Sourced by AnyKernel3 after tools/ak3-core.sh.
#
# Build a patched copy of the active vendor_dlkm ext4 image, replacing only
# lib/modules/oplus_bsp_hybridswap_zram.ko. The image is 4 KiB larger than the
# current logical partition so AnyKernel3's flash_generic() takes its lptools
# dynamic-partition path instead of writing to the read-only live dm device.

oplus_vendor_dlkm_prepare() {
	local e2 loader debugfs e2fsck img module xattr log target
	local path file block size msize

	e2="$AKHOME/tools/e2fs-aarch64"
	loader="$e2/lib/ld-musl-aarch64.so.1"
	debugfs="$e2/bin/debugfs"
	e2fsck="$e2/bin/e2fsck"
	img="$AKHOME/vendor_dlkm.img"
	module="$AKHOME/tools/oplus_bsp_hybridswap_zram.ko"
	xattr="$AKHOME/tools/selinux-vendor-file.xattr"
	log="$AKHOME/oplus-vendor-dlkm.log"
	target=/lib/modules/oplus_bsp_hybridswap_zram.ko

	ui_print " " "OPlus Hybridswap ZRAM: preparing native lz4k_oplus module"

	for file in "$loader" "$debugfs" "$e2fsck" "$module" "$xattr"; do
		[ -f "$file" ] || abort "OPlus ZRAM: missing required file: $file"
	done
	chmod 0755 "$loader" "$debugfs" "$e2fsck" 2>/dev/null || abort "OPlus ZRAM: cannot make helper tools executable"

	msize=$(wc -c < "$module" | tr -d ' ')
	[ "$msize" -gt 0 ] && [ "$msize" -lt 1000000 ] || abort "OPlus ZRAM: unexpected module size: $msize"
	size=$(wc -c < "$xattr" | tr -d ' ')
	[ "$size" -eq 26 ] || abort "OPlus ZRAM: unexpected SELinux xattr size: $size"

	block=
	for path in /dev/block/mapper /dev/block/by-name /dev/block/bootdevice/by-name; do
		for file in vendor_dlkm vendor_dlkm$SLOT; do
			if [ -e "$path/$file" ]; then
				block="$path/$file"
				break 2
			fi
		done
	done
	[ -n "$block" ] || abort "OPlus ZRAM: vendor_dlkm block device not found"
	ui_print " " "OPlus ZRAM: reading $block"

	rm -f "$img" "$AKHOME/extracted-zram.ko"
	dd if="$block" of="$img" bs=1048576 2>/dev/null || abort "OPlus ZRAM: cannot dump vendor_dlkm"
	size=$(wc -c < "$img" | tr -d ' ')
	[ "$size" -gt 100000000 ] || abort "OPlus ZRAM: short vendor_dlkm image: $size bytes"

	: > "$log"
	LD_LIBRARY_PATH="$e2/lib" "$loader" "$debugfs" -R "stat $target" "$img" > "$log" 2>&1
	grep -q '^Inode:' "$log" || abort "OPlus ZRAM: stock module not found in vendor_dlkm"

	ui_print " " "OPlus ZRAM: replacing $target"
	LD_LIBRARY_PATH="$e2/lib" "$loader" "$debugfs" -w -R "rm $target" "$img" >> "$log" 2>&1 \
		|| abort "OPlus ZRAM: debugfs rm failed; see $log"
	LD_LIBRARY_PATH="$e2/lib" "$loader" "$debugfs" -w -R "write $module $target" "$img" >> "$log" 2>&1 \
		|| abort "OPlus ZRAM: debugfs write failed; see $log"
	LD_LIBRARY_PATH="$e2/lib" "$loader" "$debugfs" -w -R "set_inode_field $target mode 0100644" "$img" >> "$log" 2>&1 \
		|| abort "OPlus ZRAM: debugfs set mode failed; see $log"
	LD_LIBRARY_PATH="$e2/lib" "$loader" "$debugfs" -w -R "set_inode_field $target uid 0" "$img" >> "$log" 2>&1 \
		|| abort "OPlus ZRAM: debugfs set uid failed; see $log"
	LD_LIBRARY_PATH="$e2/lib" "$loader" "$debugfs" -w -R "set_inode_field $target gid 0" "$img" >> "$log" 2>&1 \
		|| abort "OPlus ZRAM: debugfs set gid failed; see $log"
	LD_LIBRARY_PATH="$e2/lib" "$loader" "$debugfs" -w -R "ea_set -f $xattr $target security.selinux" "$img" >> "$log" 2>&1 \
		|| abort "OPlus ZRAM: debugfs SELinux xattr restore failed; see $log"

	LD_LIBRARY_PATH="$e2/lib" "$loader" "$debugfs" -R "ea_list $target" "$img" >> "$log" 2>&1
	grep -q 'security.selinux (26)' "$log" || abort "OPlus ZRAM: SELinux xattr size verification failed"
	grep -q 'vendor_file' "$log" || abort "OPlus ZRAM: SELinux xattr label verification failed"

	LD_LIBRARY_PATH="$e2/lib" "$loader" "$debugfs" -R "dump $target $AKHOME/extracted-zram.ko" "$img" >> "$log" 2>&1 \
		|| abort "OPlus ZRAM: read-back dump failed; see $log"
	cmp -s "$module" "$AKHOME/extracted-zram.ko" || abort "OPlus ZRAM: read-back module checksum mismatch"
	rm -f "$AKHOME/extracted-zram.ko"

	LD_LIBRARY_PATH="$e2/lib" "$loader" "$e2fsck" -fn "$img" >> "$log" 2>&1 \
		|| abort "OPlus ZRAM: e2fsck rejected the patched image; see $log"

	# Make the image size differ by one 4 KiB block so AnyKernel3 uses
	# lptools create/replace (dynamic partition), never writes dm-14 directly.
	dd if=/dev/zero bs=4096 count=1 >> "$img" 2>/dev/null \
		|| abort "OPlus ZRAM: cannot append logical-partition size marker"
	size=$(wc -c < "$img" | tr -d ' ')

	ui_print " " "OPlus ZRAM: module verified; image ready ($size bytes)"
}
