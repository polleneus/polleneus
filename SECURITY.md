# Security policy

polleneus is **pre-release**: no installable build ships before an independent security audit
(gate B1 — see [docs/superpowers/release-blockers.md](docs/superpowers/release-blockers.md)).

**Do not report vulnerabilities in public issues, PRs, or the cross-team ledger.** A finding
that is dangerous while unfixed must not be published before its fix.

- **Outside reporters:** email **polleneus-dev@proton.me** with a description and, if possible,
  a reproduction. You'll get an honest answer about impact and timeline — this project treats
  overclaiming and underclaiming as the same failure.
- **Project tracks:** route findings through the private channel described in your local
  runbook. If your runbook doesn't describe one, ask the maintainer before writing anything down.

Findings are disclosed publicly together with their fix (precedent: the receive-path
blacklist-poisoning DoS, fixed and described in #75).
