# Copyright (c) 2010-2013 Baptiste Daroussin <bapt@FreeBSD.org>
# Copyright (c) 2012-2014 Bryan Drewery <bdrewery@FreeBSD.org>
# All rights reserved.
# 
# Redistribution and use in source and binary forms, with or without
# modification, are permitted provided that the following conditions
# are met:
# 1. Redistributions of source code must retain the above copyright
#    notice, this list of conditions and the following disclaimer.
# 2. Redistributions in binary form must reproduce the above copyright
#    notice, this list of conditions and the following disclaimer in the
#    documentation and/or other materials provided with the distribution.
# 
# THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
# ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
# IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
# ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
# FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
# DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
# OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
# HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
# LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
# OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
# SUCH DAMAGE.

# Print mountpoint without the pool's altroot, to give to zfs: it puts the
# altroot in front again, but takes "/" as none.
# Returns: when zpool get fails, with errexit on, its status and nothing
#   printed; with errexit off, 0 and mountpoint whole.  It errs when
#   mountpoint is the altroot itself: zfs would need "/", and mount it over
#   the root when the pool is next imported without the altroot.
remove_altroot() {
	[ $# -eq 1 ] || eargs remove_altroot mountpoint
	local mountpoint altroot

	mountpoint="$1"
	altroot=
	case "${NO_ZFS:+set}" in
	set) ;;
	*)
		altroot="$(zpool get -Ho value altroot "${ZPOOL}")"
		;;
	esac
	case "${mountpoint:?}" in
	"${altroot%/}"|"${altroot%/}/")
		err 1 "${mountpoint:?} is the altroot of pool ${ZPOOL:?}: use a path below it"
		;;
	"${altroot%/}/"*)
		echo "/${mountpoint#"${altroot%/}/"}"
		;;
	*)
		echo "${mountpoint}"
		;;
	esac
}

