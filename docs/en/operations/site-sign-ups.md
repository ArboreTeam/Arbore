# Marketing-site sign-ups: retention, deletion, measurement

The landing-page form (`https://www.arbore.app`) sends
`POST /public/inscriptions` to the **production** backend
(`ArboreBackend/inscriptions_site.go`). The route has no API key, so it always
writes to the `arbore` database, never to `arbore_dev`.

## What is stored

| collection | content | retention |
|---|---|---|
| `inscriptions_site` | `email` (lowercase), `source` (site section), `versionConsentement`, `creeLe` | 3 years after sign-up (TTL index) |
| `inscriptions_stats` | `jour` (YYYY-MM-DD, UTC), `source`, `n` | no limit: no personal data |

`source` comes from a **closed list** (`sourcesInscription` in
`inscriptions_site.go`): any other value becomes `inconnue`. A new site section
that sends the form must be added there before it is published, or its
sign-ups are counted under `inconnue`.

No IP, no browser, no name. The rate limit (10 requests per hour per IP) keeps
the IP **in memory** for the length of the window, and never writes it.

## Automatic purge after 3 years

The `creeLe_1_ttl` index (`expireAfterSeconds` = 94,608,000, i.e. 3 × 365 days)
is created at backend startup by `ensureIndexes` (`ArboreBackend/indexes.go`).
MongoDB deletes the document once `creeLe` is more than 3 years old; its
background task runs about every 60 seconds.

The delay runs from the **first** sign-up: signing up again with the same
address changes nothing (`$setOnInsert`). The privacy policy promises "at most
3 years after our last exchange": purging 3 years after sign-up keeps that
promise.

Check:

```sh
mongosh "$URI" --quiet --eval 'db = db.getSiblingDB("arbore");
  printjson(db.inscriptions_site.getIndexes())'
```

The `creeLe_1_ttl` index must carry `expireAfterSeconds: 94608000`.

## Deleting an address on request

An unsubscribe or erasure request arrives at **support@arbore.app** (or as a
reply to one of our messages). It is handled by hand, within one month (GDPR,
art. 12.3).

On the production machine (see [`environments.md`](environments.md)), read the
URI from the prod container, never from a `.env`:

```sh
URI=$(sudo docker inspect arbore-prod-backend \
  --format '{{range .Config.Env}}{{println .}}{{end}}' | grep '^MONGODB_URI=' | cut -d= -f2-)
mongosh "$URI" --quiet --eval 'db = db.getSiblingDB("arbore");
  printjson(db.inscriptions_site.deleteOne({email: "address@example.com"}))'
```

- Write the address **in lowercase**: that is the stored form.
- `deletedCount: 1` confirms the deletion; `0` means the address was not (or no
  longer) signed up. Reply in both cases.
- `inscriptions_stats` holds no address: nothing to remove there.
- Do not copy the address anywhere else (ticket, issue, log) while handling the
  request.

## Measuring the conversion rate

- **Numerator**: the sum of `n` over the period. Every accepted sign-up counts,
  new or already-known address; the honeypot does not count, nor do refusals
  (400, 413, 429).

  ```sh
  mongosh "$URI" --quiet --eval 'db = db.getSiblingDB("arbore");
    printjson(db.inscriptions_stats.aggregate([
      {$match: {jour: {$gte: "2026-12-22", $lte: "2027-01-04"}}},
      {$group: {_id: "$source", envois: {$sum: "$n"}}}]).toArray())'
  ```

  For distinct addresses: `db.inscriptions_site.countDocuments({creeLe: {$gte: ISODate("2026-12-22")}})`.
- **Denominator**: visitors to `/` over the same period, in Cloudflare Web
  Analytics (cookieless, already on the site).

The rate is the first divided by the second, over UTC days.
