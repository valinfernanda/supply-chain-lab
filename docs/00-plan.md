# The plan: 12 steps

## 🎯 The goal in one sentence

> **The cluster only runs images that my pipeline built and signed.**

Anything else (an image from Docker Hub, an image someone built on a laptop, an image
someone changed after the build) is **rejected** before it starts.

## Why this project exists

My first project, [devops-project](https://github.com/valinfernanda/devops-project), already
has a CI pipeline with lint, secret scan, Trivy and a push to GHCR. This project adds only
the parts that one does **not** have:

| Part | In devops-project? | In this project |
|---|---|---|
| Lint, tests, Trivy, push image | ✅ yes | reused (Step 2) |
| **SBOM** = list of everything inside the image | ❌ | Step 3 |
| **Signature** = proof the image came from my pipeline | ❌ | Step 4 |
| **Provenance** = proof of *which commit* and *which workflow* built it | ❌ | Step 5 |
| **Cluster that checks** the signature before running the image | ❌ | Steps 8–9 |

Small on purpose: one small app, one pipeline, one cluster. Every file can be explained in
an interview.

## The 12 steps

### Part 1: a pipeline that signs (GitHub, free)

| # | Step | New for me? | Doc |
|---|---|---|---|
| 1 | Tiny app + tests + Dockerfile | known (same patterns as devops-project) | [01-app.md](01-app.md) |
| 2 | Basic CI: lint → test → build → Trivy → push to GHCR | known | [02-ci.md](02-ci.md) |
| 3 | **SBOM**: list everything in the image, attach it to the image | 🆕 | _later_ |
| 4 | **Sign** the image with cosign, **without a secret key** (GitHub identity) | 🆕 | _later_ |
| 5 | **Provenance**: "built from commit X by workflow Y" | 🆕 | _later_ |
| 6 | Releases: tag `v1.0.0` → release notes made automatically | 🆕 | _later_ |
| 7 | Check it myself: `cosign verify` on my laptop | 🆕 | _later_ |

### Part 2: a cluster that checks (kind on the laptop, free)

| # | Step | New for me? | Doc |
|---|---|---|---|
| 8 | kind cluster + Kyverno (installed with Helm) | known (kind, Helm) | _later_ |
| 9 | **Rule 1:** reject images that my pipeline did not sign | 🆕 the core of the project | _later_ |
| 10 | **Rule 2:** reject root containers, missing CPU/memory limits, `:latest` tags | 🆕 | _later_ |
| 11 | **NetworkPolicy:** pods may only talk to what is allowed | 🆕 | _later_ |
| 12 | README with diagram + demo: signed ✅ runs, unsigned ❌ rejected | docs | _later_ |

```mermaid
flowchart LR
    subgraph P1["Part 1: GitHub"]
        A["1 app"] --> B["2 CI: test, build, scan"]
        B --> C["3 SBOM"]
        C --> D["4 sign"]
        D --> E["5 provenance"]
        E --> F["6 release"]
    end
    F --> G["7 verify on laptop"]
    subgraph P2["Part 2: kind cluster"]
        H["8 Kyverno"] --> I["9 only signed images"]
        I --> J["10 safe pod rules"]
        J --> K["11 NetworkPolicy"]
    end
    G --> H
    K --> L["12 demo + README"]
```

## The final demo

```bash
kubectl run real --image=ghcr.io/valinfernanda/supply-chain-lab:v1.0.0   # ✅ runs
kubectl run fake --image=nginx                                            # ❌ rejected: not signed
```

## Rules for working on this repo

- Every step adds its checks to [how-to-check.md](how-to-check.md): the commands to prove the
  step works, and what you should see.

- One step = one branch = one pull request.
- Each step gets its own doc: Objective / Why / Concepts / Commands / Expected vs actual
  output / Verify / Troubleshooting, ending with a "Where are we now" diagram.
- Mistakes go into the doc too (what happened, how I noticed, how I fixed it).
