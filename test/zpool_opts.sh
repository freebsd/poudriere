set -e
. ./common.sh
set +e

# Option handling for poudriere image -Z.
. "${SCRIPTPREFIX:?}/image_zfs.sh"

# Single pairs, both flags
{
	ZFS_POOL_OPTS=
	assert_true zpool_opts_add "-o ashift=12"
	assert "-o ashift=12" "${ZFS_POOL_OPTS}"
	assert_true zpool_opts_add "-O recordsize=1m"
	assert "-o ashift=12 -O recordsize=1m" "${ZFS_POOL_OPTS}"
}

# Several pairs in one argument, odd whitespace
{
	ZFS_POOL_OPTS=
	assert_true zpool_opts_add "  -o ashift=12	-O compression=zstd  "
	assert "-o ashift=12 -O compression=zstd" "${ZFS_POOL_OPTS}"
}

# Feature flags, user properties, paths and lists
{
	ZFS_POOL_OPTS=
	assert_true zpool_opts_add "-o feature@zstd_compress=enabled"
	assert_true zpool_opts_add "-O org.freebsd:swap=on"
	assert_true zpool_opts_add "-o cachefile=/boot/zfs/zpool.cache"
	assert_true zpool_opts_add "-o compatibility=openzfs-2.1-freebsd,grub2"
	assert "-o feature@zstd_compress=enabled -O org.freebsd:swap=on -o cachefile=/boot/zfs/zpool.cache -o compatibility=openzfs-2.1-freebsd,grub2" \
	    "${ZFS_POOL_OPTS}"
}

# Same key with -o and -O is two different properties
{
	ZFS_POOL_OPTS=
	assert_true zpool_opts_add "-o comment=a -O comment=b"
	assert "-o comment=a -O comment=b" "${ZFS_POOL_OPTS}"
}

# Bad input
{
	ZFS_POOL_OPTS=
	for bad in \
	    "" \
	    "   " \
	    "ashift=12" \
	    "-o" \
	    "-o ashift=12 -O" \
	    "-x ashift=12" \
	    "-oashift=12" \
	    "--o ashift=12" \
	    "-o ashift" \
	    "-o =12" \
	    "-o ashift=" \
	    "-o Ashift=12" \
	    "-o 1ashift=12" \
	    "-o ashift=1*" \
	    "-o ashift=1?" \
	    "-o ashift=\$(id)" \
	    "-o ashift=12;id" \
	    "-o comment='x'" \
	    "-o ashift=12 recordsize=1m" \
	    ; do
		assert_false catch_err zpool_opts_add "${bad}"
		assert_case "*-Z:*" "${CAUGHT_ERR_MSG}" "input: '${bad}'"
		assert "" "${ZFS_POOL_OPTS}" "input: '${bad}'"
	done
}

# Duplicate keys are rejected, across and within arguments
{
	ZFS_POOL_OPTS=
	assert_true zpool_opts_add "-o ashift=12"
	assert_false catch_err zpool_opts_add "-o ashift=9"
	assert_case "*given more than once*" "${CAUGHT_ERR_MSG}"
	assert_false catch_err zpool_opts_add "-O atime=on -O atime=off"
	assert_case "*given more than once*" "${CAUGHT_ERR_MSG}"
	assert "-o ashift=12" "${ZFS_POOL_OPTS}"
}

# Prefix of another key is not a duplicate
{
	ZFS_POOL_OPTS=
	assert_true zpool_opts_add "-O atime=off -O relatime=on"
	assert "-O atime=off -O relatime=on" "${ZFS_POOL_OPTS}"
}

# Wrong argument count
{
	assert_false catch_err zpool_opts_add
	assert_false catch_err zpool_opts_add "-o a=b" "-o c=d"
	assert_false catch_err zpool_opts_check
	assert_false catch_err zpool_create_opts -O
}

# -Z is only accepted for image types that create a pool
{
	ZFS_POOL_OPTS=
	for type in zfs zrawdisk iso usb rawdisk tar firmware dump zsnapshot; do
		assert_true zpool_opts_check "${type}"
	done
	ZFS_POOL_OPTS="-o ashift=12"
	assert_true zpool_opts_check zfs
	assert_true zpool_opts_check zrawdisk
	for type in hybridiso iso usb rawdisk rawfirmware tar firmware dump \
	    zsnapshot none; do
		assert_false catch_err zpool_opts_check "${type}"
		assert_case "*-Z is only valid with*" "${CAUGHT_ERR_MSG}" \
		    "type: ${type}"
	done
}

# Merging with defaults
{
	ZFS_POOL_OPTS=
	assert_out 0 "" zpool_create_opts
	assert_out 0 '-O compression=on -O atime=off$' \
	    zpool_create_opts -O compression=on -O atime=off

	ZFS_POOL_OPTS="-o ashift=12"
	assert_out 0 '-O compression=on -O atime=off -o ashift=12$' \
	    zpool_create_opts -O compression=on -O atime=off
	assert_out 0 '-o ashift=12$' zpool_create_opts

	# A -Z value replaces the default with the same flag and key
	ZFS_POOL_OPTS="-O compression=zstd -o compatibility=openzfs-2.1-freebsd"
	assert_out 0 '-O mountpoint=none -O atime=off -O compression=zstd -o compatibility=openzfs-2.1-freebsd$' \
	    zpool_create_opts -O mountpoint=none -O compression=lz4 \
	    -O atime=off -o compatibility=off

	# Only an exact flag and key match replaces a default
	ZFS_POOL_OPTS="-o atime=on -O relatime=on"
	assert_out 0 '-O atime=off -o atime=on -O relatime=on$' \
	    zpool_create_opts -O atime=off
}


# The main use case: -t zfs defaults plus -C, with -Z '-o ashift=12'
{
	ZFS_POOL_OPTS=
	assert_true zpool_opts_add "-o ashift=12"
	assert_out 0 '-O mountpoint=/zroot -O canmount=noauto -O checksum=on -O compression=on -O atime=off -o compatibility=openzfs-2.1-freebsd -o ashift=12$' \
	    zpool_create_opts \
	    -O mountpoint=/zroot \
	    -O canmount=noauto \
	    -O checksum=on \
	    -O compression=on \
	    -O atime=off \
	    -o compatibility=openzfs-2.1-freebsd
}
