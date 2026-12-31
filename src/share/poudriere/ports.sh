#!/bin/sh
# 
# Copyright (c) 2011-2013 Baptiste Daroussin <bapt@FreeBSD.org>
# Copyright (c) 2012-2013 Bryan Drewery <bdrewery@FreeBSD.org>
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

. ${SCRIPTPREFIX}/common.sh

METHOD_DEF=git+https

# test if there is any args
usage() {
	cat << EOF
poudriere ports [parameters] [options]

Parameters:
    -c            -- Create a ports tree.
    -d            -- Delete a ports tree.
    -l            -- List all available ports trees.
    -u            -- Update a ports tree.

Options:
    -U url        -- URL where to fetch the ports tree from.
    -B branch     -- Which branch to use for the http, ftp, git, or svn methods.
    -D            -- Do a full git clone without --depth (default: --depth=1)
    -F            -- When used with -c, only create the needed filesystems
                     (for ZFS) and directories, but do not populate them.
    -M path       -- The path to the source of a ports tree.
    -f filesystem -- The name of the filesystem to create for the ports tree.
                     If 'none' then do not create the filesystem.  The default
                     is: 'poudriere/ports/default'.
    -k            -- When used with -d, only unregister the ports tree without
                     removing the files.
    -m method     -- When used with -c, specify the method used to create the
                     ports tree. Can be one of:
		       'null', 'portsnap',
		       'http', 'ftp',
		       'tar=<path>',
		       'url=<url>',
		       '{git,svn}{,+http,+https,+file,+ssh}' (e.g., 'git+https').
                     The default is '${METHOD_DEF}'.
    -n            -- When used with -l, only print the name of the ports tree
    -p name       -- Specifies the name of the ports tree to work on.  The
                     default is 'default'.
    -q            -- When used with -l, remove the header in the list view.
    -v            -- Show more verbose output.
    -y            -- Do not prompt for confirmation when deleting a ports tree.
EOF
	exit ${EX_USAGE}
}

FAKE=0
NAMEONLY=0
QUIET=0
KEEP=0
CREATED_FS=0
GIT_DEPTH=--depth=1
COMMAND=

set_command() {
	[ -z "${COMMAND}" ] || usage
	COMMAND="$1"
}

ports_from_tarball() {
	local URL portspath strip

	case "${METHOD}" in
		ftp|http)
			# Check that the defaults have been changed
			echo ${FREEBSD_HOST} | egrep -E "(_PROTO_|_CHANGE_THIS_)" > /dev/null
			if [ $? -eq 0 ]; then
				msg "FREEBSD_HOST from config invalid; defaulting to https://download.FreeBSD.org"
				FREEBSD_HOST="https://download.FreeBSD.org"
			fi
			case "$(echo "${FREEBSD_HOST}" | tr '[:upper:]' '[:lower:]')" in
				*download.freebsd.org) URL="${FREEBSD_HOST}/development/tarballs" ;;
				*) URL="${FREEBSD_HOST}/pub/FreeBSD/development/tarballs" ;;
			esac
			case "${BRANCH}" in
				[2-9][0-9]*[qQ][1-4]) TARBALL="ports_$(echo ${BRANCH} | tr q Q).tar.xz" ;;
				main) TARBALL=ports_main.tar.xz ;;
				*) err ${EX_USAGE} "-b branch: must be either YYYY[qQ]n or main" ;;
			esac
			;;
		url=*)
			URL="${METHOD##url=}"
			[ -n "${URL}" ] || err ${EX_USAGE} "Must use format -m url=https://example.org"
			TARBALL=ports.txz
			;;
		tar=*)
			TARBALL="${METHOD##tar=}"
			[ -n "${TARBALL}" ] || err ${EX_USAGE} "Must use format -m tar=/path/to/tarball.tar"
			[ -r "${TARBALL}" ] || err 1 "Cannot read file ${TARBALL}"
			;;
	esac

	if [ -n "${URL}" ]; then
		msg "Fetching ${URL}/${TARBALL} ..."
		fetch_file "${PTMNT}/${TARBALL}" "${URL}/${TARBALL}"
		echo " done"
		TARBALL="${PTMNT:?}/${TARBALL}"
  	fi

	# Ensure that the given tarball actually contains a Ports collection
	portspath="$(tar -tf "${TARBALL}" -q '*UIDs' 2>/dev/null)"
	[ $? -eq 0 ] || err 1 "${TARBALL} doesn't seem to contain a Ports tree, please verify."

	# The tarball could contain any number of leading path elements. For example:
	# (1) With -m url=..., the ports.txz distset usually has a leading 'usr/ports' (2 leading path elements)
	# (2) With -m http, ports_<branch>.tar.xz usually has a leading 'ports/' (1 leading path element)
	# (3) `tar -C /usr/ports -cf ports.tar .` has 0 leading path elements.
	# Any manually created ports directory may have more.
	strip="$(echo ${portspath} | awk -F'/' '{print NF-1}')"

	msg "Extracting ${TARBALL} ..."
	if [ "${portspath#./}" == "${portspath}" ]; then
  		# probably case (1) or (2)
		portspath="$(dirname "${portspath}")"
		tar -C "${PTMNT}" -xpf "${TARBALL}" --strip-components "${strip}" "${portspath}" || \
			err 1 "failed to extract ${TARBALL}"
	else
  		# UIDs file is at the root of the tarball, so this is case (3)
		tar -C "${PTMNT}" -xpf "${TARBALL}" || \
			err 1 "failed to extract ${TARBALL}"
  	fi
	echo " done"

	msg "Cleaning up..."
	[ -n "${URL}" ] && rm -f "${TARBALL}"
	echo " done"
}

