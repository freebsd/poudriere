/*-
 * Copyright (c) 2026 Bryan Drewery <bdrewery@FreeBSD.org>
 * All rights reserved.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer
 *    in this position and unchanged.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR(S) ``AS IS'' AND ANY EXPRESS OR
 * IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES
 * OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED.
 * IN NO EVENT SHALL THE AUTHOR(S) BE LIABLE FOR ANY DIRECT, INDIRECT,
 * INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT
 * NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
 * DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
 * THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
 * (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF
 * THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
 */
#include <sys/param.h>
#include <sys/ucred.h>
#include <sys/mount.h>

#include <err.h>
#include <string.h>
#include <sysexits.h>

#ifdef SHELL
#define main is_mount_namecmd
#include "bltin/bltin.h"
#include "helpers.h"
#endif

/**
 * Whether the argument is exactly a mount point name in the host's mount
 * table, as mount(8) without -v lists it, so not a mount with the MNT_IGNORE
 * flag, such as a snapshot ZFS mounts on access: the names are compared with
 * strcmp(3) and the argument is never stat'ed, opened, resolved or
 * normalized, so a link or a "//" in it is not followed or squeezed.
 *
 * Returns: 0 if it is a name, 1 if not, 2 if the table cannot be read.
 */
int
main(int argc, char **argv)
{
	struct statfs *mntbuf;
	int i, mntsize, ret;

	if (argc != 2)
		errx(EX_USAGE, "%s", "Usage: is_mount_name path");

	ret = 1;
	/* getmntinfo(3) allocates, and its buffer is only valid until the
	 * next call. */
	INTOFF;
	/* MNT_NOWAIT, as mount(8) without -v: no wait on a hung filesystem. */
	mntsize = getmntinfo(&mntbuf, MNT_NOWAIT);
	if (mntsize == 0) {
		warn("getmntinfo");
		INTON;
		return (2);
	}
	for (i = 0; i < mntsize; i++) {
		if ((mntbuf[i].f_flags & MNT_IGNORE) != 0)
			continue;
		if (strcmp(mntbuf[i].f_mntonname, argv[1]) == 0) {
			ret = 0;
			break;
		}
	}
	INTON;

	return (ret);
}
