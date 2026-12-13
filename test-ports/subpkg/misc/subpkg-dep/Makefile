PORTNAME=	subpkg-dep
DISTVERSION=	1.0
CATEGORIES=	misc
MASTER_SITES=	#
DISTFILES=	#

MAINTAINER=	bdrewery@FreeBSD.org
COMMENT=	Depends on another port's subpackage

LICENSE=	BSD2CLAUSE

RUN_DEPENDS=	${LOCALBASE}/share/subpkg-plain/extra:misc/subpkg-plain~extra

NO_ARCH=	yes
NO_BUILD=	yes

PLIST_FILES=	share/subpkg-dep/main

do-install:
	${MKDIR} ${STAGEDIR}${PREFIX}/share/subpkg-dep
	${TOUCH} ${STAGEDIR}${PREFIX}/share/subpkg-dep/main

.include <bsd.port.mk>
