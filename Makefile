DIRS := terraform/modules/key-vault terraform/modules/storage terraform/modules/postgres terraform/modules/policy terraform/modules/data-lake terraform/modules/sql terraform/modules/event-hubs terraform/modules/databricks terraform/modules/defender terraform/modules/alerts terraform/modules/private-dns terraform/modules/customer-keys terraform/modules/purview terraform/modules/backup terraform/examples/complete terraform/examples/lakehouse

.PHONY: all fmt validate test lint scan coverage aliases

all: coverage fmt validate test lint scan

fmt:
	terraform fmt -check -recursive terraform

validate:
	@for d in $(DIRS); do echo "== $$d"; (cd $$d && terraform init -backend=false -input=false >/dev/null && terraform validate) || exit 1; done

# Plan-only tests with a mocked azurerm provider: no credentials needed.
test:
	@for d in $(DIRS); do if [ -d $$d/tests ]; then echo "== $$d"; (cd $$d && terraform init -backend=false -input=false >/dev/null && terraform test) || exit 1; fi; done

lint:
	tflint --init --config $(CURDIR)/.tflint.hcl
	@for d in $(DIRS); do tflint --chdir=$$d --config=$(CURDIR)/.tflint.hcl || exit 1; done

scan:
	checkov -d terraform --framework terraform --external-checks-dir .checkov --quiet --compact

coverage:
	./hack/check-matrix.sh
	./hack/check-docs.sh
	./hack/check-provider-pins.sh
	./hack/check-backup-coverage.sh

# Needs `az login`. Confirms every policy alias exists in Azure.
aliases:
	./hack/check-aliases.sh
