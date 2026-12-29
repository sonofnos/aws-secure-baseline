# Threat model

I wrote this after the Terraform, then went back through every row and checked it against the code. It covers what this repository builds: a public web service behind a load balancer, an application tier, one PostgreSQL database, the CI that deploys it, and the audit trail. It does not cover the application code that runs on top.

## What we are protecting

1. Customer and payment data in the database.
2. The ability to change production (the CI roles, the AWS account itself).
3. The audit trail, because without it nothing else can be investigated.
4. Availability of the public endpoint.

## Who we worry about

- Someone on the internet scanning and attacking the public endpoint.
- A compromised application container or host trying to move sideways.
- A stolen CI credential, or a malicious pull request.
- A developer or contractor who has more access than they need.
- Our own mistakes: a destroyed database, an expired certificate, a public bucket.

## Threats and what answers them

| # | Threat | Control in this repo | Where | Residual risk |
|---|---|---|---|---|
| 1 | Direct access to the database from the internet | The database sits in subnets with no route to the internet, is not publicly accessible, and its security group accepts 5432 only from the app security group. A network ACL repeats the rule one layer down. | `modules/network`, `modules/data` | A misconfigured app role could still read the data. |
| 2 | Stolen database password | RDS generates and rotates the master password in Secrets Manager. It never appears in Terraform state or variables. | `modules/data` | Anyone allowed to read that secret can read the password. |
| 3 | Traffic read in transit | TLS 1.2 and 1.3 only at the load balancer, HTTP redirects to HTTPS, and the database refuses connections that are not TLS (`rds.force_ssl`). Traffic inside the VPC from the load balancer to the app is plain HTTP, which is a deliberate gap. | `modules/edge`, `modules/data` | Inside the VPC the hop from ALB to app is not encrypted. |
| 4 | Common web attacks (injection, bad inputs, floods from one address) | A web ACL with the AWS common and known bad inputs rule groups, plus a per-IP rate limit. | `modules/edge` | Managed rules are a floor. They do not replace fixing the application. |
| 5 | Wrong certificate issued for our domain | A CAA record limits issuance to Amazon and forbids wildcards. The certificate is DNS validated, so renewal is automatic. | `modules/edge` | A compromised DNS zone defeats this. |
| 6 | Access keys for CI leaked | There are no long lived keys. GitHub gets a one hour token through OIDC. Pull requests can only plan, with a read-only role. Only a job inside the protected `production` environment can apply. | `modules/access` | Anyone who can approve the environment can deploy. |
| 7 | CI role abused to hide an attack | The apply role has a policy that denies stopping or changing CloudTrail, deleting GuardDuty, and creating IAM users or access keys. | `modules/access` | The role is still broad enough to build infrastructure. |
| 8 | Someone tampers with the audit log | CloudTrail covers every region, validates log files, writes to a versioned bucket encrypted with our own key, and the bucket refuses non-TLS requests. | `modules/audit` | Someone with admin rights in the same account could still alter the bucket. A second account for logs is the next step. |
| 9 | The root user or a flood of denied calls goes unnoticed | Metric filters and alarms on root usage and on ten or more denied API calls in five minutes, sent to an encrypted topic. | `modules/audit` | Alarms need someone subscribed. The email variable is optional, so an empty one means nobody is told. |
| 10 | Shell access to hosts becomes a backdoor | There is no SSH. Hosts are reached with Session Manager, sessions are logged and encrypted, and idle sessions end after 20 minutes. | `modules/access`, `modules/network` (endpoints) | Whoever can start a session can run commands. |
| 11 | Lateral movement from a compromised app | The default security group denies everything, the app can only go out on 443, and the data tier has no way out. | `modules/network`, `modules/edge` | Outbound 443 to anywhere is still open, because the app has to reach external APIs. Egress filtering by domain would need a proxy or firewall. |
| 12 | Data loss from deletion or corruption | Daily backups in a vault with its own key, point in time recovery, deletion protection and a final snapshot in production, multi-AZ in production. | `modules/data` | Backups live in the same account and region. A regional or account-wide loss is not covered yet. |
| 13 | Replacing or destroying the database by accident | Deletion protection in production, and the release gate blocks any plan that destroys or replaces it until someone signs a waiver. | `modules/data`, [release-gate](https://github.com/sonofnos/release-gate) | Deletion protection can be switched off by the same person who runs the plan. |
| 14 | Dev mistakes reaching production | Environments are separate roots with separate state, and production strictness is decided inside the stack module so a variable cannot weaken it. The intent is one AWS account per environment. | `stack`, `envs` | Separate accounts are a convention here. This code does not create them. |

## Things this does not cover

- Application level authorisation and tenant isolation. That lives in the code, and the data layer here only gives it a private database to talk to.
- Endpoint security for staff laptops, and an identity provider with enforced MFA. Both are assumed.
- Denial of service beyond the per-IP rate limit. A real volumetric attack needs Shield or a CDN in front.
- Supply chain risk in the application's dependencies. That is the job of scanning in the release pipeline.
- Anything in the AWS account that this code did not create.

## How I checked it

Every control above that can be read from the plan has a test in `modules/*/tests`, run with `terraform test` against a mocked AWS provider. I also changed each setting the wrong way and confirmed a test fails, which is in the README. Nothing here has been applied to a real AWS account. That matters: some failures only show up on `apply`, such as a service principal missing from a key policy.
