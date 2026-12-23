# ADR 0011 — 3D models served from the server's disk rather than from R2

- **Status**: Accepted
- **Date**: 2026-10-21 (PR #656)
- **Deciders**: Arbore team

## Context

The backend serves 3D models (USDZ) and plant sheet photos. It can read them from disk (`filesystem`) or from S3-compatible object storage (`r2`, `s3`). Production had moved to Cloudflare R2 on 2026-09-11: R2 does not charge for egress, which suits an app that downloads heavy models.

R2's free tier is capped at 10 GB, while the models will exceed 30 GB.

Decision drivers:

- cost: stay on free offers as long as the project has no revenue;
- expected volume of the models;
- operational simplicity: no signed URL and no second service to watch.

## Decision

**Production and dev serve models from the VPS disk** (`STORAGE_PROVIDER=filesystem`, path `MODELS_HOST_PATH`). The R2 configuration is kept as a fallback, documented with the migration order to follow to go back to it.

## Consequences

### Positive

- No 10 GB cap and no object storage cost.
- The backend answers directly, without redirecting to a signed URL.

### Negative

- Download bandwidth goes through the VPS.
- Models are outside the repository and deployed separately: they depend on a single machine's disk.
- VPS disk space becomes a constraint to watch.

## Alternatives considered

- **Stay on R2** — rejected: its free tier is capped at 10 GB for more than 30 GB of expected models. The configuration is kept as a fallback.

## Links

- [Asset storage](../operations/asset-storage.md)
- [PR #656 — move production off R2](https://github.com/ArboreTeam/Arbore/pull/656)
