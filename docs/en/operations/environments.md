# Environments: prod, dev, and how to target either

This document is for **whoever develops the iOS app** and wants to work against
the development backend rather than production.

For the server-side mechanics (two Docker stacks, nginx, deployment), see
[`../architecture/05-infrastructure.md`](../architecture/05-infrastructure.md).
For provisioning, [`vps-bootstrap.md`](vps-bootstrap.md).

---

## The two environments

|          | branch | address              | database     | deployed  |
|----------|--------|----------------------|--------------|-----------|
| **prod** | `main` | `api.arbore.app`     | `arbore`     | manually  |
| **dev**  | `dev`  | `api-dev.arbore.app` | `arbore_dev` | manually  |

Breaking dev has no effect on beta testers. That is its purpose.

### Both environments live on the same machine, in two checkouts

Recorded on 2026-11-04, **after** the #652 DNS cutover:

| | machine | path | user |
|---|---|---|---|
| **prod** | Debian 12 VPS, `public IP not published here` | `/home/debian/Arbore-prod` (`main`) | `debian` |
| **dev** | the same machine | `/home/debian/Arbore` (`dev`) | `debian` |

All four names — `api`, `web`, `generator`, `api-dev` — now resolve to this
machine. The old Fedora VPS is **still powered on as of 2026-11-13**, kept as a
fallback for a few more days: the records are proxied by Cloudflare, so going
back is an origin-address change, immediate and with no redeploy. It receives no
traffic and its crontab has been removed.

> **Deliberate naming asymmetry.** Production lives in `Arbore-prod` and dev in
> `Arbore`, the opposite of the old machine. `deploy.sh` takes its image tag
> from `git rev-parse HEAD` and its guard requires `main` for prod: a checkout
> can only be on one branch at a time. The `dev` checkout was already in
> service, and nothing that works moves during a migration.

**And that is where the partitioning comes from.** Two separate checkouts give
it for free, since the `docker-compose.yml` defaults are **relative to the
compose file**.

Do not mistake that property for a guarantee. Between 2026-10-21 and
2026-11-02 the new machine held a **single** checkout for two compose stacks
(`arbore-prod` and `arbore-dev`): the same defaults converged on the same
directories, and both backends shared their thumbnail directory **writable**.
What protects us today is a disk layout, not a barrier.

#### What is partitioned, and what is not

Recorded by `docker inspect` of the four containers, on 2026-11-03.

| Mount | prod | dev | state |
|---|---|---|---|
| `/app/thumbnails` (rw) | `arbore-data/thumbnails-prod` | `arbore-data/thumbnails-dev` | ✅ |
| `/app/uploads/community` (rw) | `arbore-data/uploads-community-prod` | `arbore-data/uploads-community-dev` | ✅ |
| `/app/photos` (ro) | `arbore-data/photos-prod` | `arbore-data/photos-dev` | ✅ |
| `/app/models` (ro) | `arbore-data/models-prod` | `arbore-data/models-dev` | ✅ |
| `/run/secrets/*` (ro) | `arbore-data/secrets/` | **the same** | 🤝 accepted |
| `/data/generator` (rw) | checkout | **the same** | 🤝 one workshop |

**The writable mounts are partitioned**, except `/data/generator` — and that
one is not a partitioning to do but a workshop that must run on **one** stack
only. The code disables it wherever its keys are not laid down, so a single
stack writes there.

**The models have been partitioned since 2026-11-05**, and measuring made the
job far cheaper than expected. The shared directory held 6.7 GB, but each
catalogue names only part of it:

```
at partitioning time, 2026-11-05
prod   123 light (0.43 GB) + 123 heavy (4.06 GB)  =  4.49 GB
dev    123 light (2.36 GB) +  72 heavy (2.47 GB)  =  4.83 GB
```

Only **what is used** was copied, not the 6.7 GB: partitioning was therefore the
occasion not to duplicate #734's 1.9 GB of dead weight. Every file was verified
by checksum, zero mismatch.

The asymmetry in weight was instructive — dev's light models weighed five times
prod's, because they are the **Trellis 2.0** ones, 41.6 MB each against 3.7 MB
for the previous generation. Both environments were reading the same directory
for opposite purposes.

**The catalogue has doubled since**, and production received the new meshes:
both sides now weigh the same, and the asymmetry is gone. Measured on
2026-11-13:

```
prod   275 light (4.96 GB) +  72 heavy (2.47 GB)  =  7.43 GB
dev    279 light (4.81 GB) +  72 heavy (2.47 GB)  =  7.28 GB
```

