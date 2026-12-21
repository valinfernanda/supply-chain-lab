# How to check each step

Every command here is safe to run: it only builds, runs, or reads things. Nothing is deleted
except the test containers it starts itself.

Run them in the Ubuntu terminal, from the project folder:

```bash
cd /mnt/c/Users/Valin/Downloads/supply-chain-lab
```

Each check says what you should see. If you see something else, the step's own doc has a
Troubleshooting section.

---

## Step 1: the app, the tests, the image

### 1a. Lint and unit tests pass

```bash
docker build -q --target test -t supply-chain-lab:test .
docker run --rm supply-chain-lab:test
```

You should see:

```
All checks passed!
4 files already formatted
...
3 passed in 0.85s
```

- `All checks passed!` comes from `ruff check`
- `4 files already formatted` comes from `ruff format --check`
- `3 passed` comes from pytest

### 1b. The image starts and answers

```bash
docker build -q --build-arg APP_VERSION=0.1.0 --build-arg GIT_SHA=local123 -t supply-chain-lab:0.1.0 .
docker run -d --name check-app -p 127.0.0.1:8001:8000 supply-chain-lab:0.1.0
sleep 20
curl -s http://127.0.0.1:8001/health
curl -s http://127.0.0.1:8001/version
```

You should see:

```
{"status":"ok"}
{"version":"0.1.0","commit":"local123"}
```

The two values in `/version` are exactly what you passed with `--build-arg`.

### 1c. The container is healthy, not root, and has no pip

Keep the container from 1b running:

```bash
docker ps --filter name=check-app --format '{{.Status}}'
docker exec check-app id
docker exec check-app python -m pip --version
```

You should see:

```
Up 25 seconds (healthy)
uid=10001(app) gid=10001(app) groups=10001(app)
/opt/venv/bin/python: No module named pip
```

| Line | Means |
|---|---|
| `(healthy)` | the `HEALTHCHECK` in the Dockerfile reached `/health` |
| `uid=10001(app)` | the app does not run as root (root would be `uid=0`) |
| `No module named pip` | pip was removed from the image |

### 1d. Version and commit are stored in the image itself

```bash
docker inspect supply-chain-lab:0.1.0 --format '{{json .Config.Labels}}'
```

You should see:

```
{"org.opencontainers.image.revision":"local123","org.opencontainers.image.title":"supply-chain-lab","org.opencontainers.image.version":"0.1.0"}
```

Clean up:

```bash
docker rm -f check-app
```

---

## Step 2: the CI pipeline

### 2a. Before pushing: check the workflow file and the repo locally

```bash
docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.12
docker run --rm -i hadolint/hadolint:v2.15.1 < Dockerfile
docker run --rm -v "$PWD:/repo" zricethezav/gitleaks:v8.30.1 git /repo --no-banner --redact
```

You should see:

- actionlint: **no output** (no output = no problems)
- hadolint: **no output**
- gitleaks: `no leaks found`

### 2b. Before pushing: the same Trivy gate as CI

```bash
docker build -q -t supply-chain-lab:ci .
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock aquasec/trivy:0.76.2 \
  image --quiet --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 supply-chain-lab:ci
echo "exit code: $?"
```

You should see a table where every row ends in `0` (clean), and then:

```
exit code: 0
```

`exit code: 1` would mean CI will fail on this image. See
[02-ci.md, Troubleshooting](02-ci.md#-troubleshooting-what-actually-happened).

### 2c. On GitHub: the pull request is green

Open the pull request → **Checks** tab. You should see 4 green checks:

```
✅ Lint (ruff + hadolint)
✅ Unit tests
✅ Secret scan (gitleaks)
✅ Build, scan & publish image
```

Click **Build, scan & publish image** → scroll to **Summary**. On a pull request it says:

```
Not pushed (only pushes to main publish images).
```

That is correct: pull requests are checked, but never published.

### 2d. After merging: the pipeline ran on main and pushed the image

On GitHub: **Actions** tab → the newest **CI** run on `main` → **Summary** says
`Pushed to GHCR ✅`.

Repo page → right side → **Packages** → `supply-chain-lab`. You should see two tags:
`main` and `sha-<7 characters>`.

> The package is **private** the first time. Before 2e works without a login:
> package page → **Package settings** → **Change visibility** → **Public**.

### 2e. The image on GHCR really is the one built from main

This is the most important check of Step 2: the commit inside the image must be the commit
on `main`.

```bash
git fetch origin
git rev-parse origin/main
docker pull ghcr.io/valinfernanda/supply-chain-lab:main
docker run -d --name check-ghcr -p 127.0.0.1:8002:8000 ghcr.io/valinfernanda/supply-chain-lab:main
sleep 20
curl -s http://127.0.0.1:8002/version
docker rm -f check-ghcr
```

You should see the **same 40-character commit id twice**:

```
9f2c…(40 characters)                                  ← from git rev-parse
{"version":"main","commit":"9f2c…(same 40 characters)"}  ← from the image
```

(`9f2c…` is only an example. After a merge, the newest commit on `main` is the merge commit,
so it is not the same id as your branch's last commit.)

If they are the same, the image was built by the pipeline from that exact commit.

Optional: the labels inside the published image, read from the registry:

```bash
docker buildx imagetools inspect ghcr.io/valinfernanda/supply-chain-lab:main \
  --format '{{json .Image.Config.Labels}}'
```

You should see `org.opencontainers.image.revision` with the same 40-character commit id.
(`docker image inspect` may print `null` for a pulled image on Docker Desktop; see
[02-ci.md, Troubleshooting](02-ci.md#-troubleshooting-what-actually-happened).)

### 2f. Trivy results are in the Security tab

Repo → **Security** → **Code scanning**. You should see the tool `trivy-image` and
**0 open alerts**.

### 2g. Dependabot is switched on

Repo → **Insights** → **Dependency graph** → **Dependabot** tab. You should see three
entries: `pip`, `docker`, `github-actions`. Within a week, update pull requests can appear
under **Pull requests**; each one runs the full CI before it can be merged.

### 2h. main is protected (after you set up the ruleset)

```bash
git switch main
git commit --allow-empty -m "test: direct push should be refused"
git push
```

You should see the push **rejected**, with a message that changes must go through a pull
request. Then undo the empty test commit:

```bash
git reset --hard origin/main
```

> `git reset --hard origin/main` throws away local commits on `main` that are not on GitHub.
> Here that is only the empty test commit, but run it only right after this test.
