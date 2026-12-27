SHELL := /bin/bash

PACKAGE ?= tenant-stack
XRD_DIR := apis/tenantstacks
COMPOSITION := $(XRD_DIR)/composition.yaml
DEFINITION := $(XRD_DIR)/definition.yaml
CONFIGURATION := $(XRD_DIR)/configuration.yaml
EXAMPLE_DEFAULT := examples/tenantstacks/standard.yaml
RENDER_TESTS := $(wildcard tests/test-*)
E2E_TESTS := $(wildcard tests/e2etest-*)

clean:
	rm -rf _output
	rm -rf .up
	rm -f $(CONFIGURATION)

build:
	up project build

generate-configuration:
	@set -euo pipefail; \
	hops validate generate-configuration --path . --api-path "$(XRD_DIR)"

# Examples list — mirrors GitHub Actions workflow.
# Format: example_path::observed_resources_path (observed_resources_path optional).
EXAMPLES := \
    examples/tenantstacks/minimal.yaml:: \
    examples/tenantstacks/standard.yaml:: \
    examples/tenantstacks/with-auth.yaml:: \
    examples/tenantstacks/with-jwt-auth.yaml::

render\:all:
	@tmpdir=$$(mktemp -d); \
	pids=""; \
	for entry in $(EXAMPLES); do \
		example=$${entry%%::*}; \
		observed=$${entry#*::}; \
		outfile="$$tmpdir/$$(echo $$entry | tr '/:' '__')"; \
		( \
			if [ -n "$$observed" ]; then \
				echo "=== Rendering $$example with observed-resources $$observed ==="; \
				up composition render --xrd=$(DEFINITION) $(COMPOSITION) $$example --observed-resources=$$observed; \
			else \
				echo "=== Rendering $$example ==="; \
				up composition render --xrd=$(DEFINITION) $(COMPOSITION) $$example; \
			fi; \
			echo "" \
		) > "$$outfile" 2>&1 & \
		pids="$$pids $$!:$$outfile"; \
	done; \
	failed=0; \
	for pair in $$pids; do \
		pid=$${pair%%:*}; \
		outfile=$${pair#*:}; \
		if ! wait $$pid; then failed=1; fi; \
		cat "$$outfile"; \
	done; \
	rm -rf "$$tmpdir"; \
	exit $$failed

validate\:all: generate-configuration
	@tmpdir=$$(mktemp -d); \
	pids=""; \
	for entry in $(EXAMPLES); do \
		example=$${entry%%::*}; \
		observed=$${entry#*::}; \
		outfile="$$tmpdir/$$(echo $$entry | tr '/:' '__')"; \
		( \
			if [ -n "$$observed" ]; then \
				echo "=== Validating $$example with observed-resources $$observed ==="; \
				up composition render --xrd=$(DEFINITION) $(COMPOSITION) $$example \
					--observed-resources=$$observed --include-full-xr --quiet | \
					crossplane beta validate $(XRD_DIR) --error-on-missing-schemas -; \
			else \
				echo "=== Validating $$example ==="; \
				up composition render --xrd=$(DEFINITION) $(COMPOSITION) $$example \
					--include-full-xr --quiet | \
					crossplane beta validate $(XRD_DIR) --error-on-missing-schemas -; \
			fi; \
			echo "" \
		) > "$$outfile" 2>&1 & \
		pids="$$pids $$!:$$outfile"; \
	done; \
	failed=0; \
	for pair in $$pids; do \
		pid=$${pair%%:*}; \
		outfile=$${pair#*:}; \
		if ! wait $$pid; then failed=1; fi; \
		cat "$$outfile"; \
	done; \
	rm -rf "$$tmpdir"; \
	exit $$failed

.PHONY: render validate generate-configuration
render: ; @$(MAKE) 'render:all'
validate: ; @$(MAKE) generate-configuration 'validate:all'

render\:%:
	@example="examples/tenantstacks/$*.yaml"; \
	up composition render --xrd=$(DEFINITION) $(COMPOSITION) $$example

validate\:%: generate-configuration
	@example="examples/tenantstacks/$*.yaml"; \
	up composition render --xrd=$(DEFINITION) $(COMPOSITION) $$example \
		--include-full-xr --quiet | \
		crossplane beta validate $(XRD_DIR) --error-on-missing-schemas -

test:
	@if [ -z "$(RENDER_TESTS)" ]; then echo "No render tests found (tests/test-*). Skipping."; else up test run $(RENDER_TESTS); fi
	@echo "=== Asserting jwtAuth disabled renders no Istio policies ==="
	@if up composition render --xrd=$(DEFINITION) $(COMPOSITION) examples/tenantstacks/with-auth.yaml | \
		grep -Eq 'kind: (RequestAuthentication|AuthorizationPolicy)|name: capsule-proxy-request-authentication|name: capsule-proxy-authorization-policy'; then \
		echo "jwtAuth disabled unexpectedly rendered Istio policies"; \
		exit 1; \
	fi
	@echo "=== Asserting jwtAuth enabled without issuer fails render ==="
	@mkdir -p .tmp; \
	printf '%s\n' \
		'apiVersion: hops.ops.com.ai/v1alpha1' \
		'kind: TenantStack' \
		'metadata:' \
		'  name: tenant' \
		'  namespace: default' \
		'spec:' \
		'  clusterName: my-cluster' \
		'  capsule:' \
		'    proxy:' \
		'      enabled: true' \
		'      jwtAuth:' \
		'        enabled: true' \
		> .tmp/missing-issuer.yaml; \
	if up composition render --xrd=$(DEFINITION) $(COMPOSITION) .tmp/missing-issuer.yaml >.tmp/missing-issuer.out 2>&1; then \
		echo "expected render to fail when jwtAuth.enabled has no issuer"; \
		cat .tmp/missing-issuer.out; \
		rm -f .tmp/missing-issuer.yaml .tmp/missing-issuer.out; \
		exit 1; \
	fi; \
	rm -f .tmp/missing-issuer.yaml .tmp/missing-issuer.out

e2e:
	up test run $(E2E_TESTS) --e2e

publish:
	@if [ -z "$(tag)" ]; then echo "Error: tag is not set. Usage: make publish tag=<version>"; exit 1; fi
	up project build --push --tag $(tag)
