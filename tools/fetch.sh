#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .data
cd .data
rev=b73680e59851eae286ca71a5bca2a64dc81b306a
curl -fsSL "https://codeload.github.com/shiren358/golf-course-data/tar.gz/$rev" -o courses.tar.gz
echo '35ba3318aeff3194c974d52ec65d8384f7c8cb2b2b51d579436fbcc6199639e4  courses.tar.gz' | shasum -a 256 -c -
tar -xzf courses.tar.gz --strip-components=1 "golf-course-data-$rev/courses.tsv" "golf-course-data-$rev/v1/tiles"
