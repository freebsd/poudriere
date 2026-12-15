/*-
 * Copyright (c) 2025 Bryan Drewery <bdrewery@FreeBSD.org>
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

#include <config.h>

#include <sys/param.h>
#include <sys/types.h>
#include <sys/stat.h>
#ifdef HAVE_INOTIFY_ADD_WATCH_AT
#include <sys/inotify.h>
#else
#include <sys/event.h>
#endif
#include <sys/time.h>

#include <err.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <sysexits.h>
#include <time.h>
#include <unistd.h>

#ifdef SHELL
#define main wait_for_filecmd
#include "bltin/bltin.h"
#include "helpers.h"
#include "trap.h"
#undef FILE	/* Avoid sh version */
#undef fprintf	/* Avoid sh version */
#endif

/*
 * wait_for_file [-t timeout] file
 *
 * Wait until file exists, without polling. Neither inotify nor kqueue
 * watches a path or a subtree, so watch the deepest existing directory of
 * the path until the next component appears, then one level deeper. Every
 * wakeup that could matter walks the path again and checks after
 * registering, which closes the race between "not there" and "watching".
 *
 * Returns 0 once file exists, 124 when the timeout runs out, 128+signal
 * for a trapped signal or the alarm of the alarm builtin (builtin), 1 for
 * a path that cannot resolve however entries appear or a failed system
 * call, EX_USAGE for bad arguments.
 */

#define	WAIT_FOUND	0
#define	WAIT_TIMEOUT	124
#define	WAIT_ERROR	1
#define	WAIT_REWALK	-1	/* internal: a watched directory is gone */

#ifdef SHELL
#define	INT_OFF()	INTOFF
#define	INT_ON()	INTON
#else
#define	INT_OFF()	do { } while (0)
#define	INT_ON()	do { } while (0)
#endif

/* The result of looking at the next missing component. */
enum look {
	LOOK_FOUND,	/* the file exists */
	LOOK_WALK,	/* a new directory opens: walk again */
	LOOK_WAIT,	/* still missing */
	LOOK_ERROR,
};

struct state {
	char *path;		/* Writable copy of the argument. */
	char **comps;		/* Components below the start. */
	int ncomps;
	int *dirs;		/* dirs[i]: directory holding comps[i]. */
	int ndirs;
	bool absolute;		/* The path starts with '/'. */
	bool *islink;		/* comps[i] is a symbolic link. */
#ifdef HAVE_INOTIFY_ADD_WATCH_AT
	int *wds;
#endif
	int wfd;		/* inotify or kqueue descriptor, or -1. */
	bool timed;
	struct timespec deadline;
};

static void
usage(void)
{
	errx(EX_USAGE, "Usage: wait_for_file [-t timeout] <file>");
}

static void
close_watch(struct state *st)
{
	int i;

	if (st->wfd != -1) {
		close(st->wfd);
		st->wfd = -1;
	}
	for (i = 0; i < st->ndirs; i++) {
		close(st->dirs[i]);
	}
	st->ndirs = 0;
}

/* Parse the digits after the '.' of a decimal as nanoseconds. */
static long
parse_fraction(const char *s, char **endp)
{
	long nsec;
	int digits;

	nsec = 0;
	for (digits = 0; digits < 9 && *s >= '0' && *s <= '9';
	    digits++, s++) {
		nsec = nsec * 10 + (*s - '0');
	}
	for (; digits < 9; digits++) {
		nsec *= 10;
	}
	while (*s >= '0' && *s <= '9') {
		s++;
	}
	*endp = (char *)s;
	return (nsec);
}

/* Parse decimal seconds. */
static bool
parse_timeout(const char *s, struct timespec *ts)
{
	char *end;
	long long sec;
	long nsec;

	if (*s == '\0' || *s == '-' || *s == '+') {
		return (false);
	}
	errno = 0;
	sec = strtoll(s, &end, 10);
	if (errno != 0 || (end == s && *end != '.')) {
		return (false);
	}
	nsec = 0;
	if (*end == '.') {
		nsec = parse_fraction(end + 1, &end);
	}
	if (*end != '\0') {
		return (false);
	}
	ts->tv_sec = sec;
	ts->tv_nsec = nsec;
	return (true);
}

