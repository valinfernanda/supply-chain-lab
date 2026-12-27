# Step 1: The tiny app, its tests and its Dockerfile

## 🎯 Objective

Have **one small container image** that works, so the next steps have something to build,
scan, sign and run.

At the end of this step:

- `GET /health` answers `{"status":"ok"}`
- `GET /version` answers which version and which Git commit is running
- lint + 3 unit tests pass inside Docker
- the image runs as a **non-root** user, has **no pip**, and reports **healthy**

## 🤔 Why so small?

The point of this repository is the **pipeline** and the **cluster rules**, not the app.
A small app means:

- a short SBOM in Step 3 (easy to read line by line)
- fewer packages that can have a vulnerability in Step 2's Trivy scan
- nothing to explain in an interview except the parts that matter

## 📁 Files in this step

```
supply-chain-lab/
├── app/
│   ├── __init__.py          empty; makes "app" a Python package
│   └── main.py              the web service: /health and /version
├── tests/
│   ├── __init__.py
│   └── test_main.py         3 unit tests
├── requirements.in          what I ask for: fastapi, uvicorn
├── requirements.txt         LOCK FILE (generated): every package with an exact version
├── requirements-dev.in      test tools I ask for: pytest, ruff, httpx2
├── requirements-dev.txt     LOCK FILE (generated) for the test tools
├── pytest.ini               where the tests are
├── ruff.toml                lint rules (same as devops-project)
├── Dockerfile               3 stages: builder, test, runtime
├── .dockerignore            files Docker must not copy into the build
└── .gitignore               files Git must not track
```

## 📚 Concepts

### `/version` and build info

`app/main.py` reads two environment variables:

| Variable | Set where | Value when run by `pytest` or `uvicorn` on the laptop |
|---|---|---|
| `APP_VERSION` | Dockerfile `ARG` → `ENV` (filled by `--build-arg`) | `dev` |
| `GIT_SHA` | Dockerfile `ARG` → `ENV` (filled by `--build-arg`) | `unknown` |

In Step 2 the CI pipeline fills them with the real version and commit. In Step 5 the
**provenance** says which commit built the image, so `/version` and the provenance must match.

### `.in` file vs `.txt` lock file

| File | Written by | Contains |
|---|---|---|
| `requirements.in` | me | 2 names: `fastapi`, `uvicorn` |
| `requirements.txt` | `pip-compile` | 14 packages, each with an exact version (`fastapi==0.168.3`, `starlette==1.11.2`, …) |

The lock file makes every build install **exactly** the same versions. That matters for
signing: the same commit should give the same content.

Why plain `uvicorn` and not `uvicorn[standard]` (which devops-project uses)? `[standard]`
adds extra speed-up packages (uvloop, httptools, websockets, …). This app doesn't need
them, and every extra package is one more line in the SBOM and one more thing that can have
a vulnerability.

### The 3 Dockerfile stages

| Stage | Starts from | Adds | Used for |
|---|---|---|---|
| `builder` | python:3.13-slim | a venv with the runtime libraries | the other two stages copy from it |
| `test` | `builder` | test tools + all code; runs ruff + pytest | `docker build --target test` |
| `runtime` | a **fresh** python:3.13-slim | only the venv + `app/` | the image we ship (default, last stage) |