while getopts "B:cDFuU:dklp:qf:nM:m:vy" FLAG; do
	case "${FLAG}" in
		B)
			BRANCH="${OPTARG}"
			;;
		c)
			set_command create
			;;
		D)
			GIT_DEPTH=""
			;;
		F)
			FAKE=1
			;;
		u)
			set_command update
			;;
		U)
			SOURCES_URL=${OPTARG}
			;;
		n)
			NAMEONLY=1
			;;
		p)
			PTNAME=${OPTARG}
			;;
		d)
			set_command delete
			;;
		k)
			KEEP=1
			;;
		l)
			set_command list
			;;
		q)
			QUIET=1
			;;
		f)
			PTFS=${OPTARG}
			;;
		M)
			PTMNT=${OPTARG}
			;;
		m)
			METHOD=${OPTARG}
			;;
		v)
			VERBOSE=$((VERBOSE + 1))
			;;
		y)
			YES=1
			;;
		*)
			usage
		;;
	esac
done

encode_args saved_argv "$@"
shift $((OPTIND-1))
post_getopts

[ ${FAKE} -eq 0 ] && METHOD="${METHOD:-${METHOD_DEF}}"
PTNAME=${PTNAME:-default}

[ "${METHOD}" = "none" ] && METHOD=null

# Handle common (jail+ports) git/svn methods and then fallback to
# methods only supported by jail.
if ! svn_git_checkout_method "${SOURCES_URL}" "${METHOD}" \
    "${SVN_HOST}/ports" "${GIT_PORTSURL}" \
    METHOD SVN_FULLURL GIT_FULLURL; then
	if [ -n "${SOURCES_URL}" ]; then
		usage
	fi
	case "${METHOD}" in
	portsnap) ;;
	null) ;;
	http) ;;
	ftp) ;;
	tar=*) ;;
	url=*) ;;
	*)
		if [ ${FAKE} -eq 0 ]; then
			msg_error "Unknown method ${METHOD}"
			usage
		fi
		;;
	esac
fi

case "${METHOD}" in
svn*) : ${BRANCH:=head} ;;
git*) ;;
http) ;;
ftp) ;;
*)
	[ -n "${BRANCH}" ] && \
	    err 1 "Branch (-B) only supported for the following methods (-m): SVN, git, http, ftp."
esac

# CLEANUP_HOOK of 'ports -c': remove what the create put at the mount point
# with destroyfs_created, and the tree's settings.
# Runs in: main process, from exit_handler
cleanup_new_ports() {
	msg "Error while creating ports tree, cleaning up." >&2
	destroyfs_created "${PTMNT?}" ports "${PTFS:-none}" \
	    "${PTFS_RESULT-}" || :
	rm -rf "${POUDRIERED:?}/ports/${PTNAME:?}" || :
}

check_portsnap_interactive() {
	if /usr/sbin/portsnap --help | grep -q -- '--interactive'; then
		echo "--interactive "
	fi
}

if [ "${COMMAND}" != "list" ]; then
	[ -z "${PTNAME}" ] && usage
fi

case $COMMAND in
list)
	if [ ${NAMEONLY} -eq 0 ]; then
		format='%%-%ds %%-%ds %%-%ds %%-%ds\n'
		display_setup "${format}" "-d"
		display_add "PORTSTREE" "METHOD" "TIMESTAMP" "PATH"
	else
		format='%s'
		display_setup "${format}" "-d"
		display_add "PORTSTREE"
	fi
	while mapfile_read_loop_redir ptname ptmethod ptpath; do
		[ -z "${ptname}" ] && break
		if [ ${NAMEONLY} -eq 0 ]; then
			_pget timestamp ${ptname} timestamp || :
			time=
			[ -n "${timestamp}" ] && \
			    time="$(date -j -r ${timestamp} "+%Y-%m-%d %H:%M:%S")"
			display_add ${ptname} ${ptmethod} "${time}" ${ptpath}
		else
			display_add ${ptname}
		fi
	done <<- EOF
	$(porttree_list)
	EOF
	[ ${QUIET} -eq 1 ] && quiet="-q"
	display_output ${quiet}
	;;

