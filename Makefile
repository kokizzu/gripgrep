.DEFAULT_GOAL := help

.PHONY: help goose goose-version goose-help build build-32 run test format format-check benchmark clean plan-source-prune apply-source-prune clean-prune-scratch install-upstream-rust-toolchain upstream-test-matrix refresh-upstream-test-matrix check-upstream-test-matrix upstream-integration-test upstream-integration-32-test upstream-workspace-test plan-clean-upstream-test-scratch clean-upstream-test-scratch

# Goose toolchain and app commands
help:
	@printf '%s\n' 'gripgrep: Goose-based recursive search' '  make goose-version  Show the installed Goose compiler version' '  make goose-help     Show Goose compiler commands' '  make build          Build build/gg' '  make build-32       Build a 32-bit Linux build/gg-i686 for portability tests' '  make run ARGS="..." Run gg with arguments' '  make test           Run focused CLI regression tests' '  make format         Format Goose source' '  make format-check   Check Goose source formatting' '  make benchmark      Compare gg with rg and grep' '  make install-upstream-rust-toolchain Install pinned Rust 1.96 for the upstream test suite' '  make upstream-test-matrix  Inventory every test built by pinned ripgrep' '  make refresh-upstream-test-matrix  Rebuild the matrix and reset run statuses' '  make check-upstream-test-matrix  Verify inventory completeness' '  make upstream-integration-test  Run all 387 upstream CLI cases against gg' '  make upstream-integration-32-test  Run the 32-bit-only upstream CLI case' '  make upstream-workspace-test  Run all upstream workspace tests including ignored cases' '  make plan-clean-upstream-test-scratch  Preview exact disposable scratch' '  make clean-upstream-test-scratch  Remove reviewed upstream test scratch' '  make plan-source-prune PLAN=/tmp/...  Preview cloned Rust source removal' '  make apply-source-prune PLAN=/tmp/... Apply the reviewed removal plan' '  make clean-prune-scratch SCRATCH=/tmp/... Remove reviewed task scratch' '  make clean          Remove the generated build/ directory'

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

GOOSE_STACK_RESERVE_32 ?= 64M

build-32:
	@GOOSE_STACK_RESERVE_32="$(GOOSE_STACK_RESERVE_32)" bash scripts/gripgrep.sh build-32 "$(OUT)"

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

# Upstream test inventory
UPSTREAM_TEST_REF ?= 3e85c6c148fdce38a99ceeb9d2780dc7b03b4a4f
UPSTREAM_TEST_MATRIX ?= UPSTREAM_TEST_MATRIX.md
UPSTREAM_TEST_SCRATCH ?= /tmp/gripgrep-upstream-tests-3e85c6c1
UPSTREAM_TEST_BINARY ?= build/gg
UPSTREAM_TEST_ROLE ?= gg

install-upstream-rust-toolchain:
	@python3 scripts/upstream_test_matrix.py install-toolchain --rust-version 1.96.0

upstream-test-matrix: install-upstream-rust-toolchain
	@python3 scripts/upstream_test_matrix.py create --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --scratch "$(UPSTREAM_TEST_SCRATCH)"

refresh-upstream-test-matrix: install-upstream-rust-toolchain
	@python3 scripts/upstream_test_matrix.py refresh --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --scratch "$(UPSTREAM_TEST_SCRATCH)"

check-upstream-test-matrix: install-upstream-rust-toolchain
	@python3 scripts/upstream_test_matrix.py check --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --scratch "$(UPSTREAM_TEST_SCRATCH)"

upstream-integration-test: build install-upstream-rust-toolchain
	@python3 scripts/upstream_test_matrix.py integration --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --scratch "$(UPSTREAM_TEST_SCRATCH)" --binary "$(UPSTREAM_TEST_BINARY)" --role "$(UPSTREAM_TEST_ROLE)"

upstream-integration-32-test: install-upstream-rust-toolchain
	@python3 scripts/upstream_test_matrix.py integration-32 --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --scratch "$(UPSTREAM_TEST_SCRATCH)" --binary "$(UPSTREAM_TEST_BINARY)" --role "$(UPSTREAM_TEST_ROLE)"

upstream-workspace-test: install-upstream-rust-toolchain
	@python3 scripts/upstream_test_matrix.py workspace-test --ref "$(UPSTREAM_TEST_REF)" --output "$(UPSTREAM_TEST_MATRIX)" --scratch "$(UPSTREAM_TEST_SCRATCH)"

plan-clean-upstream-test-scratch:
	@python3 scripts/upstream_test_matrix.py plan-clean --scratch "$(UPSTREAM_TEST_SCRATCH)"

clean-upstream-test-scratch:
	@python3 scripts/upstream_test_matrix.py clean --scratch "$(UPSTREAM_TEST_SCRATCH)"
