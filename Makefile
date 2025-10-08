.PHONY: help setup verify-aws clean clean-cache scan-all scan-s3 scan-security-groups scan-unencrypted-volumes scan-iam-keys tag-dry-run tag-non-compliant remove-tags show-results show-cache report

# Default target
.DEFAULT_GOAL := help

# Color output
BLUE := \033[0;34m
GREEN := \033[0;32m
YELLOW := \033[0;33m
RED := \033[0;31m
NC := \033[0m # No Color

# Configuration
PYTHON := python3
VENV := venv
CUSTODIAN := custodian
OUTPUT_DIR := outputs
POLICY_DIR := policies

help: ## Show this help message
	@echo "$(BLUE)Cloud Custodian Security Training - Available Commands$(NC)"
	@echo ""
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  $(GREEN)%-25s$(NC) %s\n", $$1, $$2}'
	@echo ""
	@echo "$(YELLOW)Quick Start:$(NC)"
	@echo "  1. make setup              # Install Cloud Custodian"
	@echo "  2. make verify-aws         # Verify AWS credentials"
	@echo "  3. make scan-all           # Run all detection policies"
	@echo "  4. make show-results       # View scan results"
	@echo ""

## Setup Commands

setup: ## Install Cloud Custodian and dependencies
	@echo "$(BLUE)Setting up Cloud Custodian...$(NC)"
	@if [ ! -d "$(VENV)" ]; then \
		echo "Creating virtual environment..."; \
		$(PYTHON) -m venv $(VENV); \
	fi
	@echo "Activating virtual environment and installing dependencies..."
	@. $(VENV)/bin/activate && pip install --upgrade pip && pip install c7n c7n-org
	@echo "$(GREEN)✓ Setup complete!$(NC)"
	@echo "$(YELLOW)Activate the virtual environment with: source $(VENV)/bin/activate$(NC)"

verify-aws: ## Verify AWS credentials are configured
	@echo "$(BLUE)Verifying AWS credentials...$(NC)"
	@if ! command -v aws > /dev/null; then \
		echo "$(RED)✗ AWS CLI is not installed$(NC)"; \
		echo "Install it from: https://aws.amazon.com/cli/"; \
		exit 1; \
	fi
	@aws sts get-caller-identity && echo "$(GREEN)✓ AWS credentials verified!$(NC)" || (echo "$(RED)✗ AWS credentials not configured. Run: aws configure$(NC)" && exit 1)

## Scanning Commands

scan-all: ## Run all detection policies
	@echo "$(BLUE)Running all security detection policies...$(NC)"
	@mkdir -p $(OUTPUT_DIR)
	@for policy_file in $(POLICY_DIR)/01-detection/*.yml; do \
		echo "$(YELLOW)Running policy: $$policy_file$(NC)"; \
		$(CUSTODIAN) run -s $(OUTPUT_DIR) $$policy_file || true; \
	done
	@echo "$(GREEN)✓ All scans complete! Check $(OUTPUT_DIR) for results$(NC)"

scan-s3: ## Scan for publicly accessible S3 buckets
	@echo "$(BLUE)Scanning for public S3 buckets...$(NC)"
	@mkdir -p $(OUTPUT_DIR)
	@$(CUSTODIAN) run -s $(OUTPUT_DIR) $(POLICY_DIR)/01-detection/s3-public-buckets.yml
	@echo "$(GREEN)✓ S3 scan complete!$(NC)"

scan-security-groups: ## Scan for overly permissive security groups
	@echo "$(BLUE)Scanning for overly permissive security groups...$(NC)"
	@mkdir -p $(OUTPUT_DIR)
	@$(CUSTODIAN) run -s $(OUTPUT_DIR) $(POLICY_DIR)/01-detection/ec2-security-groups.yml
	@echo "$(GREEN)✓ Security group scan complete!$(NC)"

scan-unencrypted-volumes: ## Scan for unencrypted EBS volumes
	@echo "$(BLUE)Scanning for unencrypted EBS volumes...$(NC)"
	@mkdir -p $(OUTPUT_DIR)
	@$(CUSTODIAN) run -s $(OUTPUT_DIR) $(POLICY_DIR)/01-detection/unencrypted-volumes.yml
	@echo "$(GREEN)✓ EBS volume scan complete!$(NC)"

scan-iam-keys: ## Scan for old IAM access keys
	@echo "$(BLUE)Scanning for old IAM access keys...$(NC)"
	@mkdir -p $(OUTPUT_DIR)
	@$(CUSTODIAN) run -s $(OUTPUT_DIR) $(POLICY_DIR)/01-detection/iam-access-keys.yml
	@echo "$(GREEN)✓ IAM access key scan complete!$(NC)"

## Tagging Commands

tag-dry-run: ## Preview tagging non-compliant resources (dry run)
	@echo "$(BLUE)Running tagging policy in DRY RUN mode...$(NC)"
	@echo "$(YELLOW)This will show what WOULD be tagged without making changes$(NC)"
	@mkdir -p $(OUTPUT_DIR)
	@$(CUSTODIAN) run -s $(OUTPUT_DIR) --dryrun $(POLICY_DIR)/02-tagging/tag-non-compliant.yml
	@echo "$(GREEN)✓ Dry run complete! Review results in $(OUTPUT_DIR)$(NC)"

tag-non-compliant: ## Tag non-compliant resources (APPLIES TAGS)
	@echo "$(YELLOW)⚠️  WARNING: This will apply tags to non-compliant resources$(NC)"
	@echo "Press Ctrl+C to cancel, or Enter to continue..."
	@read confirmation
	@echo "$(BLUE)Tagging non-compliant resources...$(NC)"
	@mkdir -p $(OUTPUT_DIR)
	@$(CUSTODIAN) run -s $(OUTPUT_DIR) $(POLICY_DIR)/02-tagging/tag-non-compliant.yml
	@echo "$(GREEN)✓ Tagging complete!$(NC)"

remove-tags: ## Remove compliance tags (for testing/cleanup)
	@echo "$(YELLOW)⚠️  This will remove ComplianceStatus tags from resources$(NC)"
	@echo "Press Ctrl+C to cancel, or Enter to continue..."
	@read confirmation
	@echo "$(BLUE)Removing compliance tags...$(NC)"
	@aws resourcegroupstaggingapi get-resources \
		--tag-filters Key=ComplianceStatus \
		--query 'ResourceTagMappingList[].ResourceARN' \
		--output text | xargs -I {} aws resourcegroupstaggingapi untag-resources \
		--resource-arn-list {} \
		--tag-keys ComplianceStatus ComplianceReason ComplianceDate 2>/dev/null || echo "$(YELLOW)Note: No tagged resources found or insufficient permissions$(NC)"
	@echo "$(GREEN)✓ Tags removed$(NC)"

## Results and Reporting Commands

show-results: ## Display summary of scan results
	@echo "$(BLUE)Scan Results Summary$(NC)"
	@echo "===================="
	@if [ -d "$(OUTPUT_DIR)" ]; then \
		for dir in $(OUTPUT_DIR)/*; do \
			if [ -d "$$dir" ]; then \
				policy_name=$$(basename $$dir); \
				if [ -f "$$dir/resources.json" ]; then \
					count=$$(cat $$dir/resources.json | $(PYTHON) -c "import sys, json; print(len(json.load(sys.stdin)))" 2>/dev/null || echo "0"); \
					if [ "$$count" -gt 0 ]; then \
						echo "$(RED)✗ $$policy_name: $$count resources found$(NC)"; \
					else \
						echo "$(GREEN)✓ $$policy_name: No issues found$(NC)"; \
					fi; \
				fi; \
			fi; \
		done \
	else \
		echo "$(YELLOW)No results found. Run 'make scan-all' first.$(NC)"; \
	fi
	@echo ""

show-cache: ## Show custodian cache contents
	@echo "$(BLUE)Custodian Cache Contents$(NC)"
	@echo "========================"
	@if [ -d ".custodian" ]; then \
		du -sh .custodian 2>/dev/null || echo "Cache directory exists but is empty"; \
		echo ""; \
		echo "Cache structure:"; \
		find .custodian -type f -name "*.json" -o -name "*.log" 2>/dev/null | head -20 || echo "No cache files found"; \
	else \
		echo "$(YELLOW)No cache directory found. Run a policy first.$(NC)"; \
	fi
	@echo ""

report: ## Generate detailed compliance report
	@echo "$(BLUE)Generating Compliance Report$(NC)"
	@echo "============================="
	@echo ""
	@echo "Report Date: $$(date)" > compliance-report.txt
	@echo "AWS Account: $$(aws sts get-caller-identity --query Account --output text 2>/dev/null || echo 'Unknown')" >> compliance-report.txt
	@echo "" >> compliance-report.txt
	@echo "Findings:" >> compliance-report.txt
	@echo "---------" >> compliance-report.txt
	@if [ -d "$(OUTPUT_DIR)" ]; then \
		for dir in $(OUTPUT_DIR)/*; do \
			if [ -d "$$dir" ]; then \
				policy_name=$$(basename $$dir); \
				if [ -f "$$dir/resources.json" ]; then \
					count=$$(cat $$dir/resources.json | $(PYTHON) -c "import sys, json; print(len(json.load(sys.stdin)))" 2>/dev/null || echo "0"); \
					echo "- $$policy_name: $$count resources" >> compliance-report.txt; \
				fi; \
			fi; \
		done \
	fi
	@cat compliance-report.txt
	@echo ""
	@echo "$(GREEN)✓ Report saved to compliance-report.txt$(NC)"

## Cleanup Commands

clean-cache: ## Clean custodian cache
	@echo "$(YELLOW)Cleaning custodian cache...$(NC)"
	@rm -rf .custodian
	@echo "$(GREEN)✓ Cache cleaned$(NC)"

clean: ## Clean cache and output directories
	@echo "$(YELLOW)Cleaning all generated files...$(NC)"
	@rm -rf .custodian $(OUTPUT_DIR) compliance-report.txt
	@echo "$(GREEN)✓ Cleanup complete$(NC)"

## Advanced Commands

validate-policies: ## Validate all policy files syntax
	@echo "$(BLUE)Validating policy files...$(NC)"
	@for policy_file in $(POLICY_DIR)/*/*.yml; do \
		echo "Validating $$policy_file..."; \
		$(CUSTODIAN) validate $$policy_file || exit 1; \
	done
	@echo "$(GREEN)✓ All policies are valid$(NC)"

list-resources: ## List all AWS resources that can be managed
	@echo "$(BLUE)Available AWS resource types:$(NC)"
	@$(CUSTODIAN) schema aws --help | grep "^  aws\." | sort

create-policy: ## Create a new policy from template (usage: make create-policy NAME=my-policy)
	@if [ -z "$(NAME)" ]; then \
		echo "$(RED)Error: NAME is required. Usage: make create-policy NAME=my-policy$(NC)"; \
		exit 1; \
	fi
	@mkdir -p $(POLICY_DIR)/01-detection
	@echo "policies:" > $(POLICY_DIR)/01-detection/$(NAME).yml
	@echo "  - name: $(NAME)" >> $(POLICY_DIR)/01-detection/$(NAME).yml
	@echo "    resource: aws.ec2" >> $(POLICY_DIR)/01-detection/$(NAME).yml
	@echo "    description: TODO - Add description" >> $(POLICY_DIR)/01-detection/$(NAME).yml
	@echo "    filters:" >> $(POLICY_DIR)/01-detection/$(NAME).yml
	@echo "      - type: value" >> $(POLICY_DIR)/01-detection/$(NAME).yml
	@echo "        key: State.Name" >> $(POLICY_DIR)/01-detection/$(NAME).yml
	@echo "        value: running" >> $(POLICY_DIR)/01-detection/$(NAME).yml
	@echo "$(GREEN)✓ Created policy template: $(POLICY_DIR)/01-detection/$(NAME).yml$(NC)"

install-check: ## Check if all dependencies are installed
	@echo "$(BLUE)Checking dependencies...$(NC)"
	@command -v $(PYTHON) >/dev/null 2>&1 || (echo "$(RED)✗ Python 3 not found$(NC)" && exit 1)
	@command -v aws >/dev/null 2>&1 || (echo "$(RED)✗ AWS CLI not found$(NC)" && exit 1)
	@. $(VENV)/bin/activate && command -v $(CUSTODIAN) >/dev/null 2>&1 || (echo "$(RED)✗ Cloud Custodian not installed. Run: make setup$(NC)" && exit 1)
	@echo "$(GREEN)✓ All dependencies installed$(NC)"