create)
	[ ${VERBOSE} -gt 0 ] || quiet="-q"
	# test if it already exists
	porttree_exists ${PTNAME} && err 2 "The ports tree, ${PTNAME}, already exists"
	maybe_run_queued "${saved_argv}"
	: ${PTMNT="${BASEFS:=/usr/local${ZROOTFS}}/ports/${PTNAME}"}
	: ${PTFS="${ZPOOL}${ZROOTFS}/ports/${PTNAME}"}

	case "${PTNAME}" in
	*.*)
		err 1 "The ports name cannot contain a period (.). See jail(8)"
		;;
	esac
	check_name_hyphen "ports tree" "${PTNAME}"

	if [ "${METHOD}" = "null" ]; then
		[ -z "${PTMNT}" ] && \
		    err 1 "Must set -M to path of ports tree to use"
		[ "${PTMNT}" = "/" ] && \
		    err 1 "Cannot use / for -M"
		PTFS="none"
		[ ${FAKE} -eq 1 ] && err 1 "Cannot use -F with -m null"
	fi

	[ "${PTFS}" != "none" ] && [ -d "${PTMNT}" ] && \
	    err 1 "Directory ${PTMNT} already exists"

	PTFS_RESULT=
	# A signal waits until the hook is set and PTFS_RESULT says what
	# createfs made.
	critical_start
	if [ "${METHOD}" != "null" ]; then
		# This will exit if it fails to zfs create...
		createfs "${PTNAME:?}" "${PTMNT:?}" "${PTFS:-none}" \
		    PTFS_RESULT
		# Ports runs without -e, but even if it did let's not
		# short-circuit all of -e support in createfs.  It
		# should have exited on error with err(), but be sure.
		if [ $? -eq 0 ]; then
			CREATED_FS=1
		fi
	fi

	# Wrap the ports creation in a special cleanup hook that will remove it
	# if any error is encountered
	CLEANUP_HOOK=cleanup_new_ports
	critical_end

	pset ${PTNAME} mnt ${PTMNT}
	pset ${PTNAME} created_fs ${CREATED_FS}
	if [ $FAKE -eq 0 ]; then
		case "${METHOD}" in
		portsnap)
			# additional portsnap arguments
			PTARGS=$(check_portsnap_interactive)
			mkdir ${PTMNT}/.snap
			msg "Extracting portstree \"${PTNAME}\"..."
			/usr/sbin/portsnap ${PTARGS} -d ${PTMNT}/.snap -p ${PTMNT} fetch extract ||
			/usr/sbin/portsnap ${PTARGS} -d ${PTMNT}/.snap -p ${PTMNT} fetch extract ||
			    err 1 " fail"
			;;
		svn*)
			# !! Any changes here should be considered for jail.sh too.
			if [ ! -x "${SVN_CMD}" ]; then
				err 1 "svn or svnlite not installed. Perhaps you need to 'pkg install subversion'"
			fi

			if [ -n "${quiet}" ]; then
				msg_n "Checking out the ports tree..."
			else
				msg "Checking out the ports tree..."
			fi
			[ "${BRANCH}" = "none" ] && BRANCH=""
			${SVN_CMD} ${quiet} co \
				${SVN_PRESERVE_TIMESTAMP} \
				${SVN_FULLURL}${BRANCH:+/${BRANCH}} \
				${PTMNT} || err 1 " fail"
			if [ -n "${quiet}" ]; then
				echo " done"
			fi
			;;
		git*)
			# !! Any changes here should be considered for jail.sh too.
			if [ ! -x "${GIT_CMD}" ]; then
				err 1 "Git is not installed. Perhaps you need to 'pkg install git'"
			fi
			if [ -n "${quiet}" ]; then
				msg_n "Cloning the ports tree..."
			else
				msg "Cloning the ports tree..."
			fi
			${GIT_CMD} clone ${GIT_DEPTH} ${quiet} \
			    ${BRANCH:+-b ${BRANCH}} ${GIT_FULLURL} ${PTMNT} || \
			    err 1 " fail"
			if [ -n "${quiet}" ]; then
				echo " done"
			fi
			;;
		http|ftp|tar=*|url=*) ports_from_tarball ;;
		esac
		pset ${PTNAME} method "${METHOD}"
		pset ${PTNAME} timestamp $(clock -epoch)
	else
		pset ${PTNAME} method "${METHOD:--}"
	fi
	if [ "${METHOD}" = "null" ]; then
		msg "Imported ports tree \"${PTNAME}\" from ${PTMNT}"
	fi

	unset CLEANUP_HOOK
	;;

