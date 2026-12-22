# Security Policy

## Reporting a Vulnerability

If you discover a security vulnerability in **Follower City** (such as RLS bypass, exposed service keys, or unsafe handling of user-supplied text), please do **not** open a public issue.

Use GitHub's private vulnerability reporting on the repository's **Security** tab (**Report a vulnerability**) and include:
- A description of the issue and affected component (`1-database/`, `2-admin-website/`, `3-roblox-game/`, or `tools/`).
- Reproduction steps or a proof of concept.
- Any suggested fix.

Never commit real Supabase secrets or `service_role` keys to this repository.
