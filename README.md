# supply-chain-lab

[![CI](https://github.com/valinfernanda/supply-chain-lab/actions/workflows/ci.yml/badge.svg)](https://github.com/valinfernanda/supply-chain-lab/actions/workflows/ci.yml)

A small project about one question: **how does a Kubernetes cluster know that an image
really came from my pipeline?**

The plan is to answer it end to end. GitHub Actions builds and scans the image, then signs
it and records how it was built. A local Kubernetes cluster checks that signature and
refuses to start anything that doesn't have one.

I built a bigger project before ([devops-project](https://github.com/valinfernanda/devops-project):
Docker, CI, Kubernetes, Helm, Terraform, Argo CD, monitoring). This one is deliberately
narrow. The app is tiny so that the interesting part is the pipeline and the cluster rules.

## Where it is now

Steps 1 and 2 of 12 are done.

| Step | What | Doc |
|---|---|---|
| 1 | Small FastAPI app, unit tests, multi-stage Dockerfile | [docs/01-app.md](docs/01-app.md) |
| 2 | CI: lint, tests, secret scan, image build, smoke test, Trivy, push to GHCR | [docs/02-ci.md](docs/02-ci.md) |
| 3–7 | SBOM, cosign signature, provenance, releases, verifying it all | not started |
| 8–11 | kind cluster with Kyverno: only signed images, safe pod settings, NetworkPolicy | not started |
| 12 | Demo and write-up | not started |

The full plan, with reasons for each step: [docs/00-plan.md](docs/00-plan.md).
How to check every step yourself, command by command: [docs/how-to-check.md](docs/how-to-check.md).

## What the pipeline does today

On every pull request and every push to `main`:

1. `ruff` and `hadolint` check the Python code and the Dockerfile
2. the Dockerfile's `test` stage runs the unit tests (the same command I run locally)
3. `gitleaks` scans the whole Git history for leaked secrets
4. the runtime image is built with the commit id baked in, started once, and asked for `/health`
5. Trivy scans it and fails the build on any fixable HIGH or CRITICAL vulnerability
6. only on `main`: the image is pushed to `ghcr.io/valinfernanda/supply-chain-lab`

Images are tagged `sha-<commit>` and `main`. There is no `latest` tag on purpose.

## Running it locally

You need Docker. Nothing else.

```bash
# lint + tests
docker build --target test -t supply-chain-lab:test .
docker run --rm supply-chain-lab:test

# the real image
docker build --build-arg APP_VERSION=0.1.0 --build-arg GIT_SHA=local -t supply-chain-lab:0.1.0 .
docker run --rm -p 127.0.0.1:8001:8000 supply-chain-lab:0.1.0

# in a second terminal
curl http://127.0.0.1:8001/health     # {"status":"ok"}
curl http://127.0.0.1:8001/version    # {"version":"0.1.0","commit":"local"}
```

Or pull what the pipeline built:

```bash
docker run --rm -p 127.0.0.1:8001:8000 ghcr.io/valinfernanda/supply-chain-lab:main
curl http://127.0.0.1:8001/version    # "commit" is the commit on main that built it
```

## Repository layout

```
app/                  the FastAPI service (/health, /version)
tests/                unit tests
Dockerfile            builder → test → runtime
requirements*.in      what I asked for
requirements*.txt     lock files, generated with pip-compile
.github/workflows/    the CI pipeline
.github/dependabot.yml  weekly update PRs
docs/                 one file per step, plus how-to-check.md
```

## Things I ran into

- The first image had 12 fixable HIGH/CRITICAL CVEs, all in Debian packages (openssl, zlib,
  libc), none in my code. Adding `apt-get upgrade` back to the Dockerfile fixed it. Details
  in [docs/02-ci.md](docs/02-ci.md#-troubleshooting-what-actually-happened).
- Git on Windows wanted to convert line endings to CRLF, which can break Dockerfile line
  continuations. A `.gitattributes` with `eol=lf` keeps everything LF.