# Make each dataset missing above fs, and do not mount it: it would be mounted
# where it inherits, and can hide a directory, such as /usr/local.
# Returns: zfs's status when it cannot make one.
zfs_create_parents_unmounted() {
	[ $# -eq 1 ] || eargs zfs_create_parents_unmounted fs
	local zcpu_parent="${1%/*}"

	case "${zcpu_parent:?}" in
	*/*) ;;
	*) return 0 ;;
	esac
	if ! zfs list -t filesystem "${zcpu_parent:?}" >/dev/null 2>&1; then
		zfs_create_parents_unmounted "${zcpu_parent:?}" || return
		# -p: another start may have made it by now.
		zfs create -p -o canmount=off "${zcpu_parent:?}"
	fi
}

# Create the filesystem for name at mnt: the ZFS dataset fs mounted there,
# or, with fs none or NO_ZFS set, a directory, which may be there already if
# it is empty.
# Returns: nonzero when _gsub_all or setvar fails; errs when it cannot
#   make the directory or dataset, or the directory is not empty.
# Runs in: main process
# Changes: makes mnt or the dataset, and each missing above that; it mounts
#   none above ZROOTFS, or above fs outside it.  Once it succeeds, sets
#   result_var_return, where given, to made_dir or made_dataset where it made
#   that, found where something was at mnt already, and missing where the
#   dataset was there and nothing was at mnt: zfs create -p succeeds and
#   changes nothing for a dataset that exists.
createfs() {
	[ $# -eq 3 ] || [ $# -eq 4 ] ||
	    eargs createfs name mnt fs '[result_var_return]'
	local cf_name="${1:?}"
	local cf_fs="${3?}"
	local cf_result_var_return="${4-}"
	local cf_mnt cf_result cf_top

	_gsub_all "${2:?}" "//" "/" cf_mnt || return

	case "${NO_ZFS:+set}" in
	set) cf_fs=none ;;
	esac

	case "${cf_fs?}" in
	""|"none")
		msg_n "Creating ${cf_name:?} fs at ${cf_mnt:?}..."
		if [ -d "${cf_mnt:?}" ]; then
			# If the directory is non-empty then we didn't create it.
			if ! dirempty "${cf_mnt:?}"; then
				echo " fail"
				err 1 "Directory not empty at ${cf_mnt:?}"
			fi
			cf_result=found
		elif mkdir -p "${cf_mnt:?}"; then
			cf_result=made_dir
		else
			echo " fail"
			err 1 "Failed to create directory ${cf_mnt:?}"
		fi
		echo " done"
		;;
	*)
		msg_n "Creating ${cf_name:?} fs at ${cf_mnt:?}..."
		if ! zfs list -t filesystem "${cf_fs:?}" >/dev/null 2>&1; then
			cf_result=made_dataset
		elif [ -e "${cf_mnt:?}" ] || [ -L "${cf_mnt:?}" ]; then
			cf_result=found
		else
			cf_result=missing
		fi
		# Mount the dataset at ZROOTFS: POUDRIERE_DATA can be in it.
		case "${cf_fs:?}" in
		"${ZPOOL-}${ZROOTFS-}/"*) cf_top="${ZPOOL:?}${ZROOTFS?}" ;;
		*) cf_top="${cf_fs:?}" ;;
		esac
		if ! zfs_create_parents_unmounted "${cf_top:?}" ||
		    ! zfs create -p \
			-o compression=on \
			-o atime=off \
			-o mountpoint="$(remove_altroot "${cf_mnt:?}")" \
			"${cf_fs:?}"; then
			echo " fail"
			err 1 "Failed to create FS ${cf_fs:?}"
		fi
		echo " done"
		# Must invalidate the zfs_getfs cache now in case of a
		# negative entry.
		cache_invalidate _zfs_getfs "${cf_mnt:?}"
		;;
	esac
	case "${cf_result_var_return:+set}" in
	set) setvar "${cf_result_var_return:?}" "${cf_result:?}" || return ;;
	esac
}

# Destroy what a failed create put at mnt, by createfs's result for it, and
# keep what was there before createfs ran.  fs is what createfs was given.
# No dataset is looked up by mnt, as another can have it as its mountpoint.
# Returns: nonzero where something it was to remove is left: for found, 1
#   when anything is left below mnt; for made_dataset, zfs destroy's status
#   where it fails, with mnt left; otherwise destroyfs's.
# Runs in: main process
# Changes: removes, by result: made_dataset, the dataset fs and then mnt;
#   made_dir and missing, mnt; found, only what is below mnt, which stays;
#   any other, such as empty where createfs did not succeed, nothing.
destroyfs_created() {
	[ $# -eq 4 ] || eargs destroyfs_created mnt type fs result
	# mnt may be empty only where result is.
	local dfc_mnt="${1?}"
	local dfc_type="${2:?}"
	local dfc_fs="${3?}"
	local dfc_result="${4?}"

	case "${dfc_result?}" in
	found)
		rm_rf_below "${dfc_mnt:?}"
		return
		;;
	made_dataset)
		zfs destroy -rf "${dfc_fs:?}" || return
		cache_invalidate _zfs_getfs "${dfc_mnt:?}"
		;;
	made_dir|missing) ;;
	*) return 0 ;;
	esac
	TMPFS_ALL=0 NO_ZFS=yes destroyfs "${dfc_mnt:?}" "${dfc_type:?}"
}

_do_cpdup() {
	[ $# -eq 4 ] || eargs _do_cpdup rflags cpignore src dst
	local rflags="$1"
	local cpignore="$2"
	local src="$3"
	local dst="$4"

	case "${ALLOW_CLONING_HOST:-no}" in
	no)
		case "${src}" in
		/) err 1 "Tried to cpdup /; src=${src} dst=${dst}" ;;
		esac
		;;
	esac
	case "${dst}" in
	/) err 1 "Tried to cpdup /; src=${src} dst=${dst}" ;;
	esac

	mkdir -p "${dst%/*}"
	cpdup -i0 ${rflags} ${cpignore} "${src}" "${dst}"
}

_do_clone() {
	local -; set -f
	[ $# -ge 3 ] || eargs _do_clone rflags args...
	local rflags="$1"
	shift
	local src dst common relative cpignore FLAG
	local OPTIND=1

	relative=0
	cpignore=""
	while getopts "rxX:" FLAG; do
		case "${FLAG}" in
			r) relative=1 ;;
			x) cpignore="-x" ;;
			X) cpignore="-X ${OPTARG}" ;;
			*) err 1 "_do_clone: Invalid flag" ;;
		esac
	done
	shift $((OPTIND-1))
	[ $# -eq 2 ] || eargs _do_clone rflags args...
	src="$1"
	dst="$2"

	case "${relative}" in
	1)
		local _relpath_common _relpath_common_dir1 _relpath_common_dir2

		_relpath_common "${src:?}" "${dst:?}" ||
		    err 1 "_do_clone: relpath_common '${src}' '${dst}'"
		common="${_relpath_common:?}"
		src="${_relpath_common_dir1:?}"
		dst="${_relpath_common_dir2:?}"
		case "${common}" in
		/)
			case "${ALLOW_CLONING_HOST:-no}" in
			no)
				case "${src}" in
				".") err 1 "Tried to cpdup /; common=${common} src=${src} dst=${dst}" ;;
				esac
				;;
			esac
			case "${dst}" in
			".") err 1 "Tried to cpdup /; common=${common} src=${src} dst=${dst}" ;;
			esac
			;;
		esac
		(
			cd "${common}" || err 1 "Cannot chdir ${common}"
			_do_cpdup "${rflags}" "${cpignore}" "${src}" "${dst}"
		)
		return
		;;
	esac

	_do_cpdup "${rflags}" "${cpignore}" "${src}" "${dst}"
}

do_clone() {
	[ $# -ge 2 ] || eargs do_clone '[-r]' '[-x | -X cpignore ]' src dst

	_do_clone "-o" "$@"
}

do_clone_del() {
	[ $# -ge 2 ] || eargs do_clone_del '[-r]' '[-x | -X cpignore ]' src dst

	# We used to do -f here to _force_ overwriting destination files,
	# but -V was intended to check before writing.
	# Both were removed because they are unnecessarily harsh and
	# expensive.
	_do_clone "-s0" "$@"
}

rollback_file() {
	[ $# -eq 3 ] || eargs rollback_file mnt snapshot var_return
	local mnt="$1"
	local snapshot="$2"
	local var_return="$3"

	setvar "${var_return}" "${mnt}/.poudriere-snap-${snapshot}"
}

rollbackfs() {
	[ $# -ge 2 ] || eargs rollbackfs name mnt [fs]
	local name=$1
	local mnt=$2
	local fs="${3-$(zfs_getfs ${mnt})}"
	local sfile tries

	case "${fs:+set}" in
	set)
		# ZFS has a race with rollback+snapshot.  If ran concurrently
		# it is possible that the rollback will "succeed" but the
		# dataset will be on the newly created snapshot.  Avoid this
		# by creating a file that we know won't be in the expected
		# snapshot and trying a few times before considering it a
		# failure.  https://www.illumos.org/issues/7600
		rollback_file "${mnt}" "${name}" sfile
		# The file should already exist from a markfs call.  If it
		# doesn't for some reason, make it here.  The reason
		# for markfs to create it is to avoid just hitting race that
		# this extra code is trying to avoid in the first place.
		if ! [ -f "${sfile}" ] && ! : > "${sfile}"; then
			# Cannot create our race check file, so just try
			# and assume it is OK.
			zfs rollback -r "${fs}@${name}" || \
			    err 1 "Unable to rollback ${fs}"
			: > "${sfile}" || :
			return
		fi
		tries=0
		while :; do
			# Success
			if zfs rollback -r "${fs}@${name}" && \
			    ! [ -f "${sfile}" ]; then
				break
			fi
			tries=$((tries + 1))
			if [ ${tries} -eq 20 ]; then
				unlink "${sfile}"
				err 1 "Timeout rolling back ${fs} to ${name}"
			fi
			sleep 1
		done
		# Need to create the file to note which snapshot we're in.
		: > "${sfile}"
		return
		;;
	esac

	do_clone_del -rx "${MASTERMNT:?}" "${mnt:?}"
}

# Print the host's mount table as one "device<TAB>path" line per mount, as
# mount(8) without -v lists it, so without MNT_IGNORE mounts.
# Parse the output into a consistent format that can handle spaces.
# libxo support would be nice but is not available in older FreBSD.
# mount -p is not a parseable format.
# XXX: It splits at the first " on " of mount(8)'s output, so a device name
# that holds " on " lands in the path.
# Returns: mount(8)'s status if it fails.
mount_table() {
	local -
	[ $# -eq 0 ] || eargs mount_table

	set_pipefail
	mount | sed -e 's, ([^(]*)$,,' -e 's, on ,'$'\t'','
}

findmounts() {
	local mnt="$1"
	local childonly="$2"

	mount_table |
	    awk -F$'\t' -v childonly="${childonly}" -v mnt="${mnt:?}" '\
	    { dev=$1; path=$2; } \
	    (path ~ mnt "/") || (!childonly && path == mnt) { \
		print dev " " path; \
	    } \
	    ' | sort -r -k 2 |
	    while mapfile_read_loop_redir dev pt; do
		case "${dev}" in
		# This does not belong in 'findmounts' but is not worth
		# moving out.
		/dev/md*)
			umount -n "${pt}" || \
			    umount -f "${pt}" || :
			mdconfig -d -u ${dev#/dev/md*}
			;;
		*)
			echo "${pt}"
			;;
		esac
	done
}

# Whether path is exactly a name in the host's mount table.
# The builtin compares getmntinfo(3) names with strcmp(3) and never looks the
# path up; this is its fallback under SH=/bin/sh. It gives the builtin's
# answer, including 2 when the table cannot be read.
# XXX: Where a name in the table holds " on ", a tab or a newline, mount(8)'s
# text cannot show it exactly, so the answer may differ.
# Returns: 1 if it is not, 2 if the table cannot be read.
# Expects: path in the form it was mounted on, with no links or "//".
if ! have_builtin is_mount_name; then
is_mount_name() {
	[ $# -eq 1 ] || eargs is_mount_name path
	local imn_path="${1?}"
	local imn_table

	imn_table="$(mount_table)" || return 2
	printf '%s\n' "${imn_table?}" |
	    awk -F$'\t' -v path="${imn_path?}" '
	    BEGIN { found = 1 }
	    $2 == path || (length($2) > length(path) + 4 &&
	    substr($2, length($2) - length(path) - 3) == " on " path) {
		found = 0
	    }
	    END { exit found }'
}
fi

umountfs() {
	[ $# -ge 1 ] || eargs umountfs mnt childonly
	local mnt="$1"
	local childonly="${2-}"
	local flags

	case "${childonly-}" in
	0|"") childonly=0 ;;
	*) childonly=1 ;;
	esac

	mnt=$(realpath -q "${mnt:?}" || echo "${mnt:?}")
	for flags in "-n" "-fv"; do
		if findmounts "${mnt:?}" "${childonly}" |
		    tr '\n' '\000' |
		    xargs -0 umount ${flags}; then
			break
		fi
	done
}

_zfs_getfs() {
	[ $# -eq 1 ] || eargs _zfs_getfs mnt
	local mnt="${1}"

	mntres=$(realpath -q "${mnt:?}" || echo "${mnt:?}")
	zfs list -rt filesystem -H -o name,mountpoint ${ZPOOL:?}${ZROOTFS:?} | \
	    awk -vmnt="${mntres:?}" '$2 == mnt {print $1}'
}

zfs_getfs() {
	[ $# -eq 1 ] || eargs zfs_getfs mnt
	local mnt="${1}"
	local value

	case "${NO_ZFS:+set}" in
	set) return 0 ;;
	esac
	case "${ZPOOL:+set}${ZROOTFS:+set}" in
	"") return 0 ;;
	esac

	cache_call value _zfs_getfs "${mnt}"
	case "${value:+set}" in
	set) echo "${value}" ;;
	esac
}

mnt_tmpfs() {
	[ $# -ge 2 ] || eargs mnt_tmpfs type dst
	local type="$1"
	local dst="$2"
	local limit size

	case ${type} in
		data)
			# Limit data to 2GiB
			limit=2
			;;

		*)
			limit=${TMPFS_LIMIT}
			;;
	esac

	size=
	case "${limit:+set}" in
	set) size="-o size=${limit}G" ;;
	esac

	mount -t tmpfs ${size} tmpfs "${dst:?}"
}

# Make to from from, as snap: a ZFS clone, or a copy with cpdup.
# Returns: 0. It errs, naming the step, when to cannot be removed, made,
#   cloned, mounted or filled.
# Runs in: the main process, from jail_start, where the err ends the run,
#   including poudriere jail -s which runs without errexit; a builder, from
#   start_builder, where it crashes the builder's package; a parallel_run
#   job, from start_builders with PROFILING=yes, where start_builders then
#   errs.
# Changes: removes to and makes it again.
clonefs() {
	[ $# -eq 3 ] || eargs clonefs from to snap
	local from=$1
	local to=$2
	local snap=$3
	local name zfs_to
	local fs mnt

	fs=$(zfs_getfs ${from})
	destroyfs "${to:?}" jail ||
	    err 1 "clonefs: Unable to remove ${to:?}"
	mkdir -p "${to:?}" || err 1 "clonefs: Unable to create ${to:?}"
	mnt=$(realpath "${to}")
	# When using TMPFS, there is no need to clone the originating FS from
	# a snapshot as the destination will be tmpfs. We do however need to
	# ensure the originating FS is rolled back to the expected snapshot.
	if [ -n "${fs}" -a ${TMPFS_ALL} -eq 1 ]; then
		rollbackfs "${snap}" "${from}" "${fs}"
		unset fs
	fi
	case "${fs:+set}" in
	set)
		name="${mnt##*/}"

		case "${name}" in
		"ref") zfs_to="${fs%/*}/${MASTERNAME}-${name}" ;;
		*) zfs_to="${fs}/${name}" ;;
		esac

		zfs clone -o mountpoint="$(remove_altroot "${mnt}")" \
			-o sync=disabled \
			-o atime=off \
			-o compression=off \
			"${fs}@${snap}" \
			"${zfs_to:?}" ||
		    err 1 "clonefs: Unable to clone ${fs:?}@${snap:?} to ${zfs_to:?}"
		# Must invalidate the zfs_getfs cache now in case of a
		# negative entry.
		cache_invalidate _zfs_getfs "${to}"
		# Insert this into the zfs_getfs cache.
		cache_set "${zfs_to}" _zfs_getfs "${to}"
		;;
	"")
		local cpignore

		cpignore=
		if [ "${TMPFS_ALL}" -eq 1 ]; then
			mnt_tmpfs all "${mnt:?}" ||
			    err 1 "clonefs: Unable to mount tmpfs on ${mnt:?}"
		fi
		case "${snap}" in
		"clean")
			local skippath skippaths common src dst
			local _relpath_common _relpath_common_dir1 \
			    _relpath_common_dir2

			_relpath_common "${from:?}" "${mnt:?}" ||
			    err 1 "_do_clone: relpath_common '${from}' '${mnt}'"
			common="${_relpath_common:?}"
			src="${_relpath_common_dir1:?}"
			dst="${_relpath_common_dir2:?}"

			cpignore="$(mktemp -t clone.cpignore)" ||
			    err 1 "clonefs: mktemp failed"
			skippaths="$(nullfs_paths)"
			skippaths="${skippaths} /proc"
			skippaths="${skippaths} /usr/src"
			skippaths="${skippaths} /usr/lib/debug"
			skippaths="${skippaths} /var/db/etcupdate"
			skippaths="${skippaths} /var/db/freebsd-update"
			{
				for skippath in ${skippaths}; do
					echo "${src}${skippath}"
				done
				echo ".cpignore"
			} > "${cpignore:?}"
			;;
		esac
		if ! do_clone -r ${cpignore:+-X "${cpignore}"} "${from:?}" "${mnt:?}"; then
			rm -f ${cpignore:+"${cpignore}"} || :
			err 1 "clonefs: Unable to copy ${from:?} to ${mnt:?}"
		fi
		case "${snap}" in
		"clean")
			rm -f "${cpignore:?}"
			echo "${DATADIR_NAME}" >> "${mnt:?}/.cpignore"
			;;
		esac
		;;
	esac
}

