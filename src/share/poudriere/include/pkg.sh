# Copyright (c) 2010-2013 Baptiste Daroussin <bapt@FreeBSD.org>
# Copyright (c) 2012-2021 Bryan Drewery <bdrewery@FreeBSD.org>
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

pkg_get_originspec() {
	[ $# -eq 2 ] || eargs pkg_get_originspec var_return pkg
	local pgo_originspec_var="$1"
	local pkg="$2"
	local origin flavor subpkg

	pkg_get_origin origin "${pkg}" || return
	if have_ports_feature FLAVORS; then
		pkg_get_flavor flavor "${pkg}" || return
	else
		flavor=
	fi
	if have_ports_feature SUBPACKAGES; then
		pkg_get_subpkg subpkg "${pkg}" || return
	else
		subpkg=
	fi
	originspec_encode "${pgo_originspec_var}" "${origin}" "${flavor}" \
	    "${subpkg}"
}

pkg_get_origin() {
	[ $# -ge 2 ] || eargs pkg_get_origin var_return pkg [origin]
	local var_return="$1"
	local pkg="$2"
	local _origin="${3-}"
	local SHASH_VAR_PATH SHASH_VAR_PREFIX=

	get_pkg_cache_dir SHASH_VAR_PATH "${pkg}"
	case "${_origin}" in
	"")
		if ! shash_get 'pkg' 'origin' _origin; then
			_origin=$(injail "${PKG_BIN:?}" query -F \
			    "/packages/All/${pkg##*/}" "%o") || return
		fi
		;& # FALLTHROUGH
	*)
		shash_set 'pkg' 'origin' "${_origin}"
		;;
	esac
	case "${var_return}" in
	"") ;;
	-) echo "${_origin}" ;;
	*) setvar "${var_return}" "${_origin}" || return ;;
	esac
}

pkg_get_generic_list() {
	[ $# -eq 4 ] || eargs pkg_get_generic_list name flags mapfile_handle_var pkg
	local name="$1"
	local flags="$2"
	local _pggl_mapfile_var="$3"
	local _pkg="$4"
	local SHASH_VAR_PATH SHASH_VAR_PREFIX=
	local Tflag

	# If outputting the value to stdout then tee it on cache miss,
	# and shash_read it on cache hit.
	case "${_pggl_mapfile_var}" in
	-) Tflag=1 ;;
	*) unset Tflag ;;
	esac
	get_pkg_cache_dir SHASH_VAR_PATH "${_pkg}"
	if ! shash_exists 'pkg' "${name}"; then
		local -; set_pipefail
		local ret

		ret=0
		injail "${PKG_BIN:?}" query -F "/packages/All/${_pkg##*/}" \
		    "${flags}" | sort |
		    shash_write ${Tflag:+-T} 'pkg' "${name}" || ret="$?"
		if [ "${ret}" -ne 0 ]; then
			shash_unset 'pkg' "${name}"
			return "${ret}"
		fi
	else
		case "${_pggl_mapfile_var}" in
		-) shash_read 'pkg' "${name}" ;;
		esac
	fi
	case "${_pggl_mapfile_var}" in
	"") ;;
	-) : ;;
	*)
		shash_read_mapfile 'pkg' "${name}" "${_pggl_mapfile_var}"
		;;
	esac ||
	    err "${EX_SOFTWARE}" "pkg_get_generic_list: Failed to read cache" \
	        "just written name='${name}' pkg='${_pkg}'" \
		"SHASH_VAR_PATH='${SHASH_VAR_PATH}'" \
		"mapfile_handle_var='${_pggl_mapfile_var}'"
}

