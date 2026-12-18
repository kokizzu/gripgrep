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
