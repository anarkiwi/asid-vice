#!/bin/bash
set -e
tools/prepare-vice.sh
cd .cache/vice
./autogen.sh
./configure --with-alsa --disable-html-docs
make -j"$(nproc)"