/* Milliseconds left, rounded up; -1 for no limit; 0 when out of time. */
static int
time_left_ms(const struct state *st)
{
	struct timespec now;
	long long ms;

	if (!st->timed) {
		return (-1);
	}
	clock_gettime(CLOCK_MONOTONIC, &now);
	ms = ((long long)st->deadline.tv_sec - now.tv_sec) * 1000 +
	    (st->deadline.tv_nsec - now.tv_nsec + 999999) / 1000000;
	if (ms <= 0) {
		return (0);
	}
	return (ms > INT_MAX ? INT_MAX : (int)ms);
}

/* Which directories on the path hold a symbolic link as their next part. */
static void
mark_links(struct state *st)
{
	struct stat sb;
	int i;

	for (i = 0; i < st->ndirs; i++) {
		st->islink[i] = fstatat(st->dirs[i], st->comps[i], &sb,
		    AT_SYMLINK_NOFOLLOW) == 0 && S_ISLNK(sb.st_mode);
	}
}

/*
 * Open the existing directories along the path. Returns WAIT_FOUND to
 * continue, or WAIT_ERROR (message printed, everything closed) when the
 * path cannot resolve.
 */
static int
walk(struct state *st)
{
	int fd, i, start;

	st->ndirs = 0;
	start = open(st->absolute ? "/" : ".",
	    O_RDONLY | O_DIRECTORY | O_CLOEXEC);
	if (start == -1) {
		warn("open(%s)", st->absolute ? "/" : ".");
		return (WAIT_ERROR);
	}
	st->dirs[st->ndirs++] = start;
	for (i = 0; i < st->ncomps - 1; i++) {
		fd = openat(st->dirs[i], st->comps[i],
		    O_RDONLY | O_DIRECTORY | O_CLOEXEC);
		if (fd == -1) {
			if (errno == ENOENT || errno == ENOTDIR) {
				break;
			}
			warn("%s", st->comps[i]);
			close_watch(st);
			return (WAIT_ERROR);
		}
		st->dirs[st->ndirs++] = fd;
	}
	mark_links(st);
	return (WAIT_FOUND);
}

/*
 * Look at the first missing component, the one in the deepest directory.
 * The path's last component is the file; any other is a directory.
 */
static enum look
look_next(struct state *st)
{
	struct stat sb;
	int d, fd, k, ret;

	k = st->ndirs - 1;
	d = st->dirs[k];
	if (k == st->ncomps - 1) {
		ret = fstatat(d, st->comps[k], &sb, AT_SYMLINK_NOFOLLOW);
	} else {
		fd = openat(d, st->comps[k],
		    O_RDONLY | O_DIRECTORY | O_CLOEXEC);
		ret = fd == -1 ? -1 : (close(fd), 0);
	}
	if (ret == 0) {
		return (k == st->ncomps - 1 ? LOOK_FOUND : LOOK_WALK);
	}
	if (errno == ENOENT || errno == ENOTDIR) {
		return (LOOK_WAIT);
	}
	warn("%s", st->comps[k]);
	return (LOOK_ERROR);
}

/*
 * Has a directory on the path been replaced since it was opened? The
 * watches were registered first, so a change after this check raises an
 * event.
 */
static bool
path_replaced(const struct state *st)
{
	struct stat a, b;
	int i;

	for (i = 1; i < st->ndirs; i++) {
		if (fstatat(st->dirs[i - 1], st->comps[i - 1], &a, 0) != 0 ||
		    fstat(st->dirs[i], &b) != 0 ||
		    a.st_dev != b.st_dev || a.st_ino != b.st_ino) {
			return (true);
		}
	}
	return (false);
}

#ifdef SHELL
/* In trap.c, not in trap.h. pendingsig holds only the latest signal. */
extern volatile sig_atomic_t gotsig[NSIG];
extern char *volatile trap[NSIG];

/* Whether onsig() records the signal: it has a trap that is not empty. */
static bool
signal_trapped(int sig)
{
	return (trap[sig] != NULL && trap[sig][0] != '\0');
}

