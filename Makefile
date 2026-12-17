# SupportOps Lab - one command per action.
# All logic lives in scripts/ so it can also be run directly with bash
# (useful on Windows/Git Bash where `make` may not be installed).

SHELL := /usr/bin/env bash
S ?=
TF_DIR := terraform

.DEFAULT_GOAL := help
.PHONY: help up down status shell inject fix verify evidence cycle \
        k8s-up k8s-down tf-plan tf-apply tf-destroy vpn-up vpn-down auth-up auth-down \
        test lint

help: ## Show targets
	@grep -E '^[a-zA-Z0-9_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-12s %s\n", $$1, $$2}'

# ---- Mode A: local Docker Compose lab ----
up: ## Build and start the local lab
	@bash scripts/lab.sh up
down: ## Stop the lab and delete its volumes
	@bash scripts/lab.sh down
status: ## Show container status
	@bash scripts/lab.sh status
shell: ## Open a shell in the toolbox container
	@bash scripts/lab.sh shell

# ---- Scenarios: make inject S=01 ----
inject: ## Inject fault for scenario S
	@bash scripts/scenario.sh inject $(S)
fix: ## Fix scenario S
	@bash scripts/scenario.sh fix $(S)
verify: ## Exit 0 if scenario S is healthy, non-zero if the fault is active
	@bash scripts/scenario.sh verify $(S)
evidence: ## Run the diagnosis commands for S and save real output to evidence/
	@bash scripts/scenario.sh evidence $(S)
cycle: ## Full acceptance run for S: verify, inject, verify, evidence, fix, verify
	@bash scripts/scenario.sh cycle $(S)

# ---- Optional local profiles ----
vpn-up: ## Start WireGuard site-to-site containers (scenario 04)
	@bash scripts/vpn.sh up
vpn-down: ## Remove WireGuard containers
	@bash scripts/vpn.sh down
auth-up: ## Start Keycloak (scenario 12)
	@bash scripts/auth.sh up
auth-down: ## Stop Keycloak
	@bash scripts/auth.sh down

# ---- Kubernetes (k3d) ----
k8s-up: ## Create k3d cluster and deploy the app
	@bash scripts/k8s.sh up
k8s-down: ## Delete the k3d cluster
	@bash scripts/k8s.sh down

# ---- Mode B: AWS via Terraform (costs money if misused; read the warning) ----
tf-plan: ## terraform init + plan
	@bash scripts/tf.sh plan
tf-apply: ## terraform apply (prints a cost warning and asks for confirmation)
	@bash scripts/tf.sh apply
tf-destroy: ## terraform destroy (removes everything Mode B created)
	@bash scripts/tf.sh destroy

# ---- Dev ----
test: ## Run API unit tests
	@cd app && python -m pytest -q
lint: ## shellcheck + compose config (same as CI)
	@bash scripts/lint.sh
