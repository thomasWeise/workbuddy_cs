#!/bin/bash -

# Turn on strict error handling, so that the script fails as soon as something goes wrong.
set -o pipefail  # trace ERR through pipes
set -o errtrace  # trace ERR through 'time command' and other functions
set -o nounset   # set -u : exit the script if you try to use an uninitialized variable
set -o errexit   # set -e : exit the script if any statement returns a non-true return value

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing additional NLP tools."

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Downloading en_core_web_sm."
python -m spacy download en_core_web_sm

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Downloading more packages."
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

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Downloading more stanzas."
python - <<'PY'
import sys
import stanza

# stanza.download() returns a non-empty list of downloaded resources on success.
downloaded = stanza.download("en")
if not downloaded:
    print("Failed to download Stanza models for English.", file=sys.stderr)
    sys.exit(1)
PY

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing additional NLP tools."