/*
 * 128+sig for a signal the shell has yet to act on, else 0. SIGINFO does
 * not stop a wait. A forked shell keeps the gotsig of its parent but not
 * its traps, so a signal without a trap here is not one to act on. The
 * alarm builtin has no trap: it sets pendingsig to SIGALRM, as the other
 * blocking builtins, such as sleep, look for. The caller closes and does
 * INTON, which runs onint() for an untrapped SIGINT.
 */
static int
signal_status(void)
{
	int i;

	for (i = 1; i < NSIG; i++) {
		if (gotsig[i] && i != SIGINFO && signal_trapped(i)) {
			return (128 + i);
		}
	}
	if (pendingsig == SIGALRM) {
		return (128 + SIGALRM);
	}
	return (int_pending() ? 128 + SIGINT : 0);
}
#else
static int
signal_status(void)
{
	return (0);
}
#endif

/*
 * A blocking wait failed. Returns 0 to wait again (interrupted by a
 * signal the shell does not act on), else the status to stop with: 128+sig
 * for a signal to act on, or WAIT_ERROR with a message.
 */
static int
wait_failed(const char *what)
{
	if (errno != EINTR) {
		warn("%s", what);
		return (WAIT_ERROR);
	}
	return (signal_status());
}

#ifdef HAVE_INOTIFY_ADD_WATCH_AT

#define	MASK_NEW	(IN_CREATE | IN_MOVED_TO)
#define	MASK_SELF	(IN_DELETE_SELF | IN_MOVE_SELF)

static int
watch(struct state *st)
{
	uint32_t mask;
	int i;

	st->wfd = inotify_init1(IN_CLOEXEC | IN_NONBLOCK);
	if (st->wfd == -1) {
		warn("inotify_init1()");
		return (WAIT_ERROR);
	}
	for (i = 0; i < st->ndirs; i++) {
		mask = MASK_SELF;
		if (i == st->ndirs - 1 || st->islink[i]) {
			mask |= MASK_NEW;
		}
		st->wds[i] = inotify_add_watch_at(st->wfd, st->dirs[i], ".",
		    mask | IN_ONLYDIR | IN_MASK_ADD);
		if (st->wds[i] == -1) {
			if (errno == ENOENT) {
				/* Removed since walk() opened it. */
				return (WAIT_REWALK);
			}
			warn("inotify_add_watch_at()");
			return (WAIT_ERROR);
		}
	}
	return (WAIT_FOUND);
}

/*
 * What a batch of records means: LOOK_WALK when the path may have changed,
 * LOOK_FOUND when a name in the deepest directory is the next component,
 * LOOK_WAIT for neither. Names that are not on the path cost no system call.
 */
static enum look
scan_events(const struct state *st, const char *buf, ssize_t n)
{
	const struct inotify_event *ev;
	enum look look;
	const char *p;
	int i;

	look = LOOK_WAIT;
	for (p = buf; p < buf + n; p += sizeof(*ev) + ev->len) {
		ev = (const struct inotify_event *)(const void *)p;
		if (ev->mask & (IN_Q_OVERFLOW | IN_IGNORED | IN_UNMOUNT |
		    IN_DELETE_SELF | IN_MOVE_SELF)) {
			return (LOOK_WALK);
		}
		if (ev->len == 0) {
			continue;
		}
		for (i = 0; i < st->ndirs; i++) {
			if (ev->wd != st->wds[i] ||
			    strcmp(ev->name, st->comps[i]) != 0) {
				continue;
			}
			if (i != st->ndirs - 1) {
				return (LOOK_WALK);
			}
			look = LOOK_FOUND;	/* Check it. */
		}
	}
	return (look);
}

/*
 * Wait for an event and say what to do: LOOK_FOUND, LOOK_WALK, or
 * LOOK_ERROR with *status set to the timeout, an interruption or an error.
 */
