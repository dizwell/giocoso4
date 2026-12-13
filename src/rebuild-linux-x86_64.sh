#!/usr/bin/env bash

#############################################################################################################
# Script to generate six binary, statically-compiled versions of executables that Giocoso makes use of.
# The intent is to isolate Giocoso from the whims of the developers of these packages: the Giocoso-specific
# versions will get rebuilt when I'm ready, not when they decide!
#
# Intended to be run on a freshly-built AlmaLinux 9 or Rocky Linux 9 x86_64 system (nothing else is accepted): their
# glibc is 2.34, the same as RHEL 9's, so the four programs that use the system's glibc (ffmpeg, ffprobe,
# flac and metaflac) then run on RHEL 9 and every newer Linux. The script installs its own build tools.
# Results in (up to) six executables being created in $HOME/.local/share/giocoso4/exec.
#
#############################################################################################################
set -euo pipefail

FFMPEG_DIR="$HOME/ffmpeg"
FLAC_DIR="$HOME/flac"
IMAGEMAGICK_DIR="$HOME/ImageMagick-7.1.2-30"
IMAGEMAGICK_VERSION="7.1.2-30"
IMAGEMAGICK_ARCHIVE="ImageMagick-$IMAGEMAGICK_VERSION.tar.gz"
SIXEL_DIR="$HOME/libsixel"
AUDIO_DIR="$HOME/gioaudiolibs"           # Static LAME, Ogg and Vorbis libraries for ffmpeg
AUDIO_SRC="$HOME/gioaudiolibs-src"
IMAGE_DIR="$HOME/gioimagelibs"           # Static zlib, libpng, libjpeg and FreeType libraries for ImageMagick
IMAGE_SRC="$HOME/gioimagelibs-src"
ZLIB_VERSION="1.3.1"
PNG_VERSION="1.6.43"
JPEG_VERSION="3.0.4"
FREETYPE_VERSION="2.13.3"
GLIBC_FLOOR="2.34"                       # RHEL 9's glibc: no program may need anything newer
LAME_VERSION="3.100"
OGG_VERSION="1.3.5"
VORBIS_VERSION="1.3.7"
BIN_DIR="$HOME/.local/share/giocoso4/exec"
PREFIX="$HOME/.local/share/giocoso4"
JOBS="$(nproc)"
VERSION_STRING="bbritten-4.0.0"

function prebuild {
if [[ "$(uname -s)" != "Linux" || "$(uname -m)" != "x86_64" ]]; then
  echo "ERROR: This script requires Linux on x86_64."
  exit 1
fi

OSID=$( [[ -r /etc/os-release ]] && . /etc/os-release && echo "$ID" )
OSMAJOR=$( [[ -r /etc/os-release ]] && . /etc/os-release && echo "${VERSION_ID%%.*}" )
if [[ "$OSID" != "almalinux" && "$OSID" != "rocky" ]] || [[ "$OSMAJOR" != "9" ]]; then
  echo "ERROR: This script must be run on an AlmaLinux 9 or Rocky Linux 9 machine (their glibc, 2.34, sets the oldest Linux the programs will run on)."
  exit 1
fi

# Build tools: CRB and EPEL hold some of them (nasm, yasm and the static C library among them)
sudo dnf -y install dnf-plugins-core epel-release
sudo dnf config-manager --set-enabled crb
sudo dnf -y install gcc gcc-c++ make git curl tar gzip xz binutils autoconf automake libtool pkgconf-pkg-config cmake nasm yasm glibc-static libstdc++-static alsa-lib-devel pulseaudio-libs-devel zlib-devel

for tool in git make gcc awk sed grep curl tar g++ cmake objdump; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "ERROR: Required command not found: $tool"
    exit 1
  fi
done

# Create working and output directories.
mkdir -p "$FFMPEG_DIR" "$FLAC_DIR" "$BIN_DIR" "$PREFIX/txt"
}

