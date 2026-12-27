PORTNAME=	subpkg-plain
DISTVERSION=	1.0
CATEGORIES=	misc
MASTER_SITES=	#
DISTFILES=	#

MAINTAINER=	bdrewery@FreeBSD.org
COMMENT=	Has a subpackage that nothing depends on

LICENSE=	BSD2CLAUSE

NO_ARCH=	yes
NO_BUILD=	yes

SUBPACKAGES=	extra

PLIST_FILES=		share/subpkg-plain/main
PLIST_FILES.extra=	share/subpkg-plain/extra

do-install:
	${MKDIR} ${STAGEDIR}${PREFIX}/share/subpkg-plain
	${TOUCH} ${STAGEDIR}${PREFIX}/share/subpkg-plain/main \
	    ${STAGEDIR}${PREFIX}/share/subpkg-plain/extra

.include <bsd.port.mk>