static enum look
wait_event(struct state *st, int *status)
{
	char buf[4096] __attribute__((aligned(__alignof__(struct inotify_event))));
	struct pollfd pfd;
	struct timespec ts;
	sigset_t all, old;
	enum look look;
	ssize_t n;
	int ms, ret;

	sigfillset(&all);
	for (;;) {
		if ((ms = time_left_ms(st)) == 0) {
			*status = WAIT_TIMEOUT;
			return (LOOK_ERROR);
		}
		ts.tv_sec = ms / 1000;
		ts.tv_nsec = (ms % 1000) * 1000000L;
		pfd.fd = st->wfd;
		pfd.events = POLLIN;
		pfd.revents = 0;
		/*
		 * A signal that arrives between the check and the wait must
		 * interrupt the wait, so it is blocked until ppoll() unblocks
		 * it atomically.
		 */
		sigprocmask(SIG_BLOCK, &all, &old);
		if ((*status = signal_status()) != 0) {
			sigprocmask(SIG_SETMASK, &old, NULL);
			return (LOOK_ERROR);
		}
		ret = ppoll(&pfd, 1, ms < 0 ? NULL : &ts, &old);
		sigprocmask(SIG_SETMASK, &old, NULL);
		n = ret > 0 ? read(st->wfd, buf, sizeof(buf)) : 0;
		if (ret == -1 || (ret > 0 && n == -1 && errno != EAGAIN)) {
			if ((*status = wait_failed("poll()/read()")) != 0) {
				return (LOOK_ERROR);
			}
			continue;
		}
		look = n > 0 ? scan_events(st, buf, n) : LOOK_WAIT;
		if (look == LOOK_FOUND) {
			look = look_next(st);
		}
		if (look != LOOK_WAIT) {
			return (look);
		}
	}
}

#else /* kqueue */

static int
watch(struct state *st)
{
	struct kevent *ch;
	int i, n, ret;

	st->wfd = kqueue();
	if (st->wfd == -1) {
		warn("kqueue()");
		return (WAIT_ERROR);
	}
	if ((ch = calloc(st->ndirs + NSIG, sizeof(*ch))) == NULL) {
		warn("calloc()");
		return (WAIT_ERROR);
	}
	for (i = 0; i < st->ndirs; i++) {
		EV_SET(&ch[i], st->dirs[i], EVFILT_VNODE,
		    EV_ADD | EV_ENABLE | EV_CLEAR,
		    NOTE_DELETE | NOTE_RENAME |
		    (i == st->ndirs - 1 || st->islink[i] ? NOTE_WRITE : 0),
		    0, (void *)(intptr_t)i);
	}
	n = st->ndirs;
#ifdef SHELL
	/*
	 * Wake for each signal the shell records, and for the SIGALRM of the
	 * alarm builtin, so one that arrives after the last signal_status()
	 * and before kevent() blocks is not lost.
	 * The event is made before the signal is queued, so kevent() can
	 * return before the handler has run. The next kevent() is then
	 * interrupted, as sh installs its handlers without SA_RESTART, and
	 * wait_failed() looks again.
	 */
	for (i = 1; i < NSIG; i++) {
		if (i == SIGINT || i == SIGALRM ||
		    (i != SIGINFO && signal_trapped(i))) {
			EV_SET(&ch[n++], i, EVFILT_SIGNAL,
			    EV_ADD | EV_ENABLE | EV_CLEAR, 0, 0, NULL);
		}
	}
#endif
	ret = kevent(st->wfd, ch, n, NULL, 0, NULL);
	if (ret == -1) {
		warn("kevent()");
	}
	free(ch);
	return (ret == -1 ? WAIT_ERROR : WAIT_FOUND);
}

/*
 * Wait for an event and say what to do: LOOK_FOUND, LOOK_WALK, or
 * LOOK_ERROR with *status set to the timeout, an interruption or an error.
 */
static enum look
wait_event(struct state *st, int *status)
{
	struct kevent ev;
	struct timespec ts;
	enum look look;
	int ms, ret;

	for (;;) {
		if ((ms = time_left_ms(st)) == 0) {
			*status = WAIT_TIMEOUT;
			return (LOOK_ERROR);
		}
		ts.tv_sec = ms / 1000;
		ts.tv_nsec = (ms % 1000) * 1000000L;
		if ((*status = signal_status()) != 0) {
			return (LOOK_ERROR);
		}
		ret = kevent(st->wfd, NULL, 0, &ev, 1, ms < 0 ? NULL : &ts);
		if (ret == -1) {
			if ((*status = wait_failed("kevent()")) != 0) {
				return (LOOK_ERROR);
			}
			continue;
		}
		if (ret == 0 || ev.filter == EVFILT_SIGNAL) {
			continue;	/* The top of the loop decides. */
		}
		if ((int)(intptr_t)ev.udata != st->ndirs - 1 ||
		    (ev.fflags & (NOTE_DELETE | NOTE_RENAME))) {
			return (LOOK_WALK);
		}
		/* Only the entries of the deepest directory changed. */
		if ((look = look_next(st)) != LOOK_WAIT) {
			return (look);
		}
	}
}

