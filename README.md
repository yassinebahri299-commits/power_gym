# Power Gym

Power Gym is a gym website built with Vite. The team uses it to demonstrate a DevOps workflow with GitHub, Docker, and Jenkins.

## Run locally

Install Node.js and npm. From the repository root, run:

```bash
npm ci
npm run dev
```

Open the local URL printed by Vite. Press Ctrl+C to stop the server.

## Run with Docker

Start Docker Desktop. From the repository root, run:

```bash
docker build -t power-gym .
docker run --rm -d --name power-gym-readme -p 8085:80 power-gym
```

Open <http://localhost:8085>. To stop the container, run:

```bash
docker stop power-gym-readme
```

## Git workflow

- `main` is the protected primary branch.
- `dev` is the protected integration branch.
- Create your `feature/*` branch from `dev`. Push your changes to your feature branch, then open a pull request into `dev`.
- Changes to `main` and `dev` go through pull requests.

## Version tags and Jenkins pipelines

Release tags follow `vX.Y.Z`, where X, Y, and Z represent the major, minor, and patch versions. For example, pushing `v1.0.0` triggers the versioned build for that tagged commit.

| Pipeline | Trigger | What it does |
| --- | --- | --- |
| Build & Smoke | A pull request is opened targeting `dev`. | Builds the proposed changes, starts the site in Docker, and runs a smoke test. |
| Full Build | A push updates `dev`, including when a pull request is merged. | Builds and tests the integrated code on `dev`. |
| Versioned Build | A tag matching `vX.Y.Z` is pushed. | Builds and tests the tagged commit and archives its artifacts in Jenkins. |

### Pipeline stages

Checkout → Setup → Build → Run (Docker) → Smoke Test → Archive Artifacts