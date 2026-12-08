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
| Build & Smoke | A pull request is opened targeting `dev`. | Builds the Docker image of the proposed changes on Node 20 and Node 22, starts one container per version, runs the smoke checks, and archives the logs and results. No lint, so feedback stays fast. |
| Full Build | A push updates `dev`, including when a pull request is merged. | Runs ESLint, then builds, runs, and smoke-tests the integrated code on Node 20 and Node 22, and archives the logs and results. |
| Versioned Build | A tag matching `vX.Y.Z` is pushed. | Checks the tag format, runs ESLint, builds, runs, and smoke-tests the tagged commit on Node 20 and Node 22, then saves the release image as a `.tar` and archives it with the logs and results. |

The Jenkinsfiles live in `jenkins/`: `Jenkinsfile.pr`, `Jenkinsfile.dev`, and `Jenkinsfile.tag`. The Jenkins agent runs on Windows with Git, Docker Desktop, and PowerShell.

### Pipeline stages

| Stage | Pipelines | What it does |
| --- | --- | --- |
| Checkout | PR, dev, tag | Checks out the commit and records its short SHA. |
| Setup | PR, dev, tag | Prints the Docker and Git versions and creates a clean `reports/` folder. The tag pipeline also fails here if the tag does not match `vX.Y.Z`. |
| Lint | dev, tag | Runs ESLint with `docker build --target lint`. The log goes to `reports/lint.log`. |
| Build | PR, dev, tag | Builds the Docker image for Node 20 and Node 22 **in parallel**. Each log goes to `reports/build-node<version>.log`. |
| Run (Docker) | PR, dev, tag | Starts one container per Node version. Each pipeline uses its own ports (PR 3101–3102, dev 3201–3202, tag 3301–3302), so they do not clash. |
| Smoke Test | PR, dev, tag | Runs `scripts/smoke.ps1` against each container **in parallel**. It checks the home page, an SPA deep link, the JS bundle, and the response time, and writes PASSED or FAILED. |
| Archive Artifacts | PR, dev, tag | Writes `reports/pipeline-report.txt` and archives the reports in Jenkins. The tag pipeline also saves the image as `artifacts/power_gym-<tag>.tar`. |
| Cleanup | PR, dev, tag | Removes the containers. |

Order:

- PR: Checkout → Setup → Build → Run (Docker) → Smoke Test → Archive Artifacts → Cleanup
- dev and tag: Checkout → Setup → Lint → Build → Run (Docker) → Smoke Test → Archive Artifacts → Cleanup

### Archived artifacts

| File | Content |
| --- | --- |
| `reports/build-node20.log`, `reports/build-node22.log` | Docker build logs |
| `reports/lint.log` | ESLint output (dev and tag) |
| `reports/smoke-node20.txt`, `reports/smoke-node22.txt` | PASSED or FAILED for each smoke check |
| `reports/pipeline-report.txt` | Job, build number, branch or tag, commit, final status, and smoke results |
| `artifacts/power_gym-vX.Y.Z.tar` | Release Docker image (tag only) |

A `post { always }` block writes the report, removes the containers, and archives `reports/` even when a stage fails, so a failed build still keeps its logs.

## Contribuer

1. Update `dev`, then create your branch from it: `git checkout dev`, `git pull`, `git checkout -b feature/<name>`.
2. Commit your changes and push the branch: `git push -u origin feature/<name>`.
3. Open a pull request into `dev` on GitHub.
4. Wait for the Jenkins Build & Smoke check to pass before you merge. If it fails, read the archived `reports/` in Jenkins, fix the problem, and push again.