#endif

/*
 * One pass: walk, watch, check, and wait for an event. Returns LOOK_FOUND,
 * LOOK_WALK (go again) or LOOK_ERROR with *status set.
 */
static enum look
watch_and_wait(struct state *st, int *status)
{
	enum look look;

	if ((*status = walk(st)) != WAIT_FOUND) {
		return (LOOK_ERROR);
	}
	switch (watch(st)) {
	case WAIT_FOUND:
		break;
	case WAIT_REWALK:
		return (LOOK_WALK);
	default:
		*status = WAIT_ERROR;
		return (LOOK_ERROR);
	}
	if (path_replaced(st)) {
		return (LOOK_WALK);
	}
	if ((look = look_next(st)) == LOOK_WAIT) {
		look = wait_event(st, status);
	}
	if (look == LOOK_ERROR && *status == 0) {
		*status = WAIT_ERROR;	/* look_next() printed it. */
	}
	return (look);
}

static int
wait_for_path(struct state *st)
{
	enum look look;
	int status;

	do {
		status = 0;
		look = watch_and_wait(st, &status);
		close_watch(st);
	} while (look == LOOK_WALK);
	return (look == LOOK_FOUND ? WAIT_FOUND : status);
}

/* Allocate st and split path into its components. */
static void
state_init(struct state *st, const char *path)
{
	char *p, *save;
	int n;

	n = strlen(path) / 2 + 2;
	st->absolute = path[0] == '/';
	st->path = strdup(path);
	st->comps = calloc(n, sizeof(*st->comps));
	st->dirs = calloc(n, sizeof(*st->dirs));
	st->islink = calloc(n, sizeof(*st->islink));
#ifdef HAVE_INOTIFY_ADD_WATCH_AT
	st->wds = calloc(n, sizeof(*st->wds));
#endif
	if (st->path == NULL || st->comps == NULL || st->dirs == NULL ||
	    st->islink == NULL
#ifdef HAVE_INOTIFY_ADD_WATCH_AT
	    || st->wds == NULL
#endif
	    ) {
		err(EX_OSERR, "allocation");
	}
	for (p = strtok_r(st->path, "/", &save); p != NULL;
	    p = strtok_r(NULL, "/", &save)) {
		if (strcmp(p, ".") != 0) {
			st->comps[st->ncomps++] = p;
		}
	}
}

static void
state_free(struct state *st)
{
	free(st->path);
	free(st->comps);
	free(st->dirs);
	free(st->islink);
#ifdef HAVE_INOTIFY_ADD_WATCH_AT
	free(st->wds);
#endif
}

int
main(int argc, char **argv)
{
	struct state st;
	struct timespec to, now;
	int ch, ret;

	memset(&st, 0, sizeof(st));
	st.wfd = -1;
	while ((ch = getopt(argc, argv, "t:")) != -1) {
		switch (ch) {
		case 't':
			if (!parse_timeout(optarg, &to)) {
				errx(EX_USAGE, "Invalid timeout: %s", optarg);
			}
			st.timed = true;
			break;
		default:
			usage();
		}
	}
	argc -= optind;
	argv += optind;
	if (argc != 1 || argv[0][0] == '\0') {
		usage();
	}
	if (st.timed) {
		clock_gettime(CLOCK_MONOTONIC, &now);
		st.deadline.tv_sec = now.tv_sec + to.tv_sec;
		st.deadline.tv_nsec = now.tv_nsec + to.tv_nsec;
		if (st.deadline.tv_nsec >= 1000000000L) {
			st.deadline.tv_sec++;
			st.deadline.tv_nsec -= 1000000000L;
		}
	}
	INT_OFF();
	state_init(&st, argv[0]);
	/* "/" or ".": always there. */
	ret = st.ncomps == 0 ? WAIT_FOUND : wait_for_path(&st);
	state_free(&st);
	INT_ON();
	return (ret);
}
