#!/usr/bin/env bash
set -euo pipefail

operation=${1:?Expected save or restore}
src=${2:?Expected Chromium source directory}
archive=${VOS_CHECKPOINT_ARCHIVE:?Expected checkpoint archive path}
# Leave space in the 10 GB repository cache for the 4 GB compiler cache.
max_bytes=5000000000

source_times() {
    python3 - "$operation" "$src" "$1" <<'PY'
import hashlib
import json
import os
from pathlib import Path
import stat
import sys
import time

operation, source, manifest = sys.argv[1:]
root = Path(source)
checkpoint = Path(manifest)

def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()

def sources():
    for directory, directories, files in os.walk(root):
        directories[:] = [
            name for name in directories
            if name != ".git" and (Path(directory) != root or name != "out")
        ]
        for name in files:
            path = Path(directory, name)
            metadata = path.lstat()
            if name != ".git" and stat.S_ISREG(metadata.st_mode):
                yield path, metadata

if operation == "save":
    with checkpoint.open("w") as stream:
        print(json.dumps(str(root)), file=stream)
        for path, metadata in sources():
            print(json.dumps([str(path.relative_to(root)), metadata.st_size,
                              metadata.st_mtime_ns, digest(path)]), file=stream)
else:
    with checkpoint.open() as stream:
        if json.loads(stream.readline()) != str(root):
            sys.exit("Checkpoint uses a different absolute Chromium path")
        previous = {path: (size, mtime, checksum) for path, size, mtime, checksum
                    in map(json.loads, stream)}
    now = time.time_ns()
    restored = 0
    for path, metadata in sources():
        entry = previous.get(str(path.relative_to(root)))
        if entry and metadata.st_size == entry[0] and digest(path) == entry[2]:
            mtime = entry[1]
            restored += 1
        else:
            # Force Ninja to reevaluate edges with changed or new source inputs.
            mtime = now
        os.utime(path, ns=(metadata.st_atime_ns, mtime), follow_symlinks=False)
    print(f"Restored timestamps for {restored:,} verified Chromium inputs")
PY
}

case "$operation" in
    restore)
        mkdir -p "$src/out"
        staging=$(mktemp -d "$src/out/vos-checkpoint.XXXXXX")
        trap 'rm -rf -- "$staging"' EXIT
        tar --use-compress-program=zstd -xf "$archive" -C "$staging"
        test -s "$staging/vos-recovery/build.ninja"
        test -s "$staging/vos-recovery/.ninja_log"
        # A fresh checkout otherwise makes unchanged inputs newer than the outputs.
        source_times "$staging/vos-recovery/.vos-source-times.jsonl"
        test ! -e "$src/out/vos-recovery"
        mv -- "$staging/vos-recovery" "$src/out/vos-recovery"
        echo "Restored Chromium checkpoint ($(stat -c %s "$archive") bytes)"
        ;;
    save)
        rm -f -- "$archive"
        out="$src/out/vos-recovery"
        if [[ ! -s "$out/build.ninja" || ! -s "$out/.ninja_log" ]]; then
            echo "No completed Ninja work to save"
            exit 0
        fi
        source_times "$out/.vos-source-times.jsonl"
        partial="$archive.partial"
        trap 'rm -f -- "$partial"' EXIT
        compression_status=0
        tar --format=pax --exclude=vos-recovery/build.log -cf - -C "$src/out" vos-recovery |
            zstd -q -T2 -3 |
            head -c "$((max_bytes + 1))" > "$partial" || compression_status=$?
        bytes=$(stat -c %s "$partial")
        if (( bytes > max_bytes )); then
            echo "::warning::Compressed Chromium checkpoint exceeds 5 GB and will not be saved."
            exit 0
        fi
        if (( compression_status != 0 )); then
            exit "$compression_status"
        fi
        mv -- "$partial" "$archive"
        echo "Prepared Chromium checkpoint ($bytes bytes)"
        echo 'ready=true' >> "$GITHUB_OUTPUT"
        ;;
    *)
        echo "Unknown checkpoint operation: $operation" >&2
        exit 2
        ;;
esac
