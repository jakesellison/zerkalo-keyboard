# Local targets never install, select an input source, or publish.
.PHONY: all app keyboard check test site test-site test-messages

all: app keyboard

app:
	./build-app.sh

keyboard:
	./build.sh

# Portable, dependency-free checks for the two JavaScript paths.
check:
	node --test tests/decoder.test.mjs tools/replay.test.mjs

# Optional, private sentence review. No excerpts are copied into the binary.
test-messages:
	mkdir -p build/cache build/Private/MessageReview
	cp engine/words.txt engine/context.json engine/engine.js build/Private/MessageReview/
	cat tools/legacy-review.js >> build/Private/MessageReview/engine.js
	swiftc -module-cache-path build/cache engine/Core.swift engine/Settings.swift engine/PersonalWord.swift engine/WordChoices.swift engine/ChoiceFeedback.swift tools/SentencePlan.swift tools/MessageRegression.swift -o build/Private/MessageReview/check
	build/Private/MessageReview/check --lab-test

# Native UI tests need a logged-in Mac. Run them sequentially.
test: check all
	./test-native.sh
	./build-app.sh --test-app
	./build-app.sh --test
	swift -module-cache-path build/cache tests/Icons.swift

site:
	python3 site/make.py
	node site/worker.mjs

test-site: site
	mkdir -p build
	node tests/webtest.cjs