delete)
	porttree_exists ${PTNAME} || err 2 "No such ports tree ${PTNAME}"
	PTMETHOD=$(pget ${PTNAME} method)
	PTMNT=$(pget ${PTNAME} mnt)
	CREATED_FS=$(pget ${PTNAME} created_fs || echo 0)
	[ -d "${PTMNT}/ports" ] && PORTSMNT="${PTMNT}/ports"
	${NULLMOUNT} | /usr/bin/grep -q "${PORTSMNT:-${PTMNT}} on" \
		&& err 1 "Ports tree \"${PTNAME}\" is currently mounted and being used."
	if [ -z "${YES}" ]; then
		confirm_if_tty "Are you sure you want to delete the ports tree ${PTNAME} at ${PTMNT}?" || \
		    err 1 "Not deleting ports tree"
	fi
	maybe_run_queued "${saved_argv}"
	msg_n "Deleting portstree \"${PTNAME}\"..."
	# Regarding -F, older system ports trees will have method=- and
	# created_fs=0 so we never delete them (#250).
	# Newer imports with -F will have method=- and could have
	# created_fs=1 if they did not use -m null.  It is fine to
	# delete in that case (#469)
	if [ ${KEEP} -eq 0 -a "${PTMETHOD}" != "null" -a \
	    "${PTMETHOD}" != "none" ]; then
		can_delete=1

		# Deal with method=-
		[ "${PTMETHOD}" = "-" ] && can_delete=${CREATED_FS}
		if [ ${can_delete} -eq 1 ]; then
			TMPFS_ALL=0 destroyfs ${PTMNT} ports || :
		fi
	fi
	rm -rf "${POUDRIERED:?}/ports/${PTNAME:?}" || :
	echo " done"
	;;

update)
	[ ${VERBOSE} -gt 0 ] || quiet="-q"
	porttree_exists ${PTNAME} || err 2 "No such ports tree ${PTNAME}"
	METHOD=$(pget ${PTNAME} method)
	PTMNT=$(pget ${PTNAME} mnt)
	[ -d "${PTMNT}/ports" ] && PORTSMNT="${PTMNT}/ports"
	${NULLMOUNT} | /usr/bin/grep -q "${PORTSMNT:-${PTMNT}} on" \
		&& err 1 "Ports tree \"${PTNAME}\" is currently mounted and being used."
	maybe_run_queued "${saved_argv}"
	if [ -z "${METHOD}" -o ${METHOD} = "-" ]; then
		METHOD="${METHOD_DEF}"
		pset ${PTNAME} method "${METHOD}"
	fi
	case "${METHOD}" in
	portsnap|"")
		msg_n "Updating portstree \"${PTNAME}\" with ${METHOD}..."
		# additional portsnap arguments
		PTARGS=$(check_portsnap_interactive)
		if [ -d "${PTMNT}/snap" ]; then
			SNAPDIR=${PTMNT}/snap
		else
			SNAPDIR=${PTMNT}/.snap
		fi
		/usr/sbin/portsnap ${PTARGS} -d ${SNAPDIR} -p ${PORTSMNT:-${PTMNT}} ${PSCOMMAND} alfred || \
		    err 1 " fail"
		echo " done"
		;;
	svn*)
		# !! Any changes here should be considered for jail.sh too.
		if [ -n "${quiet}" ]; then
			msg_n "Updating ports tree \"${PTNAME}\" with ${METHOD}..."
		else
			msg "Updating ports tree \"${PTNAME}\" with ${METHOD}..."
		fi
		${SVN_CMD} upgrade ${PORTSMNT:-${PTMNT}} 2>/dev/null || :
		${SVN_CMD} ${quiet} update \
			${SVN_PRESERVE_TIMESTAMP} \
			${PORTSMNT:-${PTMNT}} || \
		    err 1 " fail"
		if [ -n "${quiet}" ]; then
			echo " done"
		fi
		;;
	git*)
		# !! Any changes here should be considered for jail.sh too.
		if [ -n "${quiet}" ]; then
			msg_n "Updating ports tree \"${PTNAME}\" with ${METHOD}..."
		else
			msg "Updating ports tree \"${PTNAME}\" with ${METHOD}..."
		fi
		${GIT_CMD} -C ${PORTSMNT:-${PTMNT}} pull --rebase ${quiet} || \
		    err 1 " fail"
		if [ -n "${quiet}" ]; then
			echo " done"
		fi
		;;
	http*|ftp*|tar*|url*)
		err 1 "Upgrade is not supported with ${METHOD}; to upgrade, please delete and recreate the ports tree"
		;;
	null|none) msg "Not updating portstree \"${PTNAME}\" with method ${METHOD}" ;;
	*)
		err 1 "Undefined upgrade method"
		;;
	esac

	pset ${PTNAME} timestamp $(clock -epoch)
	run_hook ports_update "done"
	;;

*)
	usage
	;;
esac
