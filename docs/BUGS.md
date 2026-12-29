# Problems I hit while building this

## The certificate validation loop could not be planned

My first version created the DNS validation records with a `for_each` over the certificate's validation options, keyed by domain name. That is the pattern in most examples. Under the test provider it failed with "for_each includes keys derived from resource attributes that cannot be determined until apply". The keys really are unknown until the certificate exists. Since this module handles exactly one name, I replaced it with a single record that takes its values from the first validation option. It is simpler and it plans.

## I could not read my own policies in the tests

I started with `aws_iam_policy_document` data sources for the access and bucket policies, which is the usual style. A mocked provider fakes data sources, so the policy text in the tests was meaningless and I could not assert that the apply role trusts only the production environment. I moved those policies to plain `jsonencode`, which Terraform evaluates itself, and the tests now read the real text. It is slightly less idiomatic and a lot more testable.

## Unknown values at plan time

Several of my first assertions failed with "unknown condition value", because things like a resource id or arn only exist after apply. The fix is to give the resource a fixed id with `override_resource`, which is fine for checking wiring such as "no route is attached to the data route table". A few attributes are computed even when you leave them out, for example the inline `ingress` and `egress` of a security group, so I could not assert that the database group has no egress. I replaced that with a grep in `scripts/test.sh`, and I say so there.

## An idea I dropped

I wanted `route = []` on the data route table, so that a route added by hand in the console would show up as drift. But the S3 gateway endpoint adds its own route to that table, and I could not check how the two would interact without a real account. A fight between them would show as a permanent diff, which is worse than not having the check. I kept the table plain and test that no route resource points at it.

## tfsec

It raised 22 results in 7 places. I fixed none of them in code and annotated each with the reason it stays, as I think each is a reasonable decision. If you disagree with one, the right move is to narrow the apply role, not to delete the comment.

## Provider download

The AWS provider is a 770 MB download. On my connection `terraform init` stalled after unpacking it and never finished. I installed from a filesystem mirror instead, with `-plugin-dir`, and added `TF_PLUGIN_DIR` support to the test script.
