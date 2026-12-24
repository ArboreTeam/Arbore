# ADR 0009 — Cloudflare in front of the server, and an origin that only accepts Cloudflare

- **Status**: Accepted
- **Date**: 2026-09-05 (rules versioned in the repository, PR #402); extended on 2026-12-23 to IPv6 (PR #991, promoted by #993)
- **Deciders**: Arbore team

## Context

The backend and the website run on a single VPS. Public traffic goes through Cloudflare (proxy, "Full (strict)" TLS with a Cloudflare origin certificate). As long as the origin can be reached directly, Cloudflare can be bypassed: its filtering, its TLS and the masking of the address become useless.

Traffic to a container does not cross the host's `INPUT` chain but `FORWARD`, through `DOCKER-USER`. Filtering `INPUT` alone would leave the origin open as soon as a service published a port, with no symptom at all.

The internal security audit of 2026-12-23 ([finding SEC-03](../../rncp/AUDIT_SECURITE.md), in French) showed that the host's IPv6 ingress was not filtered at all.

Decision drivers:

- a single HTTP(S) entry point;
- a configuration that is versioned and reapplied at every deployment, with no setting made by hand on the machine;
- never cut SSH access or the return traffic of containers;
- follow Cloudflare's address ranges when they change.

## Decision

- **`:80` and `:443` only accept Cloudflare ranges** (and loopback), through the `CF-HTTP` chain hooked on `INPUT`.
- **External traffic to a container goes through an allow-list**: the `ARBORE-EXT` chain in `DOCKER-USER` lets established connections through, then `:80` and `:443` from Cloudflare, and drops the rest. It returns with `RETURN`, not `ACCEPT`, so as not to short-circuit Docker's own rules.
- **The host's IPv6 ingress is filtered** by the `ARBORE-IN6` chain, at the head of `INPUT`: loopback, established connections, ICMPv6 and `:22` pass, the rest is dropped. The default policy stays `ACCEPT`, so that a mistake in this block cannot lock the machine.
- **Cloudflare ranges update themselves**: `cf-update-ranges.timer` weekly downloads, validates, backs up, applies, checks `/health` and rolls back if health fails.
- Everything lives in `ops/` and is installed by `deploy.sh` (`ops/sbin/cf-http-firewall.sh`, `ops/sbin/cf-update-ranges.sh`, systemd units).

## Consequences

### Positive

- The origin can only be reached over HTTP(S) through Cloudflare.
- nginx rate limiting can rely on the `CF-Connecting-IP` header: only Cloudflare reaches nginx, so the header cannot be forged by a third party.
- Changing servers means changing the origin address at Cloudflare, without changing the public address.

### Negative

- Dependency on Cloudflare: a Cloudflare outage makes the service unreachable.
- `:22` stays open to every origin, over IPv4 and IPv6 (protected by key-only authentication and fail2ban, set up on 2026-12-23).
- A range change at Cloudflare that is not picked up would block part of the traffic until the next timer run.

## Alternatives considered

- **Filter `INPUT` only** — rejected: traffic to a container does not cross it.
- **`ACCEPT` in `DOCKER-USER`** — rejected: terminal for the whole `FORWARD` hook.
- **IPv6 `DROP` default policy** — rejected: a mistake could cut the machine off; removing the `ARBORE-IN6` chain is enough to roll back.

## Links

- [Deployment view — network and origin firewall](../architecture/05-infrastructure.md)
- [VPS Bootstrap](../operations/vps-bootstrap.md)
- [`ops/README.md`](../../../ops/README.md)
- [PR #402](https://github.com/ArboreTeam/Arbore/pull/402), [PR #991](https://github.com/ArboreTeam/Arbore/pull/991), [PR #993](https://github.com/ArboreTeam/Arbore/pull/993)
