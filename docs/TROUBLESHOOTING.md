# Troubleshooting log

Two parts:

- **Part A**: bugs and runtime problems that existed in the first version of this app, and how they were fixed.
- **Part B**: common container pitfalls that the current setup is designed to avoid, with how to recognise them if they come back.

Each entry follows the same pattern: **symptom → diagnosis → root cause → fix**.

Useful commands throughout:

```bash
docker compose ps                         # state + health of every container
docker compose logs -f api                # follow one service's logs
docker inspect --format '{{json .State.Health}}' docker-app-api-1 | jq   # health check history
docker compose exec api sh                # shell inside a running container
docker compose config                     # the fully resolved Compose file
```

---

# Part A: issues fixed in this codebase

## 1. API crashed on startup: `MongooseServerSelectionError: connect ECONNREFUSED`

- **Symptom:** On a cold start (empty volume) the API could try to connect before MongoDB was ready and fail.
- **Diagnosis:** Compare timestamps in `docker compose logs api` and `docker compose logs mongo`: the connection attempt comes before MongoDB logs `Waiting for connections`.
- **Root cause:** `depends_on` only waits for the MongoDB *container* to start, not for the database to accept connections.
- **Fix:** Added a `mongosh ping` health check to `mongo` and changed the API to `depends_on: { mongo: { condition: service_healthy } }`. Added `restart: unless-stopped` as a safety net.

## 2. `PUT /todos` never updated anything

- **Symptom:** Updates returned `null` and the record in MongoDB was unchanged.
- **Diagnosis:** Called the route with `curl -v`; read the handler code.
- **Root cause:** The route was registered as `/todos` (no `:id`), so `req.params.id` was `undefined`, and the request body was never passed to `findByIdAndUpdate`.
- **Fix:** Route changed to `/todos/:id`, the body (`title`, `completed`) is passed as the update with `runValidators: true`, and missing ids return `404`.

## 3. `DELETE /todos/:id` returned "Deleted" but nothing was deleted

- **Symptom:** The item was still listed after a successful-looking delete.
- **Diagnosis:** Checked the collection with `make shell-db` → `db.todos.find()`.
- **Root cause:** The handler called `findByIdAndUpdate` instead of `findByIdAndDelete`.
- **Fix:** Use `findByIdAndDelete` and return `404` when the id does not exist. The smoke test now checks that a deleted item returns `404`.

## 4. Invalid ids returned `500 Internal Server Error`

- **Symptom:** `GET /todos/abc` crashed the request with a `CastError` in the logs.
- **Root cause:** Malformed ObjectIds were sent straight to MongoDB.
- **Fix:** `app.param("id")` validates ids with `mongoose.isValidObjectId` and returns `400`. A central error handler maps validation and JSON parse errors to `400`.

## 5. Images rebuilt dependencies needlessly and included dev files

- **Symptom:** Builds used `npm install` (non-reproducible), installed dev dependencies, and sent `node_modules`, `.env` and `.git` into the build context.
- **Root cause:** No `.dockerignore`, `npm install` instead of `npm ci`, single-stage image.
- **Fix:** Multi-stage build: copy `package*.json` first, `npm ci --omit=dev` in a `deps` stage, then copy only `node_modules` and source into a clean runtime stage running as the `node` user. Added `.dockerignore`.

## 6. `docker compose down` waited for the 10-second kill timeout

- **Symptom:** Stopping the stack always hit Docker's timeout before the API stopped.
- **Root cause:** Node ran as PID 1 with no `SIGTERM` handler, so the signal was ignored until Docker sent `SIGKILL`.
- **Fix:** `init: true` in Compose (tini as PID 1), plus a `SIGTERM` handler in `server.js` that closes the HTTP server and the MongoDB connection.

## 7. CI/CD workflow never ran

- **Symptom:** Pushes to `main` never started the deploy workflow.
- **Root cause:** The job used `runs_on` instead of `runs-on`, so GitHub rejected the workflow file.
- **Fix:** Rewrote the workflow; it now lints, builds, starts the stack, runs the smoke test and scans the images on every push and pull request.

