# Test Step 1

Only the commands to test Step 1. The explanations are in [01-app.md](01-app.md).

Start Docker Desktop first. Then open the Ubuntu terminal:

```bash
cd /mnt/c/Users/Valin/Downloads/supply-chain-lab
```

## 1. Test the code

```bash
docker build -q --target test -t supply-chain-lab:test .
docker run --rm supply-chain-lab:test
```

Expected: `All checks passed!` and `3 passed`

## 2. Build the image and start it

```bash
docker build -q --build-arg APP_VERSION=0.1.0 --build-arg GIT_SHA=local123 -t supply-chain-lab:0.1.0 .
docker run -d --name step1 -p 127.0.0.1:8001:8000 supply-chain-lab:0.1.0
```

Expected: two long ids (the image, then the container)

## 3. Open the two addresses

```bash
curl -s --retry 20 --retry-delay 2 --retry-all-errors http://127.0.0.1:8001/health
```

Expected: `{"status":"ok"}`

`--retry` keeps trying until the app is ready. Without it, `curl` can fail with
`Empty reply from server` when the container has only just started.

```bash
curl -s http://127.0.0.1:8001/version
```

Expected: `{"version":"0.1.0","commit":"local123"}`

Both also open in the browser.

## 4. Check that the app does not run as root

```bash
docker exec step1 id
```

Expected: `uid=10001(app)` (root would be `uid=0`)

## 5. Clean up

```bash
docker rm -f step1
```

Expected: `step1`
