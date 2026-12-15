#!/bin/sh
# Packages dist/<arch>/RDepartures (from tools/cross-build.sh) as an hpkg in
# dist/:
#
#   tools/make-hpkg.sh x86_64    rdepartures-<version>-x86_64.hpkg
#   tools/make-hpkg.sh arm64     rdepartures-<version>-arm64.hpkg
#   tools/make-hpkg.sh x86       rdepartures_x86-<version>-x86_gcc2.hpkg
#   tools/make-hpkg.sh all
#
# The x86 build runs on the x86 secondary architecture of an x86_gcc2
# hybrid, hence rdepartures_x86. The package holds only files, so the Linux
# build of `package` in the arm64 tree's host tools (the container
# tools/cross-build.sh uses) makes the package of any architecture; on
# Haiku the system's `package` is used.
#
#   REVISION   package revision (default 1)
#   PACKAGER   default "RENKU <renku@localhost>"
#   VENDOR     default "RENKU"
#   ARM64_CONTAINER, ARM64_GENERATED   as in tools/cross-build.sh
set -e

VERSION=1.1.0
REVISION="${REVISION:-1}"
PACKAGER="${PACKAGER:-RENKU <renku@localhost>}"
VENDOR="${VENDOR:-RENKU}"
ARM64_CONTAINER="${ARM64_CONTAINER:-haiku-builder}"
ARM64_GENERATED="${ARM64_GENERATED:-/root/renku-arm64-work/generated.arm64}"

HERE="$(cd "$(dirname "$0")/.." && pwd)"

package_arch()
{
	ARCH="$1"
	BIN="$HERE/dist/$ARCH/RDepartures"
	case "$ARCH" in
	x86)
		NAME=rdepartures_x86
		HPKG_ARCH=x86_gcc2
		PROVIDES="	rdepartures_x86 = $VERSION
	app:R_Departures = $VERSION
	rdepartures = $VERSION"
		REQUIRES="haiku_x86"
		EXTRA="replaces {
	rdepartures
}"
		;;
	x86_64|arm64)
		NAME=rdepartures
		HPKG_ARCH=$ARCH
		PROVIDES="	rdepartures = $VERSION
	app:R_Departures = $VERSION"
		REQUIRES="haiku"
		EXTRA=""
		;;
	*)
		echo "usage: $0 x86|x86_64|arm64|all" >&2
		exit 1
		;;
	esac
	[ -f "$BIN" ] || { echo "missing $BIN: run tools/cross-build.sh $ARCH" >&2; exit 1; }

	STAGE="$HERE/dist/.stage-$ARCH"
	rm -rf "$STAGE"
	DOCS="$STAGE/documentation/packages/$NAME"
	mkdir -p "$STAGE/apps" "$STAGE/data/deskbar/menu/Applications" \
		"$STAGE/data/fonts/otfonts" "$STAGE/data/licenses" "$DOCS"
	cp "$BIN" "$STAGE/apps/R Departures"
	chmod 755 "$STAGE/apps/R Departures"
	ln -s "../../../../apps/R Departures" \
		"$STAGE/data/deskbar/menu/Applications/R Departures"
	cp "$HERE/fonts/texgyreheroscn-bold.otf" \
		"$STAGE/data/fonts/otfonts/RDepartures-texgyreheroscn-bold.otf"
	cp "$HERE/fonts/GUST-FONT-LICENSE.txt" "$STAGE/data/licenses/GUST Font License"
	cp "$HERE"/README*.md "$HERE/LICENSE" "$HERE/fonts/GUST-FONT-LICENSE.txt" "$DOCS/"
	chmod 644 "$STAGE/data/fonts/otfonts/"* "$STAGE/data/licenses/"* "$DOCS/"*

	cat > "$STAGE/.PackageInfo" <<INFO
name		$NAME
version		$VERSION-$REVISION
architecture	$HPKG_ARCH
summary		"Split-flap airport departures board"
description	"R Departures is an airport departures board, full screen and without a window border: every character is a split flap that rattles through other letters when it changes, and each airline has a flap in its colours. Incheon, Narita, Hong Kong, Heathrow, Charles de Gaulle, Malpensa, Venice, JFK and San Francisco, each in its own local time, switching between the local language, English and the language of each destination. Four railway stations -- Tokyo, Seoul, London Victoria and Sydney Central -- have train boards in the style of each station's own screens. The flights and trains are a generated timetable of real routes, not live data. The board redraws only what moves and sleeps in between, and can dim itself at night on a schedule set from its gear menu."
packager	"$PACKAGER"
vendor		"$VENDOR"
copyrights {
	"2026 rainygirl"
	"2007-2009 B. Jackowski and J. M. Nowacki (TeX Gyre Heros)"
}
licenses {
	"MIT"
	"GUST Font License"
}
provides {
$PROVIDES
}
requires {
	$REQUIRES
}
$EXTRA
urls {
	"https://github.com/rainygirl/renkuos-rdeparture"
}
INFO

	OUT="$HERE/dist/$NAME-$VERSION-$REVISION-$HPKG_ARCH.hpkg"
	rm -f "$OUT"
	if [ "$(uname -s)" = Haiku ]; then
		( cd "$STAGE" && package create -q "$OUT" )
	else
		W="/tmp/rdep-hpkg-$$"
		docker exec "$ARM64_CONTAINER" mkdir -p "$W/root"
		COPYFILE_DISABLE=1 tar --no-xattrs -cf - -C "$STAGE" . 2>/dev/null \
			| docker exec -i "$ARM64_CONTAINER" tar xf - --no-same-owner -C "$W/root"
		docker exec "$ARM64_CONTAINER" sh -c "
			set -e
			export LD_LIBRARY_PATH=$ARM64_GENERATED/objects/linux/lib
			P=$ARM64_GENERATED/objects/linux/arm64/release/tools/package/package
			cd $W/root && \$P create -q ../out.hpkg"
		docker cp -q "$ARM64_CONTAINER:$W/out.hpkg" "$OUT"
		docker exec "$ARM64_CONTAINER" rm -rf "$W"
	fi
	rm -rf "$STAGE"
	echo "$OUT"
}

if [ "$1" = all ]; then
	for a in x86 x86_64 arm64; do
		package_arch $a
	done
else
	package_arch "$1"
fi
