.DEFAULT_GOAL := help

.PHONY: help goose goose-version goose-help build run test format format-check benchmark clean plan-source-prune apply-source-prune clean-prune-scratch

# Goose toolchain and app commands
help:
	@printf '%s\n' 'gripgrep: Goose-based recursive search' '  make goose-version  Show the installed Goose compiler version' '  make goose-help     Show Goose compiler commands' '  make build          Build build/gg' '  make run ARGS="..." Run gg with arguments' '  make test           Run focused CLI regression tests' '  make format         Format Goose source' '  make format-check   Check Goose source formatting' '  make benchmark      Compare gg with rg and grep' '  make plan-source-prune PLAN=/tmp/...  Preview cloned Rust source removal' '  make apply-source-prune PLAN=/tmp/... Apply the reviewed removal plan' '  make clean-prune-scratch SCRATCH=/tmp/... Remove reviewed task scratch' '  make clean          Remove the generated build/ directory'

goose-version:
	@bash scripts/gripgrep.sh version

goose-help:
	@bash scripts/gripgrep.sh help

goose:
	@test -n "$(ARGS)" || (printf '%s\n' 'Usage: make goose ARGS="help [topic]"' >&2; exit 2)
	@bash scripts/gripgrep.sh goose $(ARGS)

# Application lifecycle
build:
	@bash scripts/gripgrep.sh build "$(OUT)"

run:
	@test -n "$(ARGS)" || (printf '%s\n' 'Usage: make run ARGS="PATTERN [PATH ...]"' >&2; exit 2)
	@bash scripts/gripgrep.sh run $(ARGS)

test:
	@bash scripts/test.sh

format:
	@bash scripts/gripgrep.sh goose format src/gripgrep.goose

format-check:
	@bash scripts/gripgrep.sh goose format --check src/gripgrep.goose

# Performance comparison
benchmark:
	@bash scripts/benchmark.sh

clean:
	@bash scripts/gripgrep.sh clean

# Upstream conversion
plan-source-prune:
	@test -n "$(PLAN)" || (printf '%s\n' 'Usage: make plan-source-prune PLAN=/tmp/private-plan' >&2; exit 2)
	@bash scripts/prune-upstream.sh plan "$(PLAN)"

apply-source-prune:
	@test -n "$(PLAN)" || (printf '%s\n' 'Usage: make apply-source-prune PLAN=/tmp/private-plan' >&2; exit 2)
	@bash scripts/prune-upstream.sh apply "$(PLAN)"

clean-prune-scratch:
	@test -n "$(SCRATCH)" || (printf '%s\n' 'Usage: make clean-prune-scratch SCRATCH=/tmp/gripgrep-prune.task-id' >&2; exit 2)
	@bash scripts/prune-upstream.sh clean "$(SCRATCH)"
