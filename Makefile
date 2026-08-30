SHELL := /bin/bash
VERSION := $(shell tr -d '\n' < VERSION)

.PHONY: all check test install uninstall dist deb clean

all: check test

check:
	bash -n bin/restic-linux-backup install.sh uninstall.sh packaging/build-deb.sh tests/run.sh tests/verify-units.sh
	tests/verify-units.sh

test:
	tests/run.sh

install:
	./install.sh

uninstall:
	./uninstall.sh

dist:
	git archive --format=tar.gz --prefix=restic-linux-backup-$(VERSION)/ \
		-o restic-linux-backup-$(VERSION).tar.gz HEAD

deb:
	packaging/build-deb.sh

clean:
	find . -maxdepth 1 -type f \( -name '*.deb' -o -name '*.tar.gz' \) -delete
