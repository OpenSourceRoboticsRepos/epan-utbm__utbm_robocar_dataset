#!/bin/bash
# Fetch a public, account-free slice of the EU Long-term Dataset (2018-07-19 = the sequence used for the
# repo's baseline results; non-image rosbag, 3.1 GB in total) with HTTP Range requests:
#   - the first HEAD_MB MiB of the bag (default 640 MiB = ~190 s of driving), downloaded in parallel
#     32 MiB pieces (the server gives ~150 kB/s per connection),
#   - the index tail (~1.2 MB: connection records + chunk infos = per-topic message counts for the
#     whole 926 s sequence, used for the rate table without downloading the full bag).
# The truncated bag is reindexed by run_demo.sh inside the container.
# Usage: docker/fetch_data.sh <data dir> [HEAD_MB]
set -euo pipefail
OUT=${1:?usage: fetch_data.sh <data dir> [HEAD_MB]}; HEAD_MB=${2:-640}; JOBS=${JOBS:-12}
mkdir -p "$OUT/parts"; cd "$OUT"
URL=https://drive.utbm.fr/public.php/dav/files/ErZSCrMiJEsdGGL   # = https://drive.utbm.fr/s/ErZSCrMiJEsdGGL
INDEX_POS=3100060611                                                # from the bag header (index_pos)
BAG=utbm_20180719_noimage_head.bag
[ -s index_tail.bin ] || curl -fsSL -r ${INDEX_POS}- "$URL" -o index_tail.bin
PIECE=$((32*1024*1024)); N=$((HEAD_MB/32))
fetch() { i=$1; f=parts/p$(printf %03d $i); s=$((i*PIECE)); e=$((s+PIECE-1))
  if [ -s $f ] && [ "$(stat -c %s $f)" -eq $PIECE ]; then return 0; fi
  for try in 1 2 3; do curl -fsSL --retry 3 -r $s-$e "$URL" -o $f && [ "$(stat -c %s $f)" -eq $PIECE ] && return 0; done
  echo "piece $i failed" >&2; return 1; }
export -f fetch; export URL PIECE
seq 0 $((N-1)) | xargs -P $JOBS -I{} bash -c 'fetch {}'
cat $(for i in $(seq 0 $((N-1))); do echo parts/p$(printf %03d $i); done) > "$BAG.part" && mv "$BAG.part" "$BAG"
rm -rf parts
ls -l "$OUT"
