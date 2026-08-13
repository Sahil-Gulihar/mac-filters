.PHONY: test preview generate-filters install

test:
	swift test

generate-filters:
	swift scripts/generate-preview-filters.swift

preview: generate-filters
	./scripts/run-preview.sh

install:
	chmod +x scripts/install-macsnap.sh
	./scripts/install-macsnap.sh
