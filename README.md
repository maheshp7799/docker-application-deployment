# Docker Application Deployment

**Docker · Docker Compose · Git · GitHub Actions**

A three-tier todo application (Nginx web front end, Node.js/Express REST API, MongoDB) containerized with Docker and run with Docker Compose. The project focuses on building small, secure images, wiring containers together reliably, and diagnosing runtime problems. The issues found and fixed along the way are documented in [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md).

## Architecture

```
            host :8080
                │
        ┌───────▼────────┐   frontend network
        │  web (Nginx)   │   static UI + reverse proxy  /api/* → api:3000
        └───────┬────────┘
                │
        ┌───────▼────────┐
        │  api (Node.js) │   REST API, health check, graceful shutdown
        └───────┬────────┘
                │            backend network (internal, no host access)
        ┌───────▼────────┐
        │  mongo         │   data in the mongo-data volume
        └────────────────┘
```

Containers start in dependency order and only once the previous one is **healthy** (MongoDB → API → web).

## Highlights

- **Multi-stage API image**: dependencies are installed in a separate stage, and only production modules go into the runtime image.
- **Non-root containers**: the API runs as `node`, and Nginx runs as UID 101 on port 8080.
- **Health checks** in both Dockerfiles and in Compose, with `depends_on: condition: service_healthy`.
- **Network isolation**: MongoDB sits on an internal network and isn't published to the host.
- **Configuration through `.env`**: no credentials are hardcoded, and MongoDB authentication is enabled.
- **Graceful shutdown**: `init: true` plus a `SIGTERM` handler.
- **Resource limits** and `restart: unless-stopped`.
- **CI with GitHub Actions**: lint the Dockerfiles, build, start the stack, run an end-to-end smoke test, scan the images with Trivy, then push to GitHub Container Registry from `main`.

## Project structure

```
.
├── api/
│   ├── Dockerfile            # multi-stage, non-root, HEALTHCHECK
│   ├── .dockerignore
│   ├── server.js             # Express routes, validation, graceful shutdown
│   ├── models/Todo.js
│   └── package.json / package-lock.json
├── web/
│   ├── Dockerfile            # nginx-unprivileged
│   ├── default.conf.template # reverse proxy, /healthz, /info
│   └── index.html            # todo UI with live service status
├── scripts/smoke-test.sh     # end-to-end test: web → api → mongo
├── docs/TROUBLESHOOTING.md   # runtime issues and fixes
├── docker-compose.yml
├── .env.example
├── Makefile
└── .github/workflows/ci.yml
```

## Quick start

Requirements: Docker with the Compose plugin (`docker compose version`).

```bash
git clone <your-repo-url> docker-application-deployment
cd docker-application-deployment
cp .env.example .env          # then set MONGO_PASSWORD
docker compose up -d --build
docker compose ps             # wait until all three show "healthy"
```

Open **http://localhost:8080**.

With `make` installed:

```bash
make up      # build and start
make test    # run the smoke test
make logs    # follow logs
make down    # stop (keeps data)
make clean   # stop and delete data + images
```

## API

All routes are reachable through the web container under `/api`.

| Method | Path | Description |
|--------|------|-------------|
| GET | `/api/health` | API and database status |
| GET | `/api/todos` | List todos (newest first) |
| POST | `/api/todos` | Create (`{"title": "..."}`, title required) |
| GET | `/api/todos/:id` | Get one |
| PUT | `/api/todos/:id` | Update `title` and/or `completed` |
| DELETE | `/api/todos/:id` | Delete |

```bash
curl -X POST http://localhost:8080/api/todos \
  -H 'Content-Type: application/json' -d '{"title":"Learn Docker"}'
```

## Useful Docker commands

```bash
docker compose ps                                   # status and health
docker compose logs -f api                          # logs for one service
docker compose exec api sh                          # shell in a container
docker inspect --format '{{json .State.Health}}' docker-app-api-1
docker image ls docker-app-*                        # image sizes
docker compose up -d --build api                    # rebuild one service
```

## CI/CD

`.github/workflows/ci.yml` runs on every push and pull request:

1. Lint both Dockerfiles with hadolint
2. Syntax-check the API and validate the Compose file
3. Build the images and start the stack (`docker compose up --wait`)
4. Run `scripts/smoke-test.sh` (create, update, validate, delete, UI)
5. Scan both images with Trivy (fail on fixable HIGH/CRITICAL)
6. On `main`, push `ghcr.io/<owner>/docker-app-api` and `docker-app-web`, tagged `latest` and with the short commit SHA

## Troubleshooting

See **[docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)** for the issues hit while containerizing this app, including start-order crashes, broken routes, non-root Nginx, PID 1 signal handling and MongoDB authentication, plus a step-by-step debugging checklist.

## Acknowledgements

The todo API started from [Ummehani18/multi-container-application](https://github.com/Ummehani18/multi-container-application) and was reworked for this project.