pkg_get_shlib_required_count() {
	[ $# -ge 2 ] || eargs pkg_get_shlib_required_count var_return pkg [count]
	local var_return="$1"
	local pkg="$2"
	local _count=$3
	local SHASH_VAR_PATH SHASH_VAR_PREFIX=

	get_pkg_cache_dir SHASH_VAR_PATH "${pkg}"
	case "${_count}" in
	"")
		if ! shash_get 'pkg' 'shlib_required_count' _count; then
			_count=$(injail "${PKG_BIN:?}" query -F \
			    "/packages/All/${pkg##*/}" "%#B") || return
		fi
		;& # FALLTHROUGH
	*)
		shash_set 'pkg' 'shlib_required_count' "${_count}"
		;;
	esac
	case "${var_return}" in
	"") ;;
	-) echo "${_count}" ;;
	*) setvar "${var_return}" "${_count}" || return ;;
	esac
}

pkg_get_shlib_requires() {
	[ $# -eq 2 ] || eargs pkg_get_shlib_requires mapfile_handle_var pkg

	pkg_get_generic_list 'shlib_requires' '%B' "$@"
}

pkg_get_shlib_provides() {
	[ $# -eq 2 ] || eargs pkg_get_shlib_provides mapfile_handle_var pkg

	pkg_get_generic_list 'shlib_provides' '%b' "$@"
}

pkg_get_annotations() {
	[ $# -eq 2 ] || eargs pkg_get_annotations mapfile_handle_var pkg

	pkg_get_generic_list 'annotations' '%At %Av' "$@"
}

pkg_get_annotation() {
	[ $# -eq 3 ] || eargs pkg_get_annotation var_return pkg key
	local pga_var_return="$1"
	local pkg="$2"
	local key="$3"
	local mapfile_handle fkey fvalue value

	pkg_get_annotations mapfile_handle "${pkg}" ||
	    err "${EX_SOFTWARE}" "pkg_get_annotation: Failed to lookup annotations for ${pkg}"
	value=
	while mapfile_read "${mapfile_handle}" fkey fvalue; do
		case "${fkey}" in
		"${key}")
			value="${fvalue}"
			break
			;;
		esac
	done
	mapfile_close "${mapfile_handle}" || :
	case "${pga_var_return}" in
	"") ;;
	-) echo "${value}" ;;
	*) setvar "${pga_var_return}" "${value}" || return ;;
	esac
}

pkg_get_flavor() {
	[ $# -eq 2 ] || eargs pkg_get_flavor var_return pkg
	local var_return="$1"
	local pkg="$2"

	pkg_get_annotation "${var_return}" "${pkg}" 'flavor'
}

pkg_get_subpkg() {
	[ $# -eq 2 ] || eargs pkg_get_subpkg var_return pkg
	local var_return="$1"
	local pkg="$2"

	pkg_get_annotation "${var_return}" "${pkg}" 'subpackage'
}
pkg_get_arch() {
	[ $# -ge 2 ] || eargs pkg_get_arch var_return pkg [arch]
	local var_return="$1"
	local pkg="$2"
	local _arch=$3
	local SHASH_VAR_PATH SHASH_VAR_PREFIX=

	get_pkg_cache_dir SHASH_VAR_PATH "${pkg}"
	case "${_arch}" in
	"")
		if ! shash_get 'pkg' 'arch' _arch; then
			_arch=$(injail "${PKG_BIN:?}" query -F \
			    "/packages/All/${pkg##*/}" "%q") || return
		fi
		;& # FALLTHROUGH
	*)
		shash_set 'pkg' 'arch' "${_arch}"
		;;
	esac
	case "${var_return}" in
	"") ;;
	-) echo "${_arch}" ;;
	*) setvar "${var_return}" "${_arch}" || return ;;
	esac
}

