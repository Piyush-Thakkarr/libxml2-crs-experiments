#!/bin/bash
# Copies the OSS-Fuzz libxml2 project and pins it to the commit just before a fix.
# usage: make_target.sh <oss-fuzz checkout> <out dir> <fix commit>
set -euo pipefail
src=$1; out=$2; fix=$3
mkdir -p "$out"
cp "$src"/projects/libxml2/* "$out"/
sed -i "s#^RUN git clone --depth 1 https://gitlab.gnome.org/GNOME/libxml2.git#RUN git clone https://gitlab.gnome.org/GNOME/libxml2.git \&\& git -C libxml2 checkout ${fix}~1#" "$out/Dockerfile"
grep -q "checkout ${fix}~1" "$out/Dockerfile" || { echo "could not pin the Dockerfile" >&2; exit 1; }
echo "pinned $out to ${fix}~1"
