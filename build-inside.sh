#!/usr/bin/env bash
# Runs INSIDE the build container (see build.sh). /w = ~/.cache/ps5-tailscale.
# Usage: build-inside.sh <variant>
# (the clang driver asks lld for a random --build-id=uuid; md5 makes rebuilds byte-identical)
#   original : v0.7.6 as published, SDK v0.43 (like the official release; no 14.42 support)
#   sdk1442  : v0.7.6 unchanged, SDK master at $SDK_COMMIT (adds 14.23/14.40/14.42)
#   arreglado: v0.7.6 + parches/*.patch (PR #16 getrandom), SDK master at $SDK_COMMIT
set -euo pipefail
VARIANT=${1:?variant}
TAG=${TAG:-v0.7.6}
SDK_COMMIT=${SDK_COMMIT:-ca939c8}        # master 2026-12-27; 14.42 added in dfcd88c
SDK_OLD=${SDK_OLD:-v0.43}
PATCHDIR=/patches
W=/w
mkdir -p $W/build $W/out

sdk_master() {
  local d=$W/build/sdk-$SDK_COMMIT
  if [ ! -f $d/.ok ]; then
    rm -rf $d $W/build/sdk-src-$SDK_COMMIT
    git clone -q $W/sdk-src $W/build/sdk-src-$SDK_COMMIT
    git -C $W/build/sdk-src-$SDK_COMMIT checkout -q $SDK_COMMIT
    make -C $W/build/sdk-src-$SDK_COMMIT DESTDIR=$d install >$W/build/sdk-$SDK_COMMIT.log 2>&1 \
      || { tail -30 $W/build/sdk-$SDK_COMMIT.log >&2; exit 1; }
    touch $d/.ok
  fi
  echo $d
}
sdk_old() {
  local d=$W/build/sdk-$SDK_OLD
  if [ ! -f $d/.ok ]; then
    rm -rf $d $W/build/z; mkdir -p $W/build/z
    wget -q -O $W/build/z/sdk.zip https://github.com/ps5-payload-dev/sdk/releases/download/$SDK_OLD/ps5-payload-sdk.zip
    unzip -q -o $W/build/z/sdk.zip -d $W/build/z/x
    mv $W/build/z/x/ps5-payload-sdk $d
    touch $d/.ok
  fi
  echo $d
}

src_tree() { # $1 name, $2 apply patches? (0/1)
  local s=$W/build/src-$1
  rm -rf $s
  git clone -q $W/src $s
  git -C $s checkout -q $TAG
  if [ "$2" = 1 ]; then
    for p in $PATCHDIR/*.patch; do
      git -C $s apply --whitespace=nowarn "$p"
      echo "applied $(basename $p)" >&2
    done
  fi
  echo $s
}

goroot_for() { # $1 source tree
  local h; h=$(sha256sum $1/patches/go1.27.1-ps5.patch | cut -c1-12)
  local g=$W/build/goroot-$h
  if [ ! -f $g/.ok ]; then
    rm -rf $g; cp -a /opt/go-pristine $g
    (cd $g && patch -p1 -s < $1/patches/go1.27.1-ps5.patch) >&2
    cp $g/bin/go $g/bin/go-bootstrap
    (cd $g/src && GOROOT=$g GOTOOLCHAIN=local GOCACHE=$W/build/gocache-host $g/bin/go-bootstrap install cmd/go cmd/link) >&2
    touch $g/.ok
  fi
  echo $g
}

case $VARIANT in
  original)  SDK=$(sdk_old);    SRC=$(src_tree original 0) ;;
  sdk1442)   SDK=$(sdk_master); SRC=$(src_tree sdk1442 0) ;;
  arreglado) SDK=$(sdk_master); SRC=$(src_tree arreglado 1) ;;
  *) echo "unknown variant"; exit 2 ;;
esac
[ $VARIANT = arreglado ] && VERSION=${VERSION:-0.7.6-pr16-sdk1442} || VERSION=${VERSION:-0.7.6}
GOR=$(goroot_for $SRC)
OUT=$W/out/$VARIANT; rm -rf $OUT; mkdir -p $OUT
echo "variant=$VARIANT sdk=$SDK goroot=$GOR src=$SRC"

(cd $SRC/tsd && GOROOT=$GOR GOOS=freebsd GOARCH=amd64 CGO_ENABLED=0 GOTOOLCHAIN=local \
   GOCACHE=$W/build/gocache-ps5 GOMODCACHE=$W/build/gomod GOFLAGS=-mod=readonly \
   $GOR/bin/go build -buildmode=pie -trimpath "-ldflags=-s -w -X main.version=$VERSION" -o $OUT/tailscale.bin .)

ps5cc() {
  # clang's sie-ps5 driver calls "prospero-lld": the SDK's bin/ has it (it forwards to ld.lld),
  # like tools/env.ps1 puts the SDK's win\ folder on PATH.
  PATH=$SDK/bin:$PATH SCE_PROSPERO_SDK_DIR=$SDK clang --start-no-unused-arguments -target x86_64-sie-ps5 \
    -fvisibility-nodllstorageclass=default -isysroot $SDK -isystem $SDK/target/include \
    -L $SDK/target/lib -fno-stack-protector -fno-plt -femulated-tls -lc \
    --end-no-unused-arguments "$@" --start-no-unused-arguments --sysroot $SDK \
    -Wl,--hash-style=gnu -Wl,--build-id=md5 -lkernel_web -lSceLibcInternal -lSceNet --end-no-unused-arguments
}
ps5cc -O2 -Wall -DASSET_DIR="\"$SRC/appicon\"" -lSceIpmi -lSceAppInstUtil -lSceUserService -lSceSystemService \
  -o $OUT/appicon.elf $SRC/appicon/main.c
ps5cc -O2 -Wall -DGO_IMAGE="\"$OUT/tailscale.bin\"" -DPROCESS_NAME="\"tailscale.elf\"" \
  -DICON_HELPER="\"$OUT/appicon.elf\"" -o $OUT/tailscale.elf \
  $SRC/launcher/main.c $SRC/launcher/goload.c $SRC/launcher/homeicon.c $SRC/launcher/report.c

{ echo "variant: $VARIANT"; echo "tag: $TAG ($(git -C $SRC rev-parse HEAD))"; echo "version string: $VERSION"
  echo "sdk: $( [ $VARIANT = original ] && echo $SDK_OLD || echo $SDK_COMMIT )"
  echo "go: $($GOR/bin/go version)"; echo "clang: $(clang --version | head -1)"
  echo "patches: $(cd $SRC && git diff --stat | tail -1)"; } > $OUT/BUILDINFO.txt
(cd $OUT && sha256sum tailscale.elf tailscale.bin appicon.elf > SHA256SUMS)
cat $OUT/BUILDINFO.txt $OUT/SHA256SUMS
ls -la $OUT
