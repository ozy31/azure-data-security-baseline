DIRS := terraform/modules/key-vault terraform/modules/storage terraform/modules/postgres terraform/modules/policy terraform/modules/data-lake terraform/modules/sql terraform/modules/event-hubs terraform/modules/databricks terraform/modules/defender terraform/modules/alerts terraform/examples/complete terraform/examples/lakehouse

.PHONY: all fmt validate lint scan aliases

all: fmt validate lint scan

fmt:
	terraform fmt -check -recursive terraform

validate:
	@for d in $(DIRS); do echo "== $$d"; (cd $$d && terraform init -backend=false -input=false >/dev/null && terraform validate) || exit 1; done

lint:
	tflint --init --config $(CURDIR)/.tflint.hcl
	@for d in $(DIRS); do tflint --chdir=$$d --config=$(CURDIR)/.tflint.hcl || exit 1; done

scan:
	checkov -d terraform --framework terraform --quiet --compact

# Needs `az login`. Confirms every policy alias exists in Azure.
aliases:
	./hack/check-aliases.sh
