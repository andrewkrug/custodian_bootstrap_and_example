# Cloud Custodian Security Training

A hands-on learning project to teach Cloud Custodian fundamentals for identifying and remediating cloud security misconfigurations.

## Table of Contents

- [What is Cloud Custodian?](#what-is-cloud-custodian)
- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Project Structure](#project-structure)
- [Quick Start](#quick-start)
- [Understanding the Custodian Cache](#understanding-the-custodian-cache)
- [Step-by-Step Tutorial](#step-by-step-tutorial)
- [Policy Examples Explained](#policy-examples-explained)
- [Best Practices](#best-practices)
- [Troubleshooting](#troubleshooting)
- [Additional Resources](#additional-resources)

## What is Cloud Custodian?

Cloud Custodian is an open-source, rules-based cloud security, compliance, and governance tool that enables you to:

- **Detect** misconfigurations and security issues across cloud resources
- **Report** on compliance status and generate audit trails
- **Remediate** issues automatically or via manual approval workflows
- **Tag** non-compliant resources for tracking and accountability

It works across AWS, Azure, and GCP using a simple YAML-based policy language.

## Prerequisites

- **Python 3.8+** installed
- **AWS Account** with credentials configured
- **AWS CLI** configured with appropriate credentials (`aws configure`)
- Basic understanding of cloud resources (EC2, S3, RDS, etc.)
- Permissions to read cloud resources (ReadOnly access minimum)

## Installation

### Option 1: Using pip (Recommended)

```bash
# Create a virtual environment
python3 -m venv venv
source venv/bin/activate  # On Windows: venv\Scripts\activate

# Install Cloud Custodian
pip install c7n c7n-org

# Verify installation
custodian version
```

### Option 2: Using the Makefile

```bash
make setup
```

## Project Structure

```
.
├── README.md                          # This file
├── Makefile                           # Helper commands for common tasks
├── LICENSE                            # MIT License
├── policies/
│   ├── 01-detection/                  # Detection-only policies
│   │   ├── s3-public-buckets.yml     # Find publicly accessible S3 buckets
│   │   ├── ec2-security-groups.yml   # Find overly permissive security groups
│   │   ├── unencrypted-volumes.yml   # Find unencrypted EBS volumes
│   │   └── iam-access-keys.yml       # Find old IAM access keys
│   ├── 02-tagging/                    # Policies that tag non-compliant resources
│   │   └── tag-non-compliant.yml     # Tag resources that fail compliance
│   └── 03-remediation/                # Advanced remediation policies (optional)
│       └── auto-remediate.yml         # Example auto-remediation policies
├── outputs/                           # Policy execution results (created automatically)
└── .custodian/                        # Cache directory (created automatically)
```

## Quick Start

### 1. Verify AWS Credentials

```bash
make verify-aws
```

### 2. Run Your First Security Scan

Detect publicly accessible S3 buckets:

```bash
make scan-s3
```

### 3. View Results

```bash
make show-results
```

## Understanding the Custodian Cache

### What is the Cache?

When Cloud Custodian runs, it stores metadata about resources in a **cache directory** (`.custodian/` by default). This cache:

- **Speeds up subsequent runs** by avoiding redundant API calls
- **Stores resource state** at the time of policy execution
- **Contains metadata** used for filtering and reporting
- **Persists results** of policy evaluations

### Cache Structure

```
.custodian/
└── <policy-name>/
    ├── resources.json       # Resources that matched the policy filters
    ├── metadata.json        # Policy execution metadata
    └── custodian-run.log   # Execution logs
```

### Working with the Cache

**View cache contents:**
```bash
make show-cache
```

**Clean the cache:**
```bash
make clean-cache
```

**When to clean the cache:**
- After making significant policy changes
- When you want fresh resource data
- If cache appears corrupted or stale

**Cache retention:**
The cache is safe to delete anytime. Cloud Custodian will rebuild it on the next run.

## Step-by-Step Tutorial

### Step 1: Understand Cloud Custodian Policies

A Cloud Custodian policy has three main components:

```yaml
policies:
  - name: policy-name               # Unique identifier
    resource: aws.ec2               # Resource type to evaluate
    filters:                        # Criteria for matching resources
      - type: security-group
        key: IpProtocol
        value: "-1"
    actions:                        # What to do with matched resources
      - type: tag
        key: SecurityRisk
        value: "overly-permissive"
```

### Step 2: Run Detection Policies

Start with **detection-only** policies to understand your environment without making changes.

**Find unencrypted EBS volumes:**
```bash
make scan-unencrypted-volumes
```

**Find overly permissive security groups:**
```bash
make scan-security-groups
```

**Find old IAM access keys:**
```bash
make scan-iam-keys
```

### Step 3: Analyze Results

Results are stored in `outputs/<policy-name>/resources.json`:

```bash
# View resources found by a policy
cat outputs/unencrypted-ebs-volumes/resources.json | jq '.'

# Count how many resources were found
cat outputs/unencrypted-ebs-volumes/resources.json | jq 'length'

# Extract specific fields
cat outputs/unencrypted-ebs-volumes/resources.json | jq '.[].VolumeId'
```

### Step 4: Tag Non-Compliant Resources

Instead of immediate remediation, **tag resources** for review:

```bash
# DRY RUN: See what would be tagged
make tag-dry-run

# APPLY TAGS: Actually tag non-compliant resources
make tag-non-compliant
```

This adds tags like:
- `ComplianceStatus: non-compliant`
- `ComplianceReason: unencrypted-volume`
- `ComplianceDate: 2025-10-08`

### Step 5: Review Tagged Resources

```bash
# List all resources tagged as non-compliant
aws resourcegroupstaggingapi get-resources \
  --tag-filters Key=ComplianceStatus,Values=non-compliant
```

### Step 6: Generate Reports

```bash
# Generate a summary report
make report
```

### Step 7: Clean Up (Optional)

```bash
# Remove tags from resources (for testing)
make remove-tags

# Clean cache and outputs
make clean
```

## Policy Examples Explained

### 1. Public S3 Buckets Detection

**File:** `policies/01-detection/s3-public-buckets.yml`

```yaml
policies:
  - name: s3-public-access-buckets
    resource: aws.s3
    filters:
      - or:
          - type: cross-account
          - type: global-grants
    actions:
      - type: notify
        to:
          - security@example.com
        subject: "Public S3 Bucket Detected"
```

**What it does:**
- Scans all S3 buckets in your account
- Identifies buckets with public access via ACLs or bucket policies
- Can notify security team (when email action is configured)

### 2. Overly Permissive Security Groups

**File:** `policies/01-detection/ec2-security-groups.yml`

**What it does:**
- Finds security groups allowing traffic from 0.0.0.0/0 on sensitive ports
- Common risks: SSH (22), RDP (3389), databases (3306, 5432, 1433)
- Generates list of at-risk resources

### 3. Unencrypted EBS Volumes

**File:** `policies/01-detection/unencrypted-volumes.yml`

**What it does:**
- Identifies EBS volumes without encryption enabled
- Critical for compliance (HIPAA, PCI-DSS, SOC2)
- Lists volumes that should be replaced with encrypted versions

### 4. Old IAM Access Keys

**File:** `policies/01-detection/iam-access-keys.yml`

**What it does:**
- Finds IAM access keys older than 90 days
- Security best practice: rotate keys regularly
- Helps identify stale or forgotten credentials

### 5. Tagging Non-Compliant Resources

**File:** `policies/02-tagging/tag-non-compliant.yml`

**What it does:**
- Runs multiple compliance checks
- Tags failing resources with metadata
- Enables tracking and reporting via AWS Resource Groups

## Best Practices

### 1. Always Test with Dry Run First

```bash
custodian run -s outputs --dryrun policies/policy.yml
```

### 2. Start with Detection, Not Remediation

- Understand your environment first
- Review results with your team
- Build confidence before enabling auto-remediation

### 3. Use Specific Resource Filters

Avoid overly broad policies that might match unintended resources:

```yaml
# BAD: Too broad
filters:
  - type: value
    key: tag:Environment
    value: absent

# GOOD: Specific and intentional
filters:
  - type: value
    key: tag:Environment
    value: absent
  - type: value
    key: tag:ManagedBy
    value: terraform
```

### 4. Implement Change Control

- Version control your policies (Git)
- Review policy changes in pull requests
- Test in non-production accounts first

### 5. Monitor Custodian Execution

- Set up CloudWatch or logging for policy runs
- Track metrics: resources scanned, actions taken, errors
- Alert on unexpected behavior

### 6. Document Your Policies

Add descriptions and annotations:

```yaml
policies:
  - name: unencrypted-volumes
    description: |
      Identifies EBS volumes without encryption.
      Required for SOC2 compliance.
      Owner: Security Team
      Severity: High
    resource: aws.ebs
```

### 7. Use Resource Groups for Tagged Resources

After tagging non-compliant resources, create Resource Groups in AWS Console:
- Filter by `ComplianceStatus: non-compliant`
- Track remediation progress
- Generate executive reports

## Troubleshooting

### Issue: "No module named 'c7n'"

**Solution:** Activate your virtual environment
```bash
source venv/bin/activate  # On Windows: venv\Scripts\activate
```

### Issue: "Unable to locate credentials"

**Solution:** Configure AWS credentials
```bash
aws configure
# Or set environment variables:
export AWS_ACCESS_KEY_ID=your_key
export AWS_SECRET_ACCESS_KEY=your_secret
export AWS_DEFAULT_REGION=us-east-1
```

### Issue: "AccessDenied" errors

**Solution:** Ensure your IAM user/role has sufficient permissions
```bash
# Minimum required: ReadOnlyAccess policy
# For tagging: Additional tag:TagResources permission
```

### Issue: Policy matches no resources

**Troubleshooting steps:**
1. Check if resources exist: `aws ec2 describe-instances`
2. Verify region: `aws configure get region`
3. Run with debug logging: `custodian run -v -s outputs policies/policy.yml`
4. Review filters in policy file

### Issue: Cache seems stale

**Solution:** Clear cache and re-run
```bash
make clean-cache
make scan-all
```

## Additional Resources

### Official Documentation

- [Cloud Custodian Docs](https://cloudcustodian.io/docs/)
- [Policy Reference](https://cloudcustodian.io/docs/aws/resources/index.html)
- [Filter Reference](https://cloudcustodian.io/docs/filters.html)
- [Action Reference](https://cloudcustodian.io/docs/actions.html)

### Community

- [GitHub Repository](https://github.com/cloud-custodian/cloud-custodian)
- [Gitter Chat](https://gitter.im/cloud-custodian/cloud-custodian)
- [Stack Overflow](https://stackoverflow.com/questions/tagged/cloud-custodian)

### Learning Path

1. **Week 1:** Detection policies for your top 5 security concerns
2. **Week 2:** Implement tagging policies and build dashboards
3. **Week 3:** Test notification actions (SNS, email, Slack)
4. **Week 4:** Pilot auto-remediation for low-risk issues
5. **Week 5:** Deploy to production with monitoring

### Example Use Cases

- **Security:** Detect and remediate security group misconfigurations
- **Compliance:** Tag unencrypted resources for auditing
- **Cost Optimization:** Find unused resources (stopped instances, unattached volumes)
- **Governance:** Enforce tagging standards across all resources
- **Operations:** Automate start/stop schedules for dev environments

## Contributing

This is a learning project! Contributions are welcome:

1. Fork the repository
2. Create a feature branch
3. Add new policy examples or improve documentation
4. Submit a pull request

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## Support

For questions or issues:
- Open an issue in the GitHub repository
- Contact your security team lead
- Refer to the Cloud Custodian community resources

---

**Happy Cloud Security Learning!** 🔒☁️
