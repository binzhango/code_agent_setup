# Security Policy

## Supported versions

Security fixes are applied to the latest code on the default branch. Older
commits, forks, and locally modified installer copies are not maintained by
this project.

## Report a vulnerability

Use GitHub's private vulnerability-reporting feature when it is available for
this repository. If it is unavailable, contact the repository maintainer
privately through their GitHub profile.

Do not open a public issue for a suspected vulnerability. Include only the
information needed to reproduce and assess the problem:

- affected script, skill, or workflow;
- impact and realistic attack scenario;
- minimal reproduction steps;
- suggested mitigation, if known.

Never include active credentials, access tokens, private repository contents,
or unnecessary personal data in a report.

## Security boundaries

The setup script downloads and executes the official Understand Anything
installer unless `--skip-ua` is used. Review `--dry-run` output and the
upstream project before installation in a sensitive environment.

The handoff skill instructs agents to redact secrets, but generated handoffs
should still be reviewed before they are copied, shared, or attached to an
issue. Handoffs are local artifacts, not a secure secrets store.

This repository does not control the security, availability, or release cycle
of supported agent CLIs or Understand Anything. Report upstream-specific
vulnerabilities to the appropriate upstream maintainer.
