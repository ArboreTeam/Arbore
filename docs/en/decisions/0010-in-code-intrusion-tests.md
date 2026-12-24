# ADR 0010 — Intrusion tests in the code rather than from outside

- **Status**: Accepted
- **Date**: 2026-12-23 (PR #986)
- **Deciders**: Arbore team

## Context

Arbore had to undergo an intrusion test. A first version of the scope planned tests from outside: scanning the machine's ports and tools such as ZAP against the production and dev domains. These tests would also have targeted third-party infrastructure (Cloudflare, the hosting provider) and required their authorization. They could have disturbed the app's testers, and would have run only once.

Decision drivers:

- target nothing that does not belong to the project;
- no real data and no request to production or dev;
- a result replayed at every change, not a snapshot;
- cover the attack families of an API: authentication, access to someone else's data, injections, rate limiting, headers, information leaks.

## Decision

**No test from outside.** The intrusion test is split into two parts:

- **Part A, internal audit of the server**: read-only, from a session on the machine, installing and changing nothing. Each fix then goes through its own PR.
- **Part B, application intrusion tests**: `ArboreBackend/intrusion_test.go`, run by `go test` in the CI `backend` job, so on every PR that touches the backend. The tests hit the **real router** (`buildRouter`) with the real chain of guards (API key, token verification by the Firebase SDK in emulator mode, rate limiter, body cap). The only simulations are in-process: a fake Firebase emulator in `httptest` and MongoDB simulated by `mtest`.

Scope rule: a test that reveals a flaw does not come with its fix; it is marked `t.Skip` with the finding's reference, and the fix follows in a separate PR.

## Consequences

### Positive

- Attacks are replayed on every backend PR: a security regression breaks CI.
- No risk for production, its users or third parties.
- The first run revealed a real finding (S1: no security header on the API, the API part of finding [SEC-14](../../rncp/AUDIT_SECURITE.md) of the server audit, in French), fixed afterwards and now checked by `TestIntrusion_EnTetesDeSecurite`.

### Negative

- The real edge configuration (Cloudflare, TLS, nginx, firewall) is not exercised by these tests; it falls under the read-only internal audit.
- Firebase emulator mode does not verify signatures: rejecting a forged token relies on the SDK in production and is not proven here.
- The database is simulated: cross-access tests check the filter sent to the database, not the behaviour of a real MongoDB.

## Alternatives considered

- **External scan and ZAP against production or dev** — rejected: targets third-party infrastructure, affects users, is not replayed on every PR.

## Links

- [Backend tests — inventory, including `intrusion_test.go`](../testing/backend.md)
- [PR #986 — application intrusion tests on the real router](https://github.com/ArboreTeam/Arbore/pull/986)
- [`ArboreBackend/intrusion_test.go`](../../../ArboreBackend/intrusion_test.go)
- ADR 0005 — Self-authz via token uid (what the cross-access tests exercise)
