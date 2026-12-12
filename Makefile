SHELL := /bin/bash
OS := $(shell uname -s)
PACKAGES := zsh nvim tmux rustpad
MAC_PACKAGES := ghostty aerospace yabai skhd rex
LINUX_PACKAGES := hypr
NO_FOLD_PACKAGES := rex rustpad  # ~/.config/rex also holds files that must stay out of the repo
HOME_DIR := $(HOME)

ifeq ($(OS),Darwin)
PACKAGES += $(MAC_PACKAGES)
endif

ifeq ($(OS),Linux)
PACKAGES += $(LINUX_PACKAGES)
endif

.PHONY: install restow unstow

install:
	@./bootstrap.sh

restow:
	@echo "Restowing packages..."
	@stow -vDt $(HOME_DIR) $(PACKAGES) || true
	@stow -vSt $(HOME_DIR) $(filter-out $(NO_FOLD_PACKAGES),$(PACKAGES))
	@stow -vS --no-folding -t $(HOME_DIR) $(filter $(NO_FOLD_PACKAGES),$(PACKAGES))

unstow:
	@echo "Unstowing packages..."
	@stow -vDt $(HOME_DIR) $(PACKAGES) || true
