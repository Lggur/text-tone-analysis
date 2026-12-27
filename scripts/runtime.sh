#!/usr/bin/env bash
set -euo pipefail
root=target/rootfs
mkdir -p "$root/tmp"
chmod 1777 "$root/tmp"
jlink -J-Djava.io.tmpdir="$PWD/target" --add-modules java.se,jdk.unsupported,jdk.crypto.ec,jdk.management,jdk.naming.dns,jdk.zipfs \
  --strip-debug --no-man-pages --no-header-files --compress=zip-6 --output "$root/java"
# В образе scratch нет системного загрузчика и библиотек glibc.
export LD_LIBRARY_PATH="$PWD/$root/java/lib:$PWD/$root/java/lib/server"
ldd "$root/java/bin/java" "$root"/java/lib/*.so "$root/java/lib/server/libjvm.so" |
  awk '/=> \/(usr\/)?lib/ {print $3} /^[[:space:]]*\/lib/ {print $1}' | sort -u |
  while read -r lib; do cp -L --parents "$lib" "$root"; done
cp target/tone-1.0.jar "$root/app.jar"
