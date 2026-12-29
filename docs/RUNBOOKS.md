# Runbooks

Short, because they get read at bad moments. The targets below are what the design aims for. They are not measured, since this has not run in a real account.

## Targets

| | Production | Dev |
|---|---|---|
| Recovery point (data we can lose) | about 5 minutes with point in time recovery, within the 14 day window | 3 day window |
| Recovery time (how long to restore) | under 1 hour for a restore, under 5 minutes for an AZ failure with multi-AZ | best effort |
| Backup history | 90 days in the vault | 7 days |

## Releasing

1. The release pipeline produces the evidence: secret scan, dependency audit, Terraform plan, migrations, approvals.
2. `release-gate gate` decides. A blocked release is fixed or waived by a named person with a date. It is never forced through.
3. Apply runs in the protected `production` environment. The approval there is the human step.
4. The gate's ledger is kept as an artifact, and its last hash goes in the release notes.

**Rolling back.** Application: redeploy the previous image tag. Database: every migration has a down script, which is why the gate checks for it. Infrastructure: revert the commit and apply. If the plan says it will replace the database, stop. That is a restore, not a rollback.

## Restoring the database

1. Decide the time you want. For corruption, pick a moment just before it.
2. Restore to a new instance (point in time restore or from the vault) and never over the old one.
3. Check row counts and the newest records against what you expect.
4. Point the application at the new instance during a short maintenance window, then keep the old one for a few days before deleting.

## Suspected credential leak

1. Revoke first, investigate second. Rotate the secret, or disable the role.
2. The CI roles use short lived tokens, so a leaked CI token expires within the hour. A leaked database password is rotated from Secrets Manager.
3. Search CloudTrail for the credential's use since the leak. The trail is the reason it exists.
4. Check the alarm topic: root usage and bursts of denied calls both page.
5. Write down what happened and what changed, then add a test or a control so it cannot happen the same way again.

## Certificate problems

ACM renews on its own when the validation record is still in place. If a certificate is close to expiry, check that the validation CNAME still exists in the hosted zone. Anyone who deleted "that strange CNAME" is the usual cause. Run the probe from outside to see what clients see.

## Region or account loss

This is not covered yet. Backups are in the same account and region. The next step is a copy of the vault to a second region and a second account, and I would do that before calling this production ready for a payments business.
