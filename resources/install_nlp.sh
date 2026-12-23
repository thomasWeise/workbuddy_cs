#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

log "Now installing additional NLP tools."

log "Downloading en_core_web_sm."
python -m spacy download en_core_web_sm

log "Downloading more packages."
python - <<'PY'
import sys

import nltk

packages = [
    "punkt",
    "punkt_tab",
    "wordnet",
    "averaged_perceptron_tagger",
    "averaged_perceptron_tagger_eng",
    "maxent_ne_chunker",
    "maxent_ne_chunker_tab",
]

failed = []
for package in packages:
    kwargs = {"extract": True} if package == "wordnet" else {}
    if not nltk.download(package, **kwargs):
        failed.append(package)

if failed:
    print(f"Failed to download NLTK resources: {', '.join(failed)}", file=sys.stderr)
    sys.exit(1)
PY

log "Done installing additional NLP tools."
