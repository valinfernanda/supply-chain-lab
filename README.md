# supply-chain-lab

[![CI](https://github.com/valinfernanda/supply-chain-lab/actions/workflows/ci.yml/badge.svg)](https://github.com/valinfernanda/supply-chain-lab/actions/workflows/ci.yml)

> **The cluster only runs images that my pipeline built and signed.**

A small DevOps project about **software supply chain security**: a CI pipeline that builds,
scans, signs and describes a container image, and a Kubernetes cluster that **checks** the
signature before it runs anything.

🚧 **Work in progress.** Steps 1–2 of 12 are done. See [the plan](docs/00-plan.md).

## How it works (target)

```mermaid
flowchart LR
    Dev["git push / tag"] --> CI["GitHub Actions:<br/>test → build → Trivy"]
    CI --> Sign["SBOM + cosign signature<br/>+ provenance"]
    Sign --> GHCR[("GHCR<br/>image + signature")]
    GHCR --> K["kind cluster<br/>Kyverno checks signature"]
    K -->|signed by my pipeline| Run["✅ pod runs"]
    K -->|anything else| Reject["❌ rejected"]
```

## Status

| Step | What | Status |
|---|---|---|
| 1 | Tiny app + tests + Dockerfile | ✅ [docs/01-app.md](docs/01-app.md) |
| 2 | CI: lint → test → build → Trivy → GHCR | ✅ [docs/02-ci.md](docs/02-ci.md) |
| 3–7 | SBOM, signing, provenance, releases, verify | ⏳ |
| 8–11 | Kyverno rules + NetworkPolicy on kind | ⏳ |
| 12 | Demo + final README | ⏳ |

## Run it locally

```bash
docker build --target test -t supply-chain-lab:test . && docker run --rm supply-chain-lab:test
docker build --build-arg APP_VERSION=0.1.0 --build-arg GIT_SHA=local -t supply-chain-lab:0.1.0 .
docker run --rm -p 127.0.0.1:8001:8000 supply-chain-lab:0.1.0
curl http://127.0.0.1:8001/version
```

## Related

My first, bigger project: [devops-project](https://github.com/valinfernanda/devops-project)
(Docker, CI, Kubernetes + Helm, Terraform, Argo CD, monitoring). This one goes deep on
one topic instead.