nullfs_paths() {
	[ $# -eq 0 ] || eargs nullfs_paths
	local nullpaths

	nullpaths="${NULLFS_PATHS}"
	case "${IMMUTABLE_BASE}" in
	"nullfs")
		# Need to keep /usr/src and /usr/ports on their own.
		nullpaths="${nullpaths} /usr/bin /usr/include /usr/lib"
		nullpaths="${nullpaths} /usr/lib32 /usr/libdata /usr/libexec"
		nullpaths="${nullpaths} /usr/obj /usr/sbin /boot /bin /lib"
		nullpaths="${nullpaths} /libexec"
		# Can only add /sbin if not using static ccache
		case "${CCACHE_STATIC_PREFIX}" in
		"") nullpaths="${nullpaths} /sbin" ;;
		esac
		;;
	esac
	echo "${nullpaths}" | tr ' ' '\n' | sort -u
}

destroyfs() {
	[ $# -eq 2 ] || eargs destroyfs mnt type
	local mnt="$1"
	local type="$2"
	local fs

	umountfs "${mnt:?}" 1
	if [ ${TMPFS_ALL} -eq 1 ]; then
		if [ -d "${mnt:?}" ]; then
			if ! umount -n "${mnt:?}" 2>/dev/null; then
				umount -f "${mnt:?}" 2>/dev/null || :
			fi
			# The directory should be empty but if it is not
			# then do not be fatal. There is leftover junk
			# from a previous build that was shadowed this run.
			rmdir "${mnt:?}" || :
		fi
	else
		case "${NO_ZFS:+set}" in
		set)  fs=none ;;
		"") fs="$(zfs_getfs "${mnt:?}")" ;;
		esac
		case "${fs-}" in
		""|"none")
			[ -d "${mnt:?}" ] || return 0
			rm -rfx "${mnt:?}" 2>/dev/null || :
			if [ -d "${mnt:?}" ]; then
				chflags -R 0 "${mnt:?}"
				rm -rfx "${mnt:?}"
			fi
			;;
		*)
			zfs destroy -rf "${fs:?}"
			rmdir "${mnt:?}" || :
			# Must invalidate the zfs_getfs cache.
			cache_invalidate _zfs_getfs "${mnt:?}"
			;;
		esac
	fi
}

# Remove everything below dir that is on dir's own filesystem; dir stays.
# Where something is left, clear the file flags below dir, such as schg,
# that stop the removal, and remove again: a tree with none set is walked
# once.  A missing dir, or one that is not a directory, has nothing to
# remove; dir/ follows a link at dir, as rm -rf dir/* does.
# Returns: 1 when anything is left below dir.
# Expects: nothing is mounted below dir: find does not enter a mount, but
#   chflags reaches the root of one.
rm_rf_below() {
	[ $# -eq 1 ] || eargs rm_rf_below dir
	local rrb_dir="${1:?}"

	[ -d "${rrb_dir:?}" ] || return 0
	# Not rm: a glob misses dotfiles, and rm -x empties a mount it is given.
	# -delete warns of what it cannot remove but still exits 0.
	find -x "${rrb_dir:?}/" -mindepth 1 -delete 2>/dev/null || :
	if dirempty "${rrb_dir:?}"; then
		return 0
	fi
	# -h: a link's target may be outside dir.
	find -x "${rrb_dir:?}/" -mindepth 1 -exec chflags -h 0 {} + || :
	find -x "${rrb_dir:?}/" -mindepth 1 -delete || :
	dirempty "${rrb_dir:?}"
}
