/*-
 * Copyright (c) 2013 Baptiste Daroussin <bapt@FreeBSD.org>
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

#include <sys/types.h>
#include <stdbool.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <stdlib.h>
#include <err.h>
#include <unistd.h>

#ifdef SHELL
#define main diremptycmd
#include "bltin/bltin.h"
#include "helpers.h"
#endif

/* Closes fd on every path, as err() does not return to the caller. */
static bool
dir_empty_fd(int fd)
{
	struct dirent *ent;
	bool ret = true;
	DIR *d;
	int serrno;

#ifdef SHELL
	INTOFF;
#endif
	if ((d = fdopendir(fd)) == NULL) {
		serrno = errno;
		(void)close(fd);
#ifdef SHELL
		INTON;
#endif
		errc(EXIT_FAILURE, serrno, "fdopendir()");
	}

	errno = 0;
	while ((ent = readdir(d))) {
		if (strcmp(ent->d_name, ".") == 0 ||
		    (strcmp(ent->d_name, "..")) == 0) {
			continue;
		}
		ret = false;
		break;
	}
	serrno = errno;
	closedir(d);
#ifdef SHELL
	INTON;
#endif
	if (ent == NULL && serrno != 0)
		errc(EXIT_FAILURE, serrno, "readdir()");
	return (ret);
}

static bool
dir_empty(const char *path)
{
	int fd;
	bool ret;

#ifdef SHELL
	INTOFF;
#endif
	fd = open(path, O_RDONLY | O_DIRECTORY);
	if (fd == -1) {
#ifdef SHELL
		INTON;
#endif
		err(EXIT_FAILURE, "%s: ", path);
	}
	ret = dir_empty_fd(fd);
#ifdef SHELL
	INTON;
#endif
	return (ret);
}
 
/*
 * Return 0 if a directory is empty, else 1
 * Used as a fast replacement for find -empty or ls -A
 */
int
main(int argc, char **argv)
{
	if (argc != 2)
		err(EXIT_FAILURE, "%s", "Argument missing");
 
	if (dir_empty(argv[1]))
		return (EXIT_SUCCESS);

	return (EXIT_FAILURE);
}
