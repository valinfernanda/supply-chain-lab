# Test Step 2

Only the commands to test Step 2. The explanations are in [02-ci.md](02-ci.md).

Start Docker Desktop first. Then open the Ubuntu terminal:

```bash
cd /mnt/c/Users/Valin/Downloads/supply-chain-lab
git switch main
git pull
```

## Part A: run the pipeline's checks on the laptop

### 1. Is the pipeline file (`ci.yml`) correct?

```bash
docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.12
```

Expected: no output (no output = no mistakes)

### 2. Is the Dockerfile written well?

```bash
docker run --rm -i hadolint/hadolint:v2.15.1 < Dockerfile
```

Expected: no output

### 3. Is there a password or token in any commit?

```bash
docker run --rm -v "$PWD:/repo" zricethezav/gitleaks:v8.30.1 git /repo --no-banner --redact
```

Expected: `no leaks found`

### 4. Does the image have known security holes?

```bash
docker build -q --no-cache-filter runtime -t supply-chain-lab:ci .
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock aquasec/trivy:0.76.2 image --quiet --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 supply-chain-lab:ci
echo "exit code: $?"
```

Expected: `exit code: 0` (`1` = Trivy found something, and CI would stop here)

## Part B: check the result on GitHub

### 5. Did the pipeline pass?

Open <https://github.com/valinfernanda/supply-chain-lab/actions/workflows/ci.yml?query=branch%3Amain>

Expected: the newest run has a green check mark

### 6. Was the image on GHCR built from the newest commit?

```bash
git rev-parse origin/main
docker pull -q ghcr.io/valinfernanda/supply-chain-lab:main
docker run -d --name step2 -p 127.0.0.1:8002:8000 ghcr.io/valinfernanda/supply-chain-lab:main
curl -s --retry 20 --retry-delay 2 --retry-all-errors http://127.0.0.1:8002/version
```

Expected: the long id from the first line is the same as `"commit"` in the last line

If they differ, the pipeline is probably still running. Wait for the green check mark in
test 5, clean up, and try again.

### 7. Clean up

```bash
docker rm -f step2
```

Expected: `step2`
