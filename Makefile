# Local targets never install, select an input source, or publish.
.PHONY: all app keyboard check test site test-site

all: app keyboard

app:
	./build-app.sh

keyboard:
	./build.sh

# Portable, dependency-free checks for the two JavaScript paths.
check:
	node --test tests/decoder.test.mjs tools/replay.test.mjs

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