pkg_get_dep_origin_pkgnames() {
	local -; set -f
	[ $# -eq 3 ] || eargs pkg_get_dep_origin_pkgnames var_return_origins \
	    var_return_pkgnames pkg
	local var_return_origins="$1"
	local var_return_pkgnames="$2"
	local pkg="$3"
	local SHASH_VAR_PATH SHASH_VAR_PREFIX=
	local fetched_data compiled_dep_origins compiled_dep_pkgnames
	local origin pkgname
	local -

	compiled_dep_origins=
	compiled_dep_pkgnames=
	get_pkg_cache_dir SHASH_VAR_PATH "${pkg}"
	if ! shash_get 'pkg' 'deps' fetched_data; then
		fetched_data=$(set_pipefail; \
		    injail "${PKG_BIN:?}" query -F \
		    "/packages/All/${pkg##*/}" '%do %dn-%dv' |
		    tr '\n' ' ') || return
		shash_set 'pkg' 'deps' "${fetched_data}"
	fi
	case "${var_return_origins}${var_return_pkgnames}" in
	"") return 0 ;;
	esac
	# Split the data
	set -o noglob
	# shellcheck disable=SC2086
	set -- ${fetched_data}
	set +o noglob
	while [ $# -ne 0 ]; do
		origin="$1"
		pkgname="$2"
		case "${var_return_origins:+set}" in
		set)
			compiled_dep_origins="${compiled_dep_origins:+${compiled_dep_origins} }${origin}"
			;;
		esac
		case "${var_return_pkgnames:+set}" in
		set)
			compiled_dep_pkgnames="${compiled_dep_pkgnames:+${compiled_dep_pkgnames} }${pkgname}"
			;;
		esac
		shift 2
	done
	case "${var_return_origins}" in
	"") ;;
	-) echo "${compiled_dep_origins-}" ;;
	*)
		setvar "${var_return_origins}" "${compiled_dep_origins-}" ||
		    return
		;;
	esac
	case "${var_return_pkgnames}" in
	"") ;;
	-) echo "${compiled_dep_pkgnames-}" ;;
	*)
		setvar "${var_return_pkgnames}" "${compiled_dep_pkgnames-}" ||
		    return
		;;
	esac
}

pkg_get_options() {
	[ $# -eq 2 ] || eargs pkg_get_options var_return pkg
	local var_return="$1"
	local pkg="$2"
	local SHASH_VAR_PATH SHASH_VAR_PREFIX=
	local _compiled_options

	_compiled_options=
	get_pkg_cache_dir SHASH_VAR_PATH "${pkg}"
	if ! shash_get 'pkg' 'options2' _compiled_options; then
		local pgo_options

		_compiled_options=
		pgo_options="$({
			set_pipefail
			injail "${PKG_BIN:?}" query \
			    -F "/packages/All/${pkg##*/}" '%Ok %Ov' |
			    sort
			})" || return
		while mapfile_read_loop_redir key value; do
			case "${value}" in
			off|false) key="-${key}" ;;
			on|true) key="+${key}" ;;
			# no options
			*) break ;;
			esac
			_compiled_options="${_compiled_options:+${_compiled_options} }${key}"
		done <<-EOF
		${pgo_options}
		EOF
		shash_set 'pkg' 'options2' "${_compiled_options-}"
	fi
	case "${var_return}" in
	"") ;;
	-) echo "${_compiled_options-}" ;;
	*) setvar "${var_return}" "${_compiled_options-}" || return ;;
	esac
}