The four extra records on dev are meshes still under review, not yet imported
into production.

**The downside is accepted**: before, a model dropped into `arbore-data/models`
appeared on both sides with no further action. Now it must be laid down in both.
That is exactly what makes the partitioning useful, and what makes it a chore.

The photos had been partitioned right away because the directory is **empty on
both sides** — nothing to copy, nothing to break.

**The secrets that are read are shared on purpose**: the Firebase project is
shared, and #434 lists it as an accepted overlap. What is partitioned is the
**write**: `apply_secrets()` writes to `arbore-data/secrets-<env>` for every
non-primary environment, `arbore-data/secrets` staying prod's. Without that,
adding a dev.enc.json cipher file to give dev its own Firebase project would make **a dev
deployment overwrite prod's service account** — and the reconciliation job
(#393) runs every Sunday with `--apply`.

#### The check at deploy time

`deploy.sh` checks **eight** mounts on every `docker compose up`, at two
severities:

- **blocking** for a shared writable mount — the deployment stops. A warning
  would get lost in the output, which is exactly what happened to the secrets
  one (#690);
- **reported** for a shared read-only mount — the line is printed on every
  deployment, so the sharing stays a visible decision rather than an oversight.

The rest of the tracking is in #434.

---

## The three iOS build configurations

| configuration | backend called | use                                         |
|---------------|----------------|---------------------------------------------|
| `Debug`       | **production** | everyday debugging, against real data       |
| `Dev`         | **dev**        | test a backend feature not yet promoted     |
| `Release`     | production     | TestFlight build                            |

**`Debug` targets production, deliberately.** That is what you want most of the
time: reproducing a bug reported by a beta tester requires their data. Pointing
`Debug` at dev would have made that common case impossible without
reconfiguration.

Hence a third configuration rather than two: choosing an environment becomes
explicit, instead of a side effect of "am I debugging or shipping".

### Where it is wired

```
ArboreUi/Dev.xcconfig            Dev configuration — host, protocol
  └── #include? Secrets.dev.xcconfig    API key (gitignored, absent from the repo)

ArboreUi/Debug.xcconfig          Debug and Release configurations
ArboreUi/Release.xcconfig
  └── #include? Secrets.xcconfig        same, for production
```

The `#include?` with a question mark is an **optional include**: if the secrets
file is missing, the build still succeeds, with an empty key. That is what lets
CI compile without secrets — but it is also why a forgotten file shows up as a
runtime `401`, not as a compile error.

---

## Switching to dev

**1. Obtain `ArboreUi/Secrets.dev.xcconfig`.**

It carries the dev backend's API key, so it is not in the repository
(`.gitignore`). Two ways to get it:

- ask a maintainer;
- or, if you hold the `dev` age key, generate it:

  ```sh
  cp ArboreUi/Secrets.dev.xcconfig.example ArboreUi/Secrets.dev.xcconfig
  SOPS_AGE_KEY_FILE=~/.config/sops/age/arbore-dev.txt \
    sops --decrypt ops/secrets/dev.enc.env | grep '^ARBORE_API_KEY='
  ```

  then copy the value into `ARBORE_API_KEY`.

**2. Place the file in `ArboreUi/`.**

**3. In Xcode, select the "ArboreUi Dev" scheme.**

**4. Run.** To go back to production, switch back to the "ArboreUi" scheme.

### Check which backend you are hitting

```sh
curl https://api.arbore.app/health
curl https://api-dev.arbore.app/health
```

Each returns the commit it is running. Two different commits means dev is ahead
of prod, which is the normal state while a feature is in flight.

---

## Contributing: `dev` no longer accepts direct pushes

Since 2026-09-08 the `dev` branch is protected. Every change goes through a
**pull request**. Repository administrators can still bypass it (`enforce_admins: false`, read on 2026-12-24).

```sh
git checkout dev && git pull
git checkout -b feat/my-feature
# … commits …
git push -u origin feat/my-feature
gh pr create --base dev
```

| Rule | Value |
|---|---|
| Pull request | required |
| Required approvals | **0** — you merge your own PR |
| Required checks | `build_summary`, `security` |
| Direct push, force-push, deletion | refused |

**Zero approvals** is deliberate: with two people on the repository, requiring a
review would block solo work. The PR becomes mandatory, not third-party sign-off.

These two checks are the only ones that can **never** be skipped:
`build_summary` has `if: always()` and aggregates the four build jobs and
the Python tooling job;
`security` has no path condition, so it runs on every PR. The other jobs are
conditioned on the PR's content and would be `skipped` — hence treated as
satisfied — on a docs or iOS pull request.

> **Administrators are not bound by the rule.** GitHub's API returns
> `enforce_admins: false` on both `dev` and `main` (read on 2026-12-24). An
> administrator's direct push therefore goes through, leaving only a
> `remote: Bypassed rule violations` line behind. A rule that can be stepped
> over informs; it does not protect. The workflow does not rely on it: every
> change goes through a PR, without `--admin`.

The next day, the `security` check blocked an unrelated PR over an
[unauthenticated RCE in Next.js](https://github.com/advisories/GHSA-2xp9-vwfh-vxw4)
published in the meantime. Without this configuration the PR would have merged.

`main` has the same protection as `dev`: PR required, `security` and
`build_summary` checks, up-to-date branch required, 0 approvals (read on
2026-12-24).

---

## Deploying an environment

Deployment is **manual**, by choice: nobody ships to production without knowing
it. On the VPS, one checkout per environment.

```sh
# production — `main` checkout, primary environment
cd /home/debian/Arbore-prod && ./deploy.sh

# development — `dev` checkout
cd /home/debian/Arbore && ARBORE_ENV=dev ARBORE_DEPLOY_BRANCH=dev ./deploy.sh
```

Both checkouts have been on the **same machine** since 2026-11-04. This page
gave the old machine (`/home/fedora/Arbore`) as the production target until
2026-11-13: the command still worked there, and no longer deployed anything
users reach.

Three traps, all hit for real:

**`ARBORE_DEPLOY_BRANCH=dev` is mandatory for dev.** Without it the script
refuses: `Checkout sur 'dev', attendu 'main' — déploiement refusé`. This guard
(#384) exists because a checkout left on a working branch would deploy that
branch silently. The default is `main`, so production does not set the variable.

**Do not run `deploy.sh` under `sudo`.** The script handles Docker elevation
itself: the user does not need to be in the `docker` group.

> ⚠️ **The symptom described here is gone, the reason is not.** This warning
> announced a `Permission denied (publickey)` on `git pull`, back when the
> remote used SSH. It moved to **public HTTPS**: under `sudo`, the pull now
> **succeeds**. The warning went silent, and it was ignored all through
> 2026-11-02.
>
> The two real consequences, measured that day:
>
> | | |
> |---|---|
> | `$HOME` becomes `/root` | the age key is not found, `apply_secrets` **warns then returns 0** — the deployment reports "finished" while running on the **old** secrets |
> | files are written by root | **167 entries out of 1021** in `.git`, and the next manual `git pull` fails |
>
> Verified without `sudo`: secrets decrypted, images pulled, health 200, and
> **0 root-owned entries** in `.git`.
>
> Since #716 the script tolerates being run under `sudo` — it recovers the real
> user through `SUDO_USER` and works under that identity. That is a safety net,
> not a licence: run it without.

**Wait for images to be published.** `deploy.sh` pulls the image tagged
`sha-<commit>`; if the publish workflow has not finished, the pull fails and the
script falls back to a local build — slow, and the running image is then no
longer the one CI produced. Check before deploying:

```sh
gh api "repos/ArboreTeam/Arbore/actions/runs?head_sha=$(git rev-parse origin/main)" \
  --jq '.workflow_runs[] | select(.name|test("Build")) | .conclusion'
```

`gh run list --commit <sha>` sometimes returns stale results, including deleted
workflows. The direct API call above is reliable.

---

## What differs on dev

**Sentry is off.** Without a DSN the SDK does not start, so test crashes do not
pollute production reports. `Secrets.dev.xcconfig` therefore leaves the three
`SENTRY_DSN_*` variables empty — that is intended, do not fill them in.

**3D models are read from disk**, not from R2. Dev has no bucket credentials:
giving it any would have meant a dev age key opens write access to production
storage.

**The Firebase project is shared with production.** This is a decision, not a
missing step: one project per environment would mean duplicating accounts,
security rules and Apple certificates for every environment, for little benefit
at our scale.

> ⚠️ **Consequence worth remembering.** An account created on dev also exists on
> production, and deleting an account on dev deletes the Firebase identity for
> good. Give notice before testing deletion flows.

---

## References

- Umbrella issue: [#401](https://github.com/ArboreTeam/Arbore/issues/401)
- Dev environment: [#434](https://github.com/ArboreTeam/Arbore/issues/434)
- Remaining hardcoded constants: [#456](https://github.com/ArboreTeam/Arbore/issues/456)
