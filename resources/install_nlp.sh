#!/bin/bash -

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing additional NLP tools."

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Downloading en_core_web_sm."
python -m spacy download en_core_web_sm

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Downloading more packages."
python -c "import nltk; [nltk.download(p) for p in ['punkt','wordnet','averaged_perceptron_tagger','maxent_ne_chunker']]"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Downloading more stanzas."
python -c "import stanza; stanza.download('en')"

echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done installing additional NLP tools."