function reset_and_update {
local repo="$1"
local file="$2"
local marker="$3"
local changed
local -a changed_files=()

if ! git -C "$repo" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "ERROR: Not a Git repository: $repo"
  exit 1
fi

if ! git -C "$repo" diff --cached --quiet; then
  echo "ERROR: Staged changes found in $repo. Nothing has been changed."
  exit 1
fi

if [[ -n "$(git -C "$repo" ls-files --others --exclude-standard)" ]]; then
  echo "ERROR: Untracked files found in $repo. Nothing has been changed."
  git -C "$repo" status --short
  exit 1
fi

while IFS= read -r changed; do
  [[ -z "$changed" ]] && continue
  changed_files+=("$changed")
done < <(git -C "$repo" diff --name-only)

for changed in "${changed_files[@]}"; do
  if [[ "$changed" != "$file" ]]; then
    echo "ERROR: Unexpected modified file in $repo: $changed"
    git -C "$repo" status --short
    exit 1
  fi
done

if [[ ${#changed_files[@]} -gt 0 ]]; then
  if ! grep -Fq "$marker" "$repo/$file"; then
    echo "ERROR: The expected branding marker is missing from $repo/$file"
    exit 1
  fi

  echo "Removing local branding edit from $repo/$file..."
  git -C "$repo" restore -- "$file"
fi

if ! git -C "$repo" diff --quiet || ! git -C "$repo" diff --cached --quiet; then
  echo "ERROR: $repo is not clean after removing branding."
  git -C "$repo" status --short
  exit 1
fi

if ! git -C "$repo" symbolic-ref --quiet --short HEAD >/dev/null; then
  echo "ERROR: $repo is in detached-HEAD state."
  exit 1
fi

echo "Updating $repo..."
git -C "$repo" pull --ff-only
}

function build_flac {
# Download FLAC source   
if [[ ! -d "$FLAC_DIR/.git" ]]; then
  git clone https://github.com/xiph/flac.git "$FLAC_DIR"
fi

reset_and_update "$FLAC_DIR" "src/libFLAC/format.c" "FLAC__VERSION_STRING = \"$VERSION_STRING\";"

cd "$FLAC_DIR"

if ! grep -Fq "FLAC__VERSION_STRING = \"$VERSION_STRING\";" src/libFLAC/format.c; then
  tmp="$(mktemp)"

  if ! awk -v version="$VERSION_STRING" '
    /^#if \(defined GIT_COMMIT_HASH && defined GIT_COMMIT_DATE\)$/ {
      printf "FLAC_API const char *FLAC__VERSION_STRING = \"%s\";\n", version
      printf "FLAC_API const char *FLAC__VENDOR_STRING = \"%s\";\n", version
      depth = 1
      patched = 1
      next
    }
    
    depth > 0 {
      if (/^[[:space:]]*#[[:space:]]*if(n?def)?([[:space:]]|$)/) depth++
      if (/^[[:space:]]*#[[:space:]]*endif([[:space:]]|$)/) depth--
      if (depth == 0) next
      next
    }
    { print }
    END { if (!patched || depth != 0) exit 2 }
    ' src/libFLAC/format.c > "$tmp"; then
    rm -f "$tmp"
    echo "ERROR: FLAC version-generation code has changed."
    exit 1
   fi

  mv "$tmp" src/libFLAC/format.c
fi

if [[ -f Makefile ]]; then
  echo "Cleaning FLAC build..."
  make distclean
fi

echo "Regenerating FLAC build files..."
./autogen.sh

echo "Configuring FLAC..."
./configure --prefix="$PREFIX" --bindir="$PREFIX/bin" --disable-shared --enable-static --disable-ogg --disable-version-from-git
echo "Building FLAC and metaflac..."
make -j"$JOBS"
}

function build_audiolibs {
# Static LAME (MP3), Ogg and Vorbis libraries, so ffmpeg can write MP3 and Ogg files without depending on any
# installed copies of them
rm -rf "$AUDIO_DIR" "$AUDIO_SRC"
mkdir -p "$AUDIO_DIR" "$AUDIO_SRC"
cd "$AUDIO_SRC"
curl -fL -o lame.tar.gz "https://downloads.sourceforge.net/project/lame/lame/$LAME_VERSION/lame-$LAME_VERSION.tar.gz"
curl -fL -o libogg.tar.gz "https://github.com/xiph/ogg/releases/download/v$OGG_VERSION/libogg-$OGG_VERSION.tar.gz"
curl -fL -o libvorbis.tar.gz "https://github.com/xiph/vorbis/releases/download/v$VORBIS_VERSION/libvorbis-$VORBIS_VERSION.tar.gz"
for f in lame libogg libvorbis; do tar -xzf "$f.tar.gz"; done

# These packages' own config.guess/config.sub predate some newer processors, so use automake's current copies
for d in "lame-$LAME_VERSION" "libogg-$OGG_VERSION" "libvorbis-$VORBIS_VERSION"; do
  cp -f "$(automake --print-libdir)/config.guess" "$(automake --print-libdir)/config.sub" "$d/"
done

echo "Building static LAME, Ogg and Vorbis libraries..."
cd "$AUDIO_SRC/lame-$LAME_VERSION"
./configure --prefix="$AUDIO_DIR" --disable-shared --enable-static --disable-frontend --disable-decoder >/dev/null
make -j"$JOBS" >/dev/null
make install >/dev/null

cd "$AUDIO_SRC/libogg-$OGG_VERSION"
./configure --prefix="$AUDIO_DIR" --disable-shared --enable-static >/dev/null
make -j"$JOBS" >/dev/null
make install >/dev/null

cd "$AUDIO_SRC/libvorbis-$VORBIS_VERSION"
./configure --prefix="$AUDIO_DIR" --disable-shared --enable-static --with-ogg="$AUDIO_DIR" --disable-docs --disable-examples --disable-oggtest >/dev/null
make -j"$JOBS" >/dev/null
make install >/dev/null
}

function build_imagelibs {
# Static zlib, libpng, libjpeg and FreeType libraries, so the fully static magick doesn't depend on the system
# providing static copies of them. FreeType is built without bzip2, Brotli and HarfBuzz, which magick doesn't need.
rm -rf "$IMAGE_DIR" "$IMAGE_SRC"
mkdir -p "$IMAGE_DIR" "$IMAGE_SRC"
cd "$IMAGE_SRC"
curl -fL -o zlib.tar.gz "https://github.com/madler/zlib/releases/download/v$ZLIB_VERSION/zlib-$ZLIB_VERSION.tar.gz"
curl -fL -o libpng.tar.gz "https://downloads.sourceforge.net/project/libpng/libpng16/$PNG_VERSION/libpng-$PNG_VERSION.tar.gz"
curl -fL -o libjpeg-turbo.tar.gz "https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/$JPEG_VERSION/libjpeg-turbo-$JPEG_VERSION.tar.gz"
curl -fL -o freetype.tar.gz "https://download.savannah.gnu.org/releases/freetype/freetype-$FREETYPE_VERSION.tar.gz"
for f in zlib libpng libjpeg-turbo freetype; do tar -xzf "$f.tar.gz"; done

export PKG_CONFIG_PATH="$IMAGE_DIR/lib/pkgconfig"
echo "Building static zlib, libpng, libjpeg and FreeType libraries..."
cd "$IMAGE_SRC/zlib-$ZLIB_VERSION"
CFLAGS="-O2 -fPIC" ./configure --prefix="$IMAGE_DIR" --static >/dev/null
make -j"$JOBS" >/dev/null
make install >/dev/null

cd "$IMAGE_SRC/libpng-$PNG_VERSION"
./configure --prefix="$IMAGE_DIR" --disable-shared --enable-static CPPFLAGS="-I$IMAGE_DIR/include" LDFLAGS="-L$IMAGE_DIR/lib" >/dev/null
make -j"$JOBS" >/dev/null
make install >/dev/null

cd "$IMAGE_SRC/libjpeg-turbo-$JPEG_VERSION"
cmake -G "Unix Makefiles" -DCMAKE_INSTALL_PREFIX="$IMAGE_DIR" -DCMAKE_INSTALL_LIBDIR=lib -DENABLE_SHARED=OFF -DENABLE_STATIC=ON -DCMAKE_POSITION_INDEPENDENT_CODE=ON . >/dev/null
make -j"$JOBS" >/dev/null
make install >/dev/null

cd "$IMAGE_SRC/freetype-$FREETYPE_VERSION"
./configure --prefix="$IMAGE_DIR" --disable-shared --enable-static --with-zlib=yes --with-png=yes --with-bzip2=no --with-brotli=no --with-harfbuzz=no >/dev/null
make -j"$JOBS" >/dev/null
make install >/dev/null
unset PKG_CONFIG_PATH
}

function build_ffmpeg {
if [[ ! -d "$FFMPEG_DIR/.git" ]]; then
  git clone https://git.ffmpeg.org/ffmpeg.git "$FFMPEG_DIR"
fi   

reset_and_update "$FFMPEG_DIR" "ffbuild/version.sh" "version=$VERSION_STRING"

# Brand FFmpeg and ffprobe.
cd "$FFMPEG_DIR"

if ! grep -Fq "version=$VERSION_STRING" ffbuild/version.sh; then
  if ! grep -Fq 'version=$(cd "$1" && cat FF_VERSION 2> /dev/null)' ffbuild/version.sh; then
    echo "ERROR: FFmpeg version-generation logic has changed."
    exit 1
  fi

  sed -i "s|version=\$(cd \"\$1\" && cat FF_VERSION 2> /dev/null)|version=$VERSION_STRING|" ffbuild/version.sh
fi

if [[ -f ffbuild/config.mak ]]; then
  echo "Cleaning FFmpeg build..."
  make distclean
fi

echo "Configuring FFmpeg..."
PKG_CONFIG_PATH="$AUDIO_DIR/lib/pkgconfig" ./configure --prefix="$PREFIX" --bindir="$PREFIX/bin" --disable-everything --enable-ffmpeg --enable-ffprobe --disable-ffplay --disable-sdl2 --disable-iconv --enable-static --disable-shared --disable-doc --disable-network --enable-protocol=file,pipe --enable-demuxer=concat,flac,ape,mov,mp3,ogg,asf,wav,aiff,dsf --enable-decoder=flac,ape,aac,alac,mp3,mp3float,vorbis,opus,wmav1,wmav2,wmapro,wmalossless,'pcm*',dsd_lsbf,dsd_msbf,dsd_lsbf_planar,dsd_msbf_planar,mjpeg,png --enable-parser=flac,mpegaudio,aac,vorbis,opus,mjpeg,png --enable-encoder=flac,libmp3lame,libvorbis,wmav2,pcm_s16le,pcm_s24le,pcm_s32le,pcm_s16be,pcm_s24be,pcm_s32be,png --enable-muxer=flac,mp3,ogg,asf,wav,aiff,md5,null,image2 --enable-filter=adelay,volume,volumedetect,aresample,aformat,lowpass,showspectrumpic,scale,format --enable-libmp3lame --enable-libvorbis --enable-libpulse --extra-cflags="-I$AUDIO_DIR/include" --extra-ldflags="-L$AUDIO_DIR/lib" --extra-libs="-lvorbis -logg -lm" --enable-outdev=alsa,pulse --disable-version-tracking

echo "Building FFmpeg and ffprobe..."
make -j"$JOBS"
}

function build_magick {
# Download and build ImageMagick.
cd "$HOME"

curl -fL -o "$IMAGEMAGICK_ARCHIVE" "https://github.com/ImageMagick/ImageMagick/archive/refs/tags/$IMAGEMAGICK_VERSION.tar.gz"   # GitHub keeps every release; ImageMagick's own site drops old ones
tar -xzf "$IMAGEMAGICK_ARCHIVE"
cd "$IMAGEMAGICK_DIR"

# Brand ImageMagick.
if ! grep -Fq "PACKAGE_VERSION='$VERSION_STRING'" configure; then
  if ! grep -Fq "PACKAGE_VERSION='$IMAGEMAGICK_VERSION'" configure; then
    echo "ERROR: ImageMagick package version definition has changed."
    exit 1
  fi
  sed -i "s|PACKAGE_VERSION='$IMAGEMAGICK_VERSION'|PACKAGE_VERSION='$VERSION_STRING'|" configure
fi

if ! grep -Fq "MAGICK_VERSION=$VERSION_STRING" configure; then
  if ! grep -Fq "MAGICK_VERSION=$IMAGEMAGICK_VERSION" configure; then
    echo "ERROR: ImageMagick library version definition has changed."
    exit 1
  fi
  sed -i "s|MAGICK_VERSION=$IMAGEMAGICK_VERSION|MAGICK_VERSION=$VERSION_STRING|" configure
fi

if ! grep -Fq "PACKAGE_STRING='ImageMagick $VERSION_STRING'" configure; then
  if ! grep -Fq "PACKAGE_STRING='ImageMagick $IMAGEMAGICK_VERSION'" configure; then
    echo "ERROR: ImageMagick package string definition has changed."
    exit 1
  fi
  sed -i "s|PACKAGE_STRING='ImageMagick $IMAGEMAGICK_VERSION'|PACKAGE_STRING='ImageMagick $VERSION_STRING'|" configure
fi

if ! grep -Fq 'MAGICK_LIB_VERSION_TEXT="bbritten-4.0.0"' configure; then
  if ! grep -Fq 'MAGICK_LIB_VERSION_TEXT="${PACKAGE_BASE_VERSION}"' configure; then
    echo "ERROR: ImageMagick library version text definition has changed."
    exit 1
  fi
  sed -i 's|MAGICK_LIB_VERSION_TEXT="${PACKAGE_BASE_VERSION}"|MAGICK_LIB_VERSION_TEXT="bbritten-4.0.0"|' configure
fi

echo "Configuring ImageMagick..."
PKG_CONFIG_PATH="$IMAGE_DIR/lib/pkgconfig" CPPFLAGS="-I$IMAGE_DIR/include" LDFLAGS="-L$IMAGE_DIR/lib" ./configure PKG_CONFIG="pkg-config --static" --prefix="$PREFIX" --disable-installed --disable-shared --enable-static --disable-openmp --without-fontconfig --without-gvc --without-xml --without-perl --without-magick-plus-plus --without-bzlib --without-dps --without-djvu --without-fftw --without-flif --without-fpx --without-gslib --without-heic --without-jbig --without-jxl --without-lcms --without-lqr --without-lzma --without-openexr --without-openjp2 --without-pango --without-raw --without-rsvg --without-tiff --without-webp --without-zip --without-zstd --without-video --without-x --with-jpeg --with-png --with-freetype

echo "Building ImageMagick..."
make -j"$JOBS"
rm -f utilities/magick
make utilities/magick LDFLAGS="-L$IMAGE_DIR/lib -all-static"   # Fully static: depends on nothing on the system
}

function build_sixel {
if [[ ! -d "$SIXEL_DIR/.git" ]]; then
  git clone https://github.com/saitoha/libsixel.git "$SIXEL_DIR"
fi

cd "$SIXEL_DIR"

# Brand libsixel.
if ! grep -Fq 'AC_INIT([sixel], [bbritten-4.0.0]' configure.ac; then
  if ! grep -Fq 'AC_INIT([sixel], [1.8.7-r2]' configure.ac; then
    echo "ERROR: libsixel package version definition has changed."
    exit 1
  fi

  sed -i 's|AC_INIT(\[sixel\], \[1.8.7-r2\]|AC_INIT([sixel], [bbritten-4.0.0]|' configure.ac
fi

echo "Regenerating libsixel build files..."
./autogen.sh

echo "Configuring libsixel..."
./configure --prefix="$PREFIX" --disable-shared --enable-static --disable-python --without-libcurl --without-gd --without-gdk-pixbuf2 --without-jpeg --without-png   # libsixel's own JPG/PNG reader: no JPEG or PNG libraries needed

echo "Building img2sixel..."
make -j"$JOBS" -C src
rm -f converters/img2sixel
make -C converters LDFLAGS=-all-static img2sixel   # Fully static: depends on nothing on the system
}

function validate {
# Copy the compiled executables into the binary collection.
echo "Installing branded binaries into $BIN_DIR..."
cp "$FFMPEG_DIR/ffmpeg" "$BIN_DIR/ffmpeg-linux-x86_64"
cp "$FFMPEG_DIR/ffprobe" "$BIN_DIR/ffprobe-linux-x86_64"
cp "$FLAC_DIR/src/flac/flac" "$BIN_DIR/flac-linux-x86_64"
cp "$FLAC_DIR/src/metaflac/metaflac" "$BIN_DIR/metaflac-linux-x86_64"
cp "$IMAGEMAGICK_DIR/utilities/magick" "$BIN_DIR/magick-linux-x86_64"
cp "$IMAGEMAGICK_DIR/config/colors.xml" "$PREFIX/txt/"
cp "$IMAGEMAGICK_DIR/config/configure.xml" "$PREFIX/txt/"
cp "$IMAGEMAGICK_DIR/config/delegates.xml" "$PREFIX/txt/"
cp "$IMAGEMAGICK_DIR/config/type.xml" "$PREFIX/txt/"
cp "$SIXEL_DIR/converters/img2sixel" "$BIN_DIR/img2sixel-linux-x86_64"

chmod 755 "$BIN_DIR/ffmpeg-linux-x86_64" "$BIN_DIR/ffprobe-linux-x86_64" "$BIN_DIR/flac-linux-x86_64" "$BIN_DIR/metaflac-linux-x86_64" "$BIN_DIR/magick-linux-x86_64" "$BIN_DIR/img2sixel-linux-x86_64"

# No program may need a glibc newer than the floor, or it won't run on RHEL 9 (and older systems generally)
GLIBCOK=1
for prog in ffmpeg ffprobe flac metaflac; do
  need=$(objdump -T "$BIN_DIR/$prog-linux-x86_64" | grep -o 'GLIBC_[0-9.]*' | sed 's/GLIBC_//' | sort -uV | tail -1)
  if [[ -n $need && "$(printf '%s\n%s\n' "$need" "$GLIBC_FLOOR" | sort -V | tail -1)" != "$GLIBC_FLOOR" ]]; then
    echo "ERROR: $prog-linux-x86_64 needs glibc $need, newer than the $GLIBC_FLOOR allowed."
    GLIBCOK=0
  fi
done
# magick and img2sixel must be fully static: they may not load any system library at all
for prog in magick img2sixel; do
  if objdump -p "$BIN_DIR/$prog-linux-x86_64" | grep -q NEEDED; then
    echo "ERROR: $prog-linux-x86_64 is not fully static: it loads $(objdump -p "$BIN_DIR/$prog-linux-x86_64" | awk '/NEEDED/{print $2}' | tr '\n' ' ')"
    GLIBCOK=0
  fi
done
if [[ $GLIBCOK -eq 0 ]]; then
  echo "ERROR: Binary verification failed. Source repositories retained."
  exit 1
fi

echo
echo "=== Rebuilt versions ==="
"$BIN_DIR/ffmpeg-linux-x86_64" -version | sed -n '1p'
"$BIN_DIR/ffprobe-linux-x86_64" -version | sed -n '1p'
"$BIN_DIR/flac-linux-x86_64" --version
"$BIN_DIR/metaflac-linux-x86_64" --version
"$BIN_DIR/magick-linux-x86_64" -version | sed -n '1p'
"$BIN_DIR/img2sixel-linux-x86_64" --version

if "$BIN_DIR/ffmpeg-linux-x86_64" -version | grep -Fq "version $VERSION_STRING" &&
  "$BIN_DIR/ffmpeg-linux-x86_64" -hide_banner -encoders | grep -q libmp3lame &&
  "$BIN_DIR/ffmpeg-linux-x86_64" -hide_banner -encoders | grep -q libvorbis &&
  "$BIN_DIR/ffmpeg-linux-x86_64" -hide_banner -devices 2>/dev/null | grep -q pulse &&
  "$BIN_DIR/ffprobe-linux-x86_64" -version | grep -Fq "version $VERSION_STRING" &&
  "$BIN_DIR/flac-linux-x86_64" --version | grep -Fq "flac $VERSION_STRING" &&
  "$BIN_DIR/metaflac-linux-x86_64" --version | grep -Fq "metaflac $VERSION_STRING" &&
  "$BIN_DIR/magick-linux-x86_64" -version | grep -Fq "ImageMagick $VERSION_STRING" &&
  "$BIN_DIR/img2sixel-linux-x86_64" --version | grep -Fq "img2sixel $VERSION_STRING"; then
  echo
  echo "All binaries rebuilt and verified successfully."
  echo "Removing source repositories..."
  rm -rf "$FFMPEG_DIR" "$FLAC_DIR" "$IMAGEMAGICK_DIR" "$SIXEL_DIR" "$AUDIO_DIR" "$AUDIO_SRC" "$IMAGE_DIR" "$IMAGE_SRC"
  rm -f "$HOME/$IMAGEMAGICK_ARCHIVE"
  echo "Source repositories removed."
else
  echo "ERROR: Binary verification failed. Source repositories retained."
  exit 1
fi
}

function main {
prebuild
build_flac
build_audiolibs
build_ffmpeg
build_imagelibs
build_magick
build_sixel
validate
}

main