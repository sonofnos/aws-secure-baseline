# Network layout and how to debug it

## Address plan

One /16 per environment, split into /20 subnets in three tiers across two availability zones. Dev and prod use different accounts, so they can share the same range, but it is better to give each its own if the two are ever peered.

| Tier | Subnets (default 10.0.0.0/16) | Default route | Who lives here |
|---|---|---|---|
| public | 10.0.0.0/20, 10.0.16.0/20 | internet gateway | load balancer, NAT gateways |
| app | 10.0.32.0/20, 10.0.48.0/20 | NAT gateway in the same AZ | application tasks or hosts, interface endpoints |
| data | 10.0.64.0/20, 10.0.80.0/20 | none | PostgreSQL |

Prod has a NAT gateway per zone so one zone can fail without cutting the other off. Dev shares one to save money.

## Who may talk to whom

| From | To | Port | Enforced by |
|---|---|---|---|
| internet | load balancer | 443, and 80 to redirect | ALB security group |
| load balancer | app | app port (8080 by default) | app security group, ALB egress rule |
| app | database | 5432 | database security group, data subnet network ACL |
| app | internet | 443 | app egress rule, NAT |
| app | AWS APIs | 443 | interface endpoints and the S3 gateway endpoint |
| office | app subnets | per the VPN | optional site to site VPN, off unless an office IP is set |

The database has no egress rule at all, and its subnets have no route out.

## DNS and certificates

The service name is an alias record to the load balancer. The certificate is requested from ACM and validated with a CNAME in the same hosted zone, so renewal needs no one to do anything. A CAA record pins issuance to Amazon. To check the whole thing from outside, the other repo has a probe:

```
release-gate probe --host api.example.com
```

## Why a site to site VPN and not a client VPN

The office needs to reach private resources, not individual laptops. A site to site tunnel with static routes is the smallest thing that does that, and it needs no user directory. Routes propagate to the app route tables only, so even over the VPN nobody lands on the database directly. If remote staff need access later, I would use Session Manager port forwarding first and a client VPN only if that is not enough. The tunnel is off by default and costs nothing until an office IP is given.

## When something cannot reach something else

I work through it in the order traffic travels and stop at the first thing that is wrong.

1. **Name.** `dig +short api.example.com` and `dig CAA api.example.com`. If it does not resolve, nothing below matters.
2. **Certificate and protocol.** `openssl s_client -connect api.example.com:443 -servername api.example.com -brief`. Look at the verification line and the protocol. Expiry and name problems show up here.
3. **Load balancer.** Target group health in the console or `aws elbv2 describe-target-health`. Unhealthy targets mean the problem is behind the ALB: the health check path, the app port, or the app security group not allowing the ALB group.
4. **Security groups.** Reference by group, not by address. If the app cannot reach the database, check that the database group names the app group, not that an address range matches.
5. **Network ACL.** These are stateless, so return traffic needs a rule too. The data tier only allows the database port in from the app subnets and ephemeral ports back.
6. **Routes.** `aws ec2 describe-route-tables`. App subnets need the NAT route and data subnets must have none. A "blackhole" state on a route usually means a deleted NAT gateway.
7. **Flow logs.** Every packet decision is in the audit bucket under `flow-logs/`. A `REJECT` line for the source and destination pair tells you which layer said no. Flow logs show security group and ACL denials but not which one.
8. **Reachability Analyzer.** If the logs are not enough, AWS can trace a path between two network interfaces and name the exact component that blocks it.

One trap worth knowing: a rule that works from one availability zone and not the other usually means a route table or NAT problem in the failing zone, not a security group.
