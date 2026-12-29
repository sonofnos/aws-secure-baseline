# aws-secure-baseline

This is the AWS foundation I would want under a payments or fintech product before anyone writes the first feature: a network with three tiers, a public entry point that only speaks modern TLS, a private database, an audit trail that is hard to tamper with, and a CI setup with no long lived keys in it.

It is Terraform, in small modules, with tests and a threat model. It does not include an application. The load balancer, the app security group and the target group are there for whatever service you run, and the outputs tell you how to attach it.

**Read this first: I have never applied this to a real AWS account.** I do not have one that is safe to use for it. Everything here is validated, linted and tested, but against a mocked provider. The tests prove that the configuration says what I think it says. They do not prove that AWS accepts it. I list the places I expect to find problems at the bottom.

## What it builds

| Module | What it does |
|---|---|
| `network` | A VPC with public, app and data subnets in two zones. The app tier goes out through NAT, the data tier has no route out at all, and the database port is the only thing a network ACL lets into it. Flow logs for every packet go to S3. VPC endpoints keep AWS API traffic off the internet. |
| `edge` | An application load balancer with the TLS 1.3 policy, HTTP redirected to HTTPS, a web ACL with AWS managed rules and a per-IP rate limit, access logs, a DNS validated certificate and a CAA record. Security groups so the internet reaches the load balancer and nothing else, and only the load balancer reaches the app. |
| `data` | PostgreSQL in the isolated subnets. Encrypted with our own key, TLS required, never public, reachable from the app security group only. RDS makes and rotates the password, so it never appears in Terraform state. Daily backups in a separate vault on top of point in time recovery. |
| `audit` | One encryption key, one log bucket, a multi-region CloudTrail with log file validation, GuardDuty, and alarms for the root user being used and for bursts of denied API calls. An account password policy and a public access block for the whole account. |
| `access` | GitHub Actions signs in with OIDC. Pull requests can only plan, through a read-only role. Only a job in the protected `production` environment can apply, and the role it gets is bounded so it cannot switch off the audit trail or create users and keys. Hosts are reached through Session Manager, with sessions logged and ended after 20 minutes. There is no SSH. |
| `vpn` | An optional site to site VPN for an office. Off unless you give it an office IP. Routes reach the app tier only, never the database. |

`stack` wires them together, and `envs/dev` and `envs/prod` are the two roots you would deploy. The environment name decides how strict things are, inside the stack and not through a variable, so nobody can pass a flag that weakens production. Production gets a database in two zones, deletion protection, a NAT gateway per zone and longer retention. Dev shares one NAT gateway, skips the final snapshot and keeps logs for less time. The intent is one AWS account per environment.

## The reasoning, in three documents

- [docs/THREAT_MODEL.md](docs/THREAT_MODEL.md) lists fourteen threats, the control that answers each, where it lives in the code, and the risk that is still left. I wrote it after the Terraform and then went back through every row to check the code really does what the row says.
- [docs/NETWORK.md](docs/NETWORK.md) has the address plan, the table of who may talk to whom, why I chose a site to site VPN, and the order I debug a connection in.
- [docs/RUNBOOKS.md](docs/RUNBOOKS.md) covers releasing and rolling back, restoring the database, a leaked credential, certificate trouble, and the recovery targets this design aims for.

The release side of this lives in a separate repo, [release-gate](https://github.com/sonofnos/release-gate): it blocks a release whose plan would destroy or replace the database, and keeps a tamper-evident record of each decision.

## How it is tested

```
./scripts/test.sh
```

That runs `terraform validate` and `terraform test` in every module, the stack and both environments. There are 42 tests, written with Terraform's own test framework against a mocked AWS provider, so they run in seconds and need no credentials. They check things like:

- The data subnets have no default route, and each tier is attached to its own route table.
- The database is not public, is encrypted, has no password in its configuration, and accepts 5432 from the app security group and nothing else.
- The apply role can only be assumed from the production environment, and the plan role is read-only.
- The log bucket refuses plain HTTP and only trusts this account's trail.
- Production is multi-zone and deletion protected, and a dev stack can never use the production approval.

`tfsec` runs over everything and is clean. It raised 22 results in 7 places. Every one was a judgement call that I kept, and each is annotated in the code with the reason: the deployer role has service level wildcards because a deployer has to build things, the log buckets do not log themselves, and CloudWatch Logs needs a wildcard on stream names.

### I broke it on purpose

For each setting that matters I flipped it the wrong way and checked that a test fails: making the database public, turning off encryption, opening SSH to the world, letting the apply role trust any branch, making the plan role an administrator, dropping the TLS requirement, and so on. 41 mutations in all. Three of them first "failed" only because my mutation produced invalid Terraform, which proves nothing, so I redid those as valid changes. After that every one was caught by a real assertion.

## Using it

You need Terraform 1.10 or newer, a Route 53 hosted zone that already exists, and an S3 bucket for state in each account.

```
cd envs/prod
cp terraform.tfvars.example terraform.tfvars   # fill in the domain, zone and repo
terraform init
terraform plan
```

Before you apply, run the plan through [release-gate](https://github.com/sonofnos/release-gate) so a replaced database stops the release.

If the Terraform registry is slow or blocked, set `TF_PLUGIN_DIR` to a local provider mirror when running `scripts/test.sh`. I needed that while building this.

## What it does not do

- It has no compute. Run ECS, EKS or instances behind the target group it gives you.
- It is not multi-region. Backups sit in the same account and region, and the runbook says plainly that this is the first gap I would close for a payments business.
- Traffic from the load balancer to the app is plain HTTP inside the VPC.
- It does not create AWS accounts, organisations or service control policies. The "one account per environment" idea is a convention here.
- The apply role has broad service level permissions. They are bounded, not minimal.
- I did not pin the provider lock file, because my install went through a local mirror. Run `terraform init` once and commit the lock file it creates.

## What I expect to break on the first real apply

These are the things a mocked provider cannot tell me, so I would check them first:

1. The KMS key policy has to let CloudTrail, log delivery, CloudWatch Logs and CloudWatch alarms use the key. A missing principal shows up as an error on the first apply.
2. The ALB access log bucket policy uses the regional ELB account. Newer regions use a different service principal, so this may need changing for the region you pick.
3. Interface endpoints and Session Manager need the endpoint security group, private DNS and the instance role to line up. They are a common source of "the session never starts".
4. The CloudTrail resource depends on the bucket policy and the log role existing first, and I have set `depends_on`, but the ordering is exactly the kind of thing that only a real run confirms.
5. RDS engine version `16.4` may not be offered any more. Check what the region lists.
