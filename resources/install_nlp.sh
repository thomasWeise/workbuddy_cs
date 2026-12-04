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
python -c "import nltk; [nltk.download(p) for p in ['punkt','punkt_tab','wordnet','averaged_perceptron_tagger','averaged_perceptron_tagger_eng','maxent_ne_chunker','maxent_ne_chunker_tab']]"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Downloading more stanzas."
python -c "import stanza; stanza.download('en')"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing additional NLP tools."