Security choices in `runtime` (Step 10's cluster rules will check some of them):

| Choice | Line | Why |
|---|---|---|
| Base image pinned by digest | `python:3.13-slim@sha256:608e…` | a tag can be moved to a different image; a digest can't |
| Debian security updates | `apt-get upgrade` (date in `ARG SECURITY_UPDATES_DATE`) | fixes released after the base image was built; added after Trivy found 12 problems, see [02-ci.md](02-ci.md#-troubleshooting-what-actually-happened) |
| No pip | `pip uninstall -y pip` | the running app never installs anything; pip would only help an attacker |
| Non-root user with a number | `USER 10001` | Kubernetes can check "runs as non-root" only with a numeric user |
| Health check | `HEALTHCHECK … /health` | Docker shows `(healthy)`; Kubernetes will use the same endpoint |
| OCI labels | `LABEL org.opencontainers.image.revision=…` | version and commit are visible with `docker inspect` |

## ⌨️ Commands (in Ubuntu, in the project folder)

```bash
cd /mnt/c/Users/Valin/Downloads/supply-chain-lab
```

### 1. Make the lock files

Same command as devops-project: `pip-compile` runs **inside a container**, so the lock is
made for the same Python version as the image (3.13).

```bash
docker run --rm -v "$PWD:/work" -w /work python:3.13-slim sh -c "
  pip install -q --root-user-action=ignore pip-tools &&
  pip-compile -q --strip-extras --no-header --output-file requirements.txt     requirements.in &&
  pip-compile -q --strip-extras --no-header --output-file requirements-dev.txt requirements-dev.in"
```

| Part | Meaning |
|---|---|
| `--rm` | delete the container when it finishes |
| `-v "$PWD:/work"` | mount this folder into the container, so the generated files land on my disk |
| `-w /work` | start inside that folder |
| `--strip-extras` | write plain package names in the lock file |
| `--no-header` | skip the auto-generated comment at the top |

**Output** (`requirements.txt`, 14 packages from 2 requested):

```
annotated-doc==0.0.7
annotated-types==0.8.0
anyio==4.16.0
click==8.5.1
fastapi==0.168.3
h11==0.16.0
idna==3.22
opentelemetry-api==1.46.2
pydantic==2.14.4
pydantic-core==2.50.5
starlette==1.11.2
typing-extensions==4.16.0
typing-inspection==0.4.5
uvicorn==0.58.0
```

(Each line is followed by a `# via …` comment saying which package needed it.)

### 2. Lint + tests (the `test` stage)

```bash
docker build -q --target test -t supply-chain-lab:test .
docker run --rm supply-chain-lab:test
```

| Part | Meaning |
|---|---|
| `--target test` | stop at the `test` stage instead of building to the end |
| `-q` | quiet: print only the image id |
| `-t supply-chain-lab:test` | name the image |
| `.` | look in this folder |

**Why Docker for a test?** The tests need Python, pytest and FastAPI. Docker brings them, so
nothing has to be installed on the laptop.

**What does Docker read?** `docker build` looks for a file named `Dockerfile` by itself. The
Dockerfile then does what I would type by hand:

| By hand | In the Dockerfile (shortened) |
|---|---|
| `pip install -r requirements.txt` | `COPY requirements.txt` + `RUN pip install` |
| `pip install -r requirements-dev.txt` | `COPY requirements-dev.txt` + `RUN pip install` |
| have the code in the folder | `COPY . .` |
| `ruff check .`, then `pytest` | `CMD ... ruff check . ... pytest -v` |

`docker build` only **makes** the image. The tests start with `docker run`.

**Actual output:**

```
All checks passed!
4 files already formatted
...
collected 3 items

tests/test_main.py::test_health_returns_ok PASSED                        [ 33%]
tests/test_main.py::test_version_without_build_info_falls_back PASSED    [ 66%]
tests/test_main.py::test_version_reads_build_info_from_env PASSED        [100%]

============================== 3 passed in 0.85s ===============================
```

`All checks passed!` = `ruff check`, `4 files already formatted` = `ruff format --check`,
then pytest.

### 3. Build and run the real image

```bash
docker build -q --build-arg APP_VERSION=0.1.0 --build-arg GIT_SHA=local123 \
  -t supply-chain-lab:0.1.0 .
docker run -d --name scl-test -p 127.0.0.1:8001:8000 supply-chain-lab:0.1.0
```

| Part | Meaning |
|---|---|
| `--build-arg APP_VERSION=0.1.0` | fill the Dockerfile `ARG APP_VERSION` (the CI does this in Step 2) |
| `-d` | run in the background |
| `-p 127.0.0.1:8001:8000` | laptop port 8001 → container port 8000, only reachable from this laptop |

## ✅ Verify

Short version of all checks for this step: [how-to-check.md, Step 1](how-to-check.md#step-1-the-app-the-tests-the-image).

Wait ~20 seconds (the first health check runs after the `--start-period`), then:

```bash
curl -s http://127.0.0.1:8001/health        # {"status":"ok"}
curl -s http://127.0.0.1:8001/version       # {"version":"0.1.0","commit":"local123"}
docker ps --filter name=scl-test --format '{{.Status}}'
docker exec scl-test id
docker exec scl-test python -m pip --version
docker image ls supply-chain-lab:0.1.0 --format '{{.Size}}'
docker inspect supply-chain-lab:0.1.0 --format '{{json .Config.Labels}}'
docker rm -f scl-test                       # clean up
```

**Actual output:**

```
{"status":"ok"}
{"version":"0.1.0","commit":"local123"}
Up 21 seconds (healthy)
uid=10001(app) gid=10001(app) groups=10001(app)
/opt/venv/bin/python: No module named pip
201MB
{"org.opencontainers.image.revision":"local123","org.opencontainers.image.title":"supply-chain-lab","org.opencontainers.image.version":"0.1.0"}
```

| Check | Result |
|---|---|
| health endpoint | ✅ `ok` |
| build info reached the app | ✅ `0.1.0` / `local123` |
| Docker health check | ✅ `(healthy)` |
| non-root | ✅ uid 10001 |
| no pip | ✅ `No module named pip` |
| labels | ✅ version + commit stored in the image |

Optional, Dockerfile lint (the same tool devops-project's CI uses):

```bash
docker run --rm -i hadolint/hadolint < Dockerfile     # no output = no problems
```

## 🧯 Troubleshooting (what actually happened)

### `open //./pipe/dockerDesktopLinuxEngine: The system cannot find the file specified`

```
docker: error during connect: Head "http://%2F%2F.%2Fpipe%2FdockerDesktopLinuxEngine/_ping":
open //./pipe/dockerDesktopLinuxEngine: The system cannot find the file specified.
```

**What it means:** the `docker` command works, but the Docker **engine** isn't running, so
there is nobody to talk to.
**Fix:** start Docker Desktop, wait until it says "Engine running" (here: ~25 seconds), run
the command again. `docker info` answering = ready.

## 📍 Where are we now

```mermaid
flowchart LR
    A["1 app ✅"] --> B["2 CI"]
    B --> C["3 SBOM"]
    C --> D["4 sign"]
    D --> E["5 provenance"]
    E --> F["6 release"]
    F --> G["7 verify"]
    G --> H["8–11 cluster rules"]
    H --> I["12 demo"]
    style A fill:#2e7d32,color:#fff
```

**Next: Step 2**: create the GitHub repository and a CI workflow that runs the same `test`
stage, builds the image with the real version + commit, scans it with Trivy and pushes it
to GHCR.