## 8. First CI runs failed: Dockerfile lint

- **Symptom:** The `Lint Dockerfiles` step failed on the first push.
- **Diagnosis:** The hadolint output in the Actions log reported `DL3025` (health check `CMD` in shell form) and `DL3066` (non-numeric `USER`).
- **Fix:** JSON-form `HEALTHCHECK CMD [...]` and numeric users (`USER 1000:1000` for Node, `USER 0` → `USER 101` for Nginx).

## 9. CI failed the image security scan (Trivy)

- **Symptom:** The build and smoke test passed, but `Scan API image (Trivy)` failed with HIGH and CRITICAL findings.
- **Diagnosis:** The Trivy table in the Actions log showed three separate sources:
  1. `node-tar` and other packages inside the **npm bundled with the Node base image**, which isn't needed at runtime;
  2. outdated versions pinned in **`package-lock.json`** (`body-parser`, `path-to-regexp`, `proxy-addr`, `ip-address`, `mongoose`), all with patched releases inside the existing semver ranges;
  3. the **NGINX binary** in the `stable` image (1.30.6; fixed in 1.30.7).
- **Fix:**
  1. Moved to Node 22 (Node 20 is end of life) and deleted npm, npx, corepack and yarn from the runtime stage; ran `apk upgrade` in both images.
  2. Added the **Update API dependencies** workflow (`npm update --save` on a GitHub runner, then commit and re-run CI), plus **Dependabot** for npm, Docker base images and Actions.
  3. Switched to the mainline `nginx-unprivileged:alpine` image.
- **Result:** All stages pass (lint, build, smoke test, both scans) and the images are pushed to GHCR.

---

# Part B: pitfalls the setup avoids

## 10. Nginx container refused to start as non-root: `bind() to 0.0.0.0:80 failed (13: Permission denied)`

- **Symptom:** The stock `nginx` image exits immediately when forced to run as a non-root user.
- **Diagnosis:** `docker compose logs web`.
- **Root cause:** Ports below 1024 need root, and the stock `nginx` image also writes to root-owned cache directories.
- **Fix:** Switched to `nginxinc/nginx-unprivileged`, which runs as UID 101 and listens on `8080`. The host still maps whatever port you choose via `WEB_PORT`.

## 11. Nginx failed with `host not found in upstream "api:3000"`

- **Symptom:** The web container exits on startup if the API container is not running yet.
- **Root cause:** Nginx resolves `upstream` hostnames once, at startup; Docker's DNS only knows `api` while that container exists.
- **Fix:** `web` now waits for `api` to be **healthy** (`condition: service_healthy`), and the API image has its own `HEALTHCHECK` hitting `/health`.

## 12. Authentication failed after adding a MongoDB password

- **Symptom:** `MongoServerError: Authentication failed` after enabling `MONGO_INITDB_ROOT_*` on an existing setup.
- **Root causes (two):**
  1. The `mongo-data` volume already held a database created *without* auth. `MONGO_INITDB_*` variables only apply to an **empty** data directory.
  2. The root user lives in the `admin` database, so the connection string needs `?authSource=admin`.
- **Fix:** Added `authSource=admin` to `MONGO_URL`. For an existing volume, recreate it: `docker compose down -v` (deletes data) and start again.
- **Also:** if the password contains `@ : / ? #`, URL-encode it in the connection string.

## 13. Database exposed to the host or other containers

- **Risk:** Publishing `27017` (or putting every service on one network) lets anything reach MongoDB.
- **How it's avoided:** No published port; `mongo` is on an `internal` network (`backend`) that only the API joins. Check with `docker compose exec web wget -qO- mongo:27017`, which should fail.

---

## Quick checklist when something is wrong

1. `docker compose ps`: is anything `unhealthy` or `restarting`?
2. `docker compose logs <service>`: read the first error, not the last.
3. `docker inspect` the health check output for the failing container.
4. `docker compose config`: are the environment variables what you expect? Is `.env` present?
5. `docker compose exec api wget -qO- http://127.0.0.1:3000/health`: test from inside the network.
6. Still stuck? `docker compose down && docker compose up --build` to rule out stale images.
