# The rules on real code

On 30 December 2026 I ran the rules on Terraform from ten earlier projects. That was 11 folders and 277 resources. Each plan was made as if nothing had been built yet, and nothing was created.

| Rule | Findings | What they were |
| --- | --- | --- |
| `missing-tags` | 176 | None of those projects used all three tags |
| `unreadable-policy` | 37 | Policies built from the ARN of something that didn't exist yet |
| `unsafe-terraform` | 4 | Providers that choose their own AWS profile |
| `unencrypted-data` | 2 | Servers that didn't say their disk was encrypted |
| `public-storage` | 1 | A bucket made public on purpose, to publish sign-in keys |
| `long-lived-keys` | 1 | A key made on purpose, to compare with short-lived ones |

`unreadable-policy` would annoy people the most. A team with existing code should start it, and `missing-tags`, as `warn`.

The rest needed several AWS accounts, or something that no longer exists, so they are not counted.