pkg_cache_data() {
	[ $# -eq 3 ] || eargs pkg_cache_data pkg origin flavor
	local pkg="$1"
	local origin="$2"
	local flavor="$3"
	local _ignored

	ensure_pkg_installed || return 0
	{
		pkg_get_options '' "${pkg}"
		pkg_get_origin '' "${pkg}" "${origin}"
		pkg_get_arch '' "${pkg}"
		pkg_get_annotations '' "${pkg}"
		pkg_get_dep_origin_pkgnames '' '' "${pkg}"
		pkg_get_shlib_required_count '' "${pkg}"
		pkg_get_shlib_requires '' "${pkg}"
		pkg_get_shlib_provides '' "${pkg}"
	} >/dev/null
}

pkg_cacher_queue() {
	[ $# -eq 3 ] || eargs pkg_cacher_queue origin pkgname flavor
	local encoded_data

	encode_args encoded_data "$@"

	echo "${encoded_data}" > ${MASTER_DATADIR:?}/pkg_cacher.pipe
}

pkg_cacher_main() {
	local pkg work pkgname origin flavor
	local IFS -

	set +e +u

	setup_traps pkg_cacher_cleanup

	mkfifo ${MASTER_DATADIR:?}/pkg_cacher.pipe
	exec 6<> ${MASTER_DATADIR:?}/pkg_cacher.pipe

	# Wait for packages to process.
	while :; do
		IFS= read -r work <&6
		decode_args_vars "${work}" \
			origin pkgname flavor
		pkg="${PACKAGES}/All/${pkgname}.${PKG_EXT}"
		if [ -f "${pkg}" ]; then
			pkg_cache_data "${pkg}" "${origin}" "${flavor}"
		fi
	done
}

pkg_cacher_cleanup() {
	local IFS; unset IFS;

	unlink ${MASTER_DATADIR:?}/pkg_cacher.pipe
}

get_cache_dir() {
	setvar "${1}" "${POUDRIERE_DATA:?}/cache/${MASTERNAME:?}"
}

# Return the cache dir for the given pkg
# @param var_return The variable to set the result in
# @param string pkg $PKGDIR/All/PKGNAME.PKG_EXT
get_pkg_cache_dir() {
	[ $# -ge 2 ] || eargs get_pkg_cache_dir var_return pkg [use_mtime]
	local var_return="$1"
	local pkg="$2"
	local use_mtime="${3:-1}"
	local pkg_file="${pkg##*/}"
	local pkg_dir
	local cache_dir
	local pkg_mtime=

	get_cache_dir cache_dir

	if [ ! -e "${pkg}" ] && [ ! -L "${pkg}" ]; then
		err "${EX_SOFTWARE}" "get_pkg_cache_dir: ${pkg} does not exist"
	fi

	if [ "${use_mtime}" -eq 1 ]; then
		pkg_mtime=$(stat -L -f %m "${pkg}")
	fi

	pkg_dir="${cache_dir:?}/${pkg_file:?}/${pkg_mtime}"

	if [ "${use_mtime}" -eq 1 ]; then
		[ -d "${pkg_dir}" ] || mkdir -p "${pkg_dir}"
	fi

	setvar "${var_return}" "${pkg_dir}"
}

clear_pkg_cache() {
	[ $# -eq 1 ] || eargs clear_pkg_cache pkg
	local pkg="$1"
	local pkg_cache_dir

	get_pkg_cache_dir pkg_cache_dir "${pkg}" 0

	rm -rf "${pkg_cache_dir}"
	# XXX: Need shash_unset with glob
}

# Deleted cached information for stale packages (manually removed)
delete_stale_pkg_cache() {
	local pkgname
	local cache_dir

	get_cache_dir cache_dir

	msg_verbose "Checking for stale cache files"

	[ -d "${cache_dir}" ] || return 0
	! dirempty "${cache_dir}" || return 0
	for pkg in ${cache_dir}/*; do
		pkg_file="${pkg##*/}"
		# If this package no longer exists in the PKGDIR, delete the cache.
		if [ ! -e "${PACKAGES}/All/${pkg_file}" ]; then
			clear_pkg_cache "${pkg}"
		fi
	done

	return 0
}

# If the user ran pkg-repo in the wrong directory we need to undo that.
delete_bad_pkg_repo_files() {
	local ext file

	for ext in "${PKG_EXT:?}" "txz"; do
		for file in \
		    meta \
		    digests \
		    filesite \
		    packagesite; do
			pkg="${PACKAGES:?}/All/${file}.${ext}"
			if [ ! -f "${pkg}" ]; then
				continue
			fi
			msg "Removing invalid pkg repo file: ${pkg}"
			unlink "${pkg}"
		done
	done
}

delete_all_pkgs() {
	[ $# -eq 1 ] || eargs delete_all_pkgs reason
	local reason="$1"
	local cache_dir

	get_cache_dir cache_dir
	msg_n "${reason}, cleaning all packages..."
	rm -rf ${PACKAGES:?}/* ${cache_dir}
	echo " done"
}

delete_pkg() {
	[ $# -eq 1 ] || eargs delete_pkg pkg
	local pkg="$1"

	clear_pkg_cache "${pkg}"

	# If ${pkg} is a symlink, delete the target as well
	if [ -L "${pkg}" ]; then
		unlink "$(realpath "${pkg}")"
	fi

	# Delete the package and the depsfile since this package is being deleted,
	# which will force it to be recreated
	unlink "${pkg}"
}

# Keep in sync with delete_pkg
delete_pkg_xargs() {
	[ $# -eq 2 ] || eargs delete_pkg listfile pkg
	local listfile="$1"
	local pkg="$2"
	local pkg_cache_dir

	get_pkg_cache_dir pkg_cache_dir "${pkg}" 0

	# Delete the package and the depsfile since this package is being deleted,
	# which will force it to be recreated
	{
		# If ${pkg} is a symlink, delete the target as well
		if [ -L "${pkg}" ]; then
			echo "$(realpath "${pkg}")"
		fi
		echo "${pkg}"
		echo "${pkg_cache_dir}"
	} >> "${listfile}"
	# XXX: May need clear_pkg_cache here if shash changes from file.
}

_pkg_version_expanded() {
	local -; set -f
	[ $# -eq 1 ] || eargs pkg_ver_expanded version
	local ver="$1"
	local epoch revision ver_sub IFS

	case "${ver}" in
	*,*)
		epoch="${ver##*,}"
		ver="${ver%,*}"
		;;
	*)
		epoch="0"
		;;
	esac
	case "${ver}" in
	*_*)
		revision="${ver##*_}"
		ver="${ver%_*}"
		;;
	*)
		revision="0"
		;;
	esac
	_gsub "${ver}" "[_.]" " " ver_sub
	set -o noglob
	# shellcheck disable=SC2086
	set -- ${ver_sub}
	set +o noglob

	printf "%02d" "${epoch}"
	while [ $# -gt 0 ]; do
		printf "%02d" "$1"
		shift
	done
	printf "%04d" "${revision}"
	printf "\n"
}

pkg_version() {
	if [ $# -ne 3 ] || [ "$1" != "-t" ]; then
		eargs pkg_version -t version1 version2
	fi
	shift
	local ver1="$1"
	local ver2="$2"
	local ver1_expanded ver2_expanded

	case "${ver1}${ver2}" in
	*[a-zA-Z+]*)
		local PKG_BIN PKG_VERSION

		if which -s pkg-static; then
			pkg-static version -t "${ver1}" "${ver2}"
			return
		fi
		msg_warn "pkg_version: Unable to parse without pkg: -t ${ver1} ${ver2}"
		echo "?"
		return 1
		;;
	esac

	ver1_expanded="$(_pkg_version_expanded "${ver1}")"
	ver2_expanded="$(_pkg_version_expanded "${ver2}")"
	if [ "${ver1_expanded}" -gt "${ver2_expanded}" ]; then
		echo ">"
	elif [ "${ver1_expanded}" -eq "${ver2_expanded}" ]; then
		echo "="
	else
		echo "<"
	fi
}

pkg_note_add() {
	[ $# -eq 3 ] || eargs pkg_note_add pkgname key value
	local pkgname="$1"
	local key="$2"
	local value="$3"
	local notes

	hash_set "pkgname-notes-${key}" "${pkgname}"  "${value}"
	hash_get pkgname-notes "${pkgname}" notes || notes=
	notes="${notes:+${notes} }${key}"
	hash_set pkgname-notes "${pkgname}" "${notes}"
}

pkg_notes_get() {
	[ $# -eq 2 ] || eargs pkg_notes_get pkgname PKGENV_var
	local _png_pkgname="$1"
	local _png_pkgenv_var="$2"
	local _png_notes _png_key _png_value _png_pkgenv

	hash_remove pkgname-notes "${_png_pkgname}" _png_notes || return 0
	getvar "${_png_pkgenv_var}" _png_pkgenv || _png_pkgenv=
	_png_pkgenv="${_png_pkgenv:+${_png_pkgenv} }'PKG_NOTES=${_png_notes}'"
	for _png_key in ${_png_notes}; do
		hash_remove "pkgname-notes-${_png_key}" "${_png_pkgname}" \
		    _png_value || _png_value=
		_png_pkgenv="${_png_pkgenv} 'PKG_NOTE_${_png_key}=${_png_value}'"
	done
	setvar "${_png_pkgenv_var}" "${_png_pkgenv}"
}

sign_pkg() {
	[ $# -eq 2 ] || eargs sign_pkg sigtype pkgfile
	local sigtype="$1"
	local pkgfile="$2"
	local repokeytype=$(repo_key_type)

	msg "Signing pkg bootstrap with method: ${sigtype}"
	case "${sigtype}" in
	"fingerprint")
		unlink "${pkgfile}.sig"
		sha256 -q "${pkgfile}" | ${SIGNING_COMMAND} > "${pkgfile}.sig"
		;;
	"pubkey")
		unlink "${pkgfile}.pubkeysig"
		case "${repokeytype}" in
		""|rsa)
			echo -n $(sha256 -q "${pkgfile}") | \
				openssl dgst -sha256 -sign "${PKG_REPO_SIGNING_KEY}" \
				-binary -out "${pkgfile}.pubkeysig"
			;;
		*)
			local repokeypath=$(repo_key_path)

			pkg key --sign -t "${repokeytype}" "${repokeypath}" < "${pkgfile}" \
			    > "${pkgfile}.pubkeysig"
			;;
		esac
		;;
	esac
}

# Extract key type from PKG_REPO_SIGNING_KEY.
repo_key_type() {
	local keyspec="${PKG_REPO_SIGNING_KEY}"

	case "${keyspec}" in
	rsa:*)
		# Strip an rsa: prefix to avoid new pkg features if we're just using
		# rsa.
		;;
	*:*)
		echo "${keyspec%%:*}"
		;;
	esac
}

# Extract key path from PKG_REPO_SIGNING_KEY.  It may be prefixed with an
# optional key type.
repo_key_path() {
	local keyspec="${PKG_REPO_SIGNING_KEY}"

	case "${keyspec}" in
	*:*)
		# Key is prefixed with a type, but we'll pass the type along to avoid
		# having to bake knowledge of valid types in multiple projects.
		echo "${keyspec#*:}"
		;;
	*)
		echo "${keyspec}"
		;;
	esac
}

# Save the ports tree git commit this build uses, and whether the checkout is
# modified, beside the packages: poudriere repo and pkgclean make the
# repository again when the ports tree may have moved on.  A line is empty when
# its value is not known, so that an earlier build's is not kept.
# Returns: errs if the file cannot be written
# Runs in: main process
# Changes: ${PACKAGES}/.portscommit
ports_commit_save() {
	[ "$#" -eq 0 ] || eargs ports_commit_save
	local top_git_hash top_unclean

	shash_get ports_metadata top_git_hash top_git_hash || :
	shash_get ports_metadata top_unclean top_unclean || :
	{
		echo "${top_git_hash?}"
		echo "${top_unclean?}"
	} > "${PACKAGES:?}/.portscommit" ||
	    err "${EX_IOERR:?}" "Failed to write ${PACKAGES:?}/.portscommit"
}

# Get what ports_commit_save saved.  unclean_var_return is set empty if the
# file does not hold a value for it.
# Returns: 1 if there is no file, or it does not hold a commit
ports_commit_load() {
	[ "$#" -eq 2 ] || eargs ports_commit_load hash_var_return \
	    unclean_var_return
	local pcl_hash_var_return="${1:?}"
	local pcl_unclean_var_return="${2:?}"
	local pcl_hash pcl_unclean

	readlines_file "${PACKAGES:?}/.portscommit" pcl_hash pcl_unclean ||
	    return 1
	case "${pcl_hash-}" in
	""|*[!0-9a-f]*) return 1 ;;
	esac
	# SHA-1 or SHA-256
	case "${#pcl_hash}" in
	40|64) ;;
	*) return 1 ;;
	esac
	case "${pcl_unclean-}" in
	yes|no|unknown) ;;
	*) pcl_unclean= ;;
	esac
	setvar "${pcl_hash_var_return:?}" "${pcl_hash:?}" || return
	setvar "${pcl_unclean_var_return:?}" "${pcl_unclean?}"
}

# Write the pkg-repo(8) meta file to dest.  It is the user-supplied
# PKG_REPO_META_FILE, if any, with the ports tree git commit that
# ports_commit_save saved appended in an 'extra' object.  pkg 2.8+ copies
# 'extra' into meta.conf, which clients store in
# /var/db/pkg/repos/<repo>/meta on pkg update.  Older pkg ignores it.  pkg
# merges duplicate keys so a user-supplied 'extra' object is kept.
# Returns 0 if dest was written and should be passed to pkg repo -m.
pkg_repo_meta_write() {
	[ "$#" -eq 2 ] || eargs pkg_repo_meta_write dest user_meta_file
	local dest="$1"
	local user_meta_file="$2"
	local have_meta top_git_hash top_unclean

	have_meta=0
	rm -f "${dest:?}"
	if [ -r "${user_meta_file:-/nonexistent}" ]; then
		cat "${user_meta_file:?}" > "${dest:?}" ||
		    err "${EX_IOERR}" "Failed to copy ${user_meta_file}"
		have_meta=1
	fi
	case "${NO_GIT:+set}" in
	"")
		if ports_commit_load top_git_hash top_unclean; then
			case "${have_meta}" in
			0)
				echo "version = 2;" > "${dest:?}" ||
				    err "${EX_IOERR:?}" "Failed to write ${dest:?}"
				# XXX: Temporary workaround.  pkg 2.10.0 makes
				# no file listing for a meta file that does not
				# name filesdb.  Remove this once pkg falls back
				# to its default names, as it does without -m.
				case "${PKG_REPO_LIST_FILES:?}" in
				yes)
					{
						echo "filesdb = \"files.db\";"
						echo "filesdb_archive = \"filesdb\";"
					} >> "${dest:?}" ||
					    err "${EX_IOERR:?}" "Failed to write ${dest:?}"
					;;
				esac
				have_meta=1
				;;
			esac
			{
				echo
				echo "extra {"
				echo "  ports_top_git_hash = \"${top_git_hash}\";"
				case "${top_unclean:+set}" in
				set)
					echo "  ports_top_checkout_unclean = \"${top_unclean}\";"
					;;
				esac
				echo "}"
			} >> "${dest:?}" ||
			    err "${EX_IOERR:?}" "Failed to write ${dest:?}"
		fi
		;;
	esac
	case "${have_meta}" in
	0) return 1 ;;
	esac
	chmod 0400 "${dest:?}" ||
	    err "${EX_IOERR:?}" "Failed to set the mode of ${dest:?}"
}

build_repo() {
	local origin pkg_repo_list_files hashcmd pkg_meta_mastermnt
	local pkg_meta PKG_EXT

	msg "Creating pkg repository"
	if ! PKG_EXT='*' package_dir_exists_and_has_packages; then
		msg "No packages present"
		return 0
	fi
	if [ ${DRY_RUN} -eq 1 ]; then
		return 0
	fi
	if [ "${PKG_HASH}" != "no" ]; then
		hashcmd="--hash --symlink"
		PKG_REPO_FLAGS="${PKG_REPO_FLAGS:+${PKG_REPO_FLAGS} }${hashcmd}"
	fi
	bset status "pkgrepo:"
	ensure_pkg_installed force_extract || \
	    err 1 "Unable to extract pkg."
	case "${PKG_REPO_LIST_FILES}" in
	yes)
		pkg_repo_list_files="--list-files"
		;;
	*)
		unset pkg_repo_list_files
		;;
	esac
	run_hook pkgrepo sign "${PACKAGES:?}" "${PKG_REPO_SIGNING_KEY}" \
	    "${PKG_REPO_FROM_HOST:-no}" "${PKG_REPO_META_FILE}"
	if pkg_repo_meta_write "${MASTERMNT:?}/tmp/pkgmeta" \
	    "${PKG_REPO_META_FILE-}"; then
		pkg_meta="-m /tmp/pkgmeta"
		pkg_meta_mastermnt="-m ${MASTERMNT:?}/tmp/pkgmeta"
	else
		pkg_meta=
		pkg_meta_mastermnt=
	fi

	remount_packages -o rw

	mkdir -p ${MASTERMNT}/tmp/packages
	if [ -n "${PKG_REPO_SIGNING_KEY}" ]; then
		local repokeyprefix=$(repo_key_type)
		local repokeypath=$(repo_key_path)
		# Avoid a ${type}: prefix for rsa keys.
		if [ -n "${repokeyprefix}" ]; then
			repokeyprefix="${repokeyprefix}:"
		fi
		msg "Signing repository with key: ${PKG_REPO_SIGNING_KEY}..."
		install -m 0400 "${repokeypath}" \
			"${MASTERMNT:?}/tmp/repo.key"
		injail ${PKG_BIN:?} repo \
			${PKG_REPO_FLAGS-} \
			${pkg_repo_list_files:+"${pkg_repo_list_files}"} \
			-o /tmp/packages \
			${pkg_meta} \
			/packages "${repokeyprefix}"/tmp/repo.key ||
		    err "$?" "Failed to sign pkg repository"
		unlink "${MASTERMNT:?}/tmp/repo.key"
	elif [ "${PKG_REPO_FROM_HOST:-no}" = "yes" ]; then
		case "${SIGNING_COMMAND:+set}" in
		set)
			msg "Signing repository with command: ${SIGNING_COMMAND}..."
			;;
		esac
		# Sometimes building repo from host is needed if
		# using SSH with DNSSEC as older hosts don't support
		# it.
		${MASTERMNT:?}${PKG_BIN:?} repo \
		    ${PKG_REPO_FLAGS-} \
		    ${pkg_repo_list_files:+"${pkg_repo_list_files}"} \
		    -o "${MASTERMNT:?}/tmp/packages" ${pkg_meta_mastermnt} \
		    "${MASTERMNT:?}/packages" \
		    ${SIGNING_COMMAND:+signing_command: ${SIGNING_COMMAND}} ||
		    err "$?" "Failed to sign pkg repository"
	else
		case "${SIGNING_COMMAND:+set}" in
		set)
			msg "Signing repository with command: ${SIGNING_COMMAND}..."
			;;
		esac
		JNETNAME="n" injail ${PKG_BIN:?} repo \
		    ${PKG_REPO_FLAGS-} \
		    ${pkg_repo_list_files:+"${pkg_repo_list_files}"} \
		    -o /tmp/packages ${pkg_meta} /packages \
		    ${SIGNING_COMMAND:+signing_command: ${SIGNING_COMMAND}} ||
		    err "$?" "Failed to sign pkg repository"
	fi
	cp "${MASTERMNT:?}"/tmp/packages/* "${PACKAGES:?}/"

	# Sign the ports-mgmt/pkg package for bootstrap
	if [ -e "${PACKAGES:?}/Latest/pkg.${PKG_EXT}" ]; then
		if [ -n "${SIGNING_COMMAND}" ]; then
			sign_pkg fingerprint "${PACKAGES:?}/Latest/pkg.${PKG_EXT}"
		elif [ -n "${PKG_REPO_SIGNING_KEY}" ]; then
			sign_pkg pubkey "${PACKAGES:?}/Latest/pkg.${PKG_EXT}"
		fi
	fi

	# Check for stale pkg-repo files.
	case "${PKG_EXT}" in
	txz) ;;
	*)
		local file

		for file in "${PACKAGES:?}/"*.txz; do
			case "${file:?}" in
			"${PACKAGES:?}/*.txz") break ;;
			esac
			msg "Removing obsolete pkg-repo file: ${file:?}"
			unlink "${file:?}"
		done
		;;
	esac

	remount_packages -o ro
}
